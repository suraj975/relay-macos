import Foundation

extension Catalog {
  func scan(force: Bool = false, includeHistory: Bool = true) -> Snapshot {
    let now = Date().timeIntervalSince1970
    if includeHistory && (force || now - lastIndex > 60) {
      history()
      lastIndex = now
    }
    var result = saved
    var issues = warnings
    let ps = Proc.list()
    if ps.isEmpty { issues.append("Process access unavailable. Terminal matching is limited.") }
    let shells = Set(
      ps.values.filter { $0.tty.hasPrefix("tty") && ps[$0.parent]?.name == "herdr-core" }.map(\.pid)
    )
    if force || shells != panePIDs || now - paneTime > 60 {
      panes = [:]
      panePIDs = shells
      paneTime = now
      if !shells.isEmpty, let d = command(hc, ["ls", "--json"]),
        let list = json(d)?["terminals"] as? [Object]
      {
        for item in list {
          let addr = text(item["address"])
          if let (p, fg) = paneInfo(addr), shells.contains(p) {
            panes[p] = addr
            if fg > 0 { panes[fg] = addr }
          }
        }
      }
    }
    for s in codex() { result[s.id] = s }
    var taken = Set<String>()
    for root in roots {
      for f in files(root.appendingPathComponent("sessions")) where f.pathExtension == "json" {
        guard let x = read(f), let key = x["sessionId"] as? String, valid(key) else { continue }
        let pid = Int(number(x["pid"]))
        let p = ps[pid]
        if pid <= 0 || (p == nil && !ps.isEmpty) { continue }
        if let n = p?.name.lowercased(), !n.contains("claude") && !n.hasPrefix("2.") && n != "node"
        {
          continue
        }
        let old = result["Claude Code|" + key]
        let tty = p?.tty ?? "??"
        let desktop = text(x["hostSessionId"])
        let pane = panes[pid] ?? panes[p?.parent ?? 0] ?? ""
        let host = p?.owner(ps) ?? ""
        var s = Session(
          provider: "Claude Code", key: key,
          title: first(compact(text(x["name"])), old?.title ?? "", String(key.prefix(8))),
          cwd: first(text(x["cwd"]), old?.cwd ?? ""),
          source: first(
            host, desktop.isEmpty ? text(x["entrypoint"]) : "Claude Desktop", "Claude CLI"),
          phase: .from(text(x["status"])),
          time: max(number(x["updatedAt"]) / 1000, number(x["statusUpdatedAt"]) / 1000),
          desktop: desktop, pane: pane, tty: tty == "??" ? "" : tty, host: host,
          detail: compact(text(x["waitingFor"])), pid: pid)
        if s.time == 0 { s.time = stamp(f) }
        if !s.tty.isEmpty { taken.insert(s.tty) }
        result[s.id] = s
      }
    }
    let terminals = ps.values.filter {
      $0.tty.hasPrefix("tty") && $0.pid == $0.front && !taken.contains($0.tty)
    }
    let paths = Self.terminalFolders(terminals.map(\.pid))
    for p in terminals {
      let host = p.owner(ps)
      let pane = panes[p.pid] ?? panes[p.parent] ?? ""
      let isShell = ["zsh", "bash", "sh", "fish", "login", "nu", "-zsh", "-bash"].contains(p.name)
      let s = Session(
        provider: "Terminal", key: "\(p.tty)-\(p.pid)", title: p.name, cwd: paths[p.pid] ?? "",
        source: first(host, "Terminal"), phase: isShell ? .idle : .running, time: 0, pane: pane,
        tty: p.tty, host: host, pid: p.pid)
      result[s.id] = s
    }
    var invalid = 0
    for f in files(agents) where f.pathExtension == "json" {
      guard let x = read(f, limit: 64000), let s = Self.external(x, now: now) else {
        invalid += 1
        continue
      }
      result[s.id] = s
    }
    if invalid > 0 { issues.append("\(invalid) invalid provider files skipped.") }
    let folders = Set(
      result.values.filter { $0.live || ($0.phase == .done && $0.time > now - 1800) }.map(\.cwd))
    for folder in folders where !folder.isEmpty { studioSeen[folder] = now }
    studioSeen = studioSeen.filter { $0.value > now - 1800 }
    let sorted = result.values.sorted(by: Session.priority)
    return Snapshot(
      codexSources: codexSources,
      studioFolders: includeHistory ? Set(studioSeen.keys.filter(Self.populated)) : [],
      folderCandidates: Set(studioSeen.keys),
      sessions: includeHistory
        ? LiveClaude.overlay(ClaudeMonitor().scan(roots), on: sorted) : sorted, warnings: issues)
  }
  // The scan runs on a background queue. Stop at the first visible child,
  // without reading the contents of any project file.
  static func populated(_ cwd: String) -> Bool {
    guard cwd.hasPrefix("/"), !cwd.hasPrefix("//") else { return false }
    let path = URL(fileURLWithPath: cwd, isDirectory: true).standardizedFileURL
    guard path.path != "/", path.path != home.standardizedFileURL.path,
      let iterator = fm.enumerator(
        at: path, includingPropertiesForKeys: [],
        options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles])
    else { return false }
    return iterator.nextObject() != nil
  }
  static func terminalFolders(_ pids: [Int]) -> [Int: String] {
    guard !pids.isEmpty,
      let data = command(
        "/usr/sbin/lsof",
        ["-nP", "-a", "-p", pids.map(String.init).joined(separator: ","), "-d", "cwd", "-Fpn"],
        timeout: 1)
    else { return [:] }
    var folders = [Int: String]()
    var pid: Int?
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
      if line.first == "p" { pid = Int(line.dropFirst()) }
      if let pid, line.hasPrefix("n/") { folders[pid] = String(line.dropFirst()) }
    }
    return folders
  }
  static func external(_ x: Object, now: Double) -> Session? {
    let name = compact(text(x["provider"]))
    let key = text(x["id"])
    let title = compact(text(x["title"]))
    let t = number(x["updatedAt"])
    guard valid(key), !title.isEmpty, !name.isEmpty, !name.contains("|"), t > 0, t <= now + 60
    else { return nil }
    let link = text(x["url"])
    if !link.isEmpty {
      guard let u = URL(string: link), u.scheme == "https", u.host != nil, u.user == nil,
        u.password == nil
      else { return nil }
    }
    var phase = Phase.from(text(x["status"]))
    if now - t > min(3600, max(10, (x["ttl"] as? Double) ?? 120)) { phase = .offline }
    return Session(
      provider: "Extension · " + name, key: key, title: title, cwd: text(x["cwd"]),
      source: "Local provider", phase: phase, time: t, link: link, preview: DockActivity(x))
  }
}
