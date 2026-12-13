import Foundation

struct Request: Identifiable, Equatable, Codable {
  var id: String, provider: String, session: String, folder: String, tool: String, input: String
  var expires: Double, pid: Int32
  var file: URL { Inbox.dir.appendingPathComponent(id + ".request") }
  var response: URL { Inbox.dir.appendingPathComponent(id + ".response") }
  var alive: Bool {
    expires > Date().timeIntervalSince1970 && pid > 0 && (kill(pid, 0) == 0 || errno == EPERM)
  }
}
enum CodexReview {
  // PermissionRequest runs before the provider asks a reviewer. Only claim a
  // request when its own turn explicitly names the user as reviewer.
  static func isManual(_ input: Object, session: String, root: URL) -> Bool {
    guard UUID(uuidString: session) != nil,
      let turn = input["turn_id"] as? String, !turn.isEmpty
    else { return false }
    if let mode = input["approvals_reviewer"] as? String { return mode == "user" }
    var path = text(input["transcript_path"])
    if path.isEmpty {
      let db = files(root).filter {
        $0.lastPathComponent.hasPrefix("state_") && $0.pathExtension == "sqlite"
      }.max {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
      }
      guard let db,
        let value = sql(
          db.path,
          "select rollout_path from threads where id='\(session)' and archived=0"
        ).first?.first
      else { return false }
      path = value
    }
    let file = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    let sessions = root.appendingPathComponent("sessions").resolvingSymlinksInPath()
    guard file.path.hasPrefix(sessions.path + "/"),
      file.lastPathComponent.hasSuffix(session + ".jsonl"),
      (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
      let handle = try? FileHandle(forReadingFrom: file)
    else { return false }
    defer { try? handle.close() }
    // Scan backward by block so large images and tool output do not obscure
    // the latest turn context. Never parse arbitrary command text as policy.
    do {
      var end = try handle.seekToEnd()
      var suffix = Data()
      let marker = Data("turn_context".utf8)
      while end > 0 {
        let count = min(524288, Int(end))
        end -= UInt64(count)
        try handle.seek(toOffset: end)
        guard var chunk = try handle.read(upToCount: count), chunk.count == count else {
          return false
        }
        chunk.append(suffix)
        let boundary = end == 0 ? 0 : (chunk.firstIndex(of: 10) ?? chunk.endIndex)
        let rows = chunk[boundary...]
        if rows.range(of: marker) != nil {
          for line in rows.split(separator: 10).reversed() where line.count <= 262144 {
            guard line.range(of: marker) != nil, let row = json(Data(line)),
              text(row["type"]) == "turn_context", let payload = row["payload"] as? Object
            else { continue }
            return text(payload["turn_id"]) == turn && text(payload["approvals_reviewer"]) == "user"
          }
        }
        suffix = Data(chunk.prefix(min(boundary, 262145)))
      }
    } catch { return false }
    return false
  }
}

enum Inbox {
  static var dir = dataRoot.appendingPathComponent("Requests")
  static var heartbeat: URL { dir.appendingPathComponent("online") }
  static func prepare() throws {
    try fm.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
  }
  static func pending() -> [Request] {
    let now = Date().timeIntervalSince1970
    return files(dir).compactMap { f -> Request? in
      if f.pathExtension == "response" && now - stamp(f) > 180 { try? fm.removeItem(at: f) }
      guard f.pathExtension == "request", let data = try? Data(contentsOf: f),
        let r = try? JSONDecoder().decode(Request.self, from: data), UUID(uuidString: r.id) != nil,
        r.file.path == f.path
      else { return nil }
      if !r.alive {
        if now > r.expires + 5 { try? fm.removeItem(at: f) }
        return nil
      }
      return fm.fileExists(atPath: r.response.path) ? nil : r
    }.sorted { $0.expires < $1.expires }
  }
  static func decide(_ r: Request, allow: Bool) -> Bool {
    reply(r, allow ? "allow" : "deny")
  }
  static func handoff(_ r: Request) -> Bool { reply(r, "handoff") }
  private static func reply(_ r: Request, _ value: String) -> Bool {
    guard pending().contains(r), r.alive else { return false }
    do {
      try Data(value.utf8).write(to: r.response, options: .withoutOverwriting)
      return true
    } catch { return false }
  }
  static func hook(
    _ provider: String, _ d: Data, timeout: Double = 90,
    codexRoot: URL = home.appendingPathComponent(".codex")
  ) -> String {
    let now = Date().timeIntervalSince1970
    guard ["Claude Code", "Codex"].contains(provider), now - stamp(heartbeat) < 5, d.count <= 50000,
      let a = json(d), text(a["hook_event_name"]) == "PermissionRequest",
      let session = a["session_id"] as? String, valid(session), let folder = a["cwd"] as? String,
      !folder.isEmpty, let name = a["tool_name"] as? String,
      ["Bash", "Edit", "Write", "apply_patch"].contains(name), let obj = a["tool_input"] as? Object,
      !obj.isEmpty,
      let input = try? JSONSerialization.data(
        withJSONObject: obj, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes])
    else { return "{}" }
    if provider == "Codex" && !CodexReview.isManual(a, session: session, root: codexRoot) {
      return "{}"
    }
    let r = Request(
      id: UUID().uuidString, provider: provider, session: session, folder: folder, tool: name,
      input: String(decoding: input, as: UTF8.self), expires: now + timeout, pid: getpid())
    do { try JSONEncoder().encode(r).write(to: r.file, options: .atomic) } catch { return "{}" }
    defer {
      try? fm.removeItem(at: r.file)
      try? fm.removeItem(at: r.response)
    }
    let parent = getppid()
    while r.alive && getppid() == parent && Date().timeIntervalSince1970 - stamp(heartbeat) < 6 {
      if let answer = try? String(contentsOf: r.response, encoding: .utf8),
        r.alive
      {
        if answer == "handoff" { return "{}" }
        guard ["allow", "deny"].contains(answer) else { return "{}" }
        return
          "{\"hookSpecificOutput\":{\"hookEventName\":\"PermissionRequest\",\"decision\":{\"behavior\":\"\(answer)\"}}}"
      }
      Thread.sleep(forTimeInterval: 0.12)
    }
    return "{}"
  }
}
struct Connector {
  let provider: String, file: URL
  static let claude = Connector(
    provider: "Claude Code", file: home.appendingPathComponent(".claude/settings.json"))
  static let codex = Connector(
    provider: "Codex", file: home.appendingPathComponent(".codex/hooks.json"))
  var argument: String { provider == "Codex" ? "codex" : "claude" }
  func ours(_ h: Object) -> Bool {
    text(h["command"]).hasSuffix("/Contents/MacOS/Relay' --relay-hook " + argument)
  }
  func groups(_ x: Object) -> [Object] {
    ((x["hooks"] as? Object)?["PermissionRequest"] as? [Object]) ?? []
  }
  var configured: Bool {
    var directory: ObjCBool = false
    return fm.fileExists(atPath: file.deletingLastPathComponent().path, isDirectory: &directory)
      && directory.boolValue
  }
  static func stable(_ path: String) -> Bool {
    !path.contains("/AppTranslocation/") && !path.hasPrefix("/Volumes/Relay Installer/")
      && !path.hasPrefix("/Volumes/Relay Installer ")
      && (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.volumeIsReadOnlyKey])
        .volumeIsReadOnly) != true
  }
  func connected(to executable: String) -> Bool {
    groups(read(file) ?? [:]).contains {
      ($0["hooks"] as? [Object] ?? []).contains {
        text($0["command"]) == "'\(executable)' --relay-hook \(argument)"
      }
    }
  }
  var enabled: Bool {
    groups(read(file) ?? [:]).contains { ($0["hooks"] as? [Object] ?? []).contains(where: ours) }
  }
  func change(enable: Bool, executable: String) throws {
    if enable && !Self.stable(executable) {
      throw NSError(
        domain: "Relay", code: 1,
        userInfo: [
          NSLocalizedDescriptionKey: "Open Relay from Applications before connecting approvals."
        ])
    }
    let exists = fm.fileExists(atPath: file.path)
    let original = exists ? try Data(contentsOf: file) : Data("{}".utf8)
    guard let x = json(original), x["hooks"] == nil || x["hooks"] is Object,
      (x["hooks"] as? Object)?["PermissionRequest"] == nil
        || (x["hooks"] as? Object)?["PermissionRequest"] is [Object],
      !executable.contains("'"), !executable.contains("\n"),
      !exists || (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
    else { throw CocoaError(.fileReadCorruptFile) }
    var out = x
    var hooks = x["hooks"] as? Object ?? [:]
    var entries = [Object]()
    for var g in groups(x) {
      guard let a = g["hooks"] as? [Object] else { throw CocoaError(.fileReadCorruptFile) }
      let other = a.filter { !ours($0) }
      if other.count == a.count {
        entries.append(g)
      } else if !other.isEmpty {
        g["hooks"] = other
        entries.append(g)
      }
    }
    if enable {
      entries.append([
        "hooks": [
          [
            "type": "command", "command": "'\(executable)' --relay-hook \(argument)",
            "timeout": 100,
          ]
        ]
      ])
    }
    if entries.isEmpty {
      hooks.removeValue(forKey: "PermissionRequest")
    } else {
      hooks["PermissionRequest"] = entries
    }
    out["hooks"] = hooks
    let data = try JSONSerialization.data(
      withJSONObject: out, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    if exists {
      let backup = file.appendingPathExtension("relay-" + UUID().uuidString + ".bak")
      try fm.copyItem(at: file, to: backup)
      guard try Data(contentsOf: file) == original else { throw CocoaError(.fileWriteFileExists) }
    }
    try data.write(to: file, options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
  }
}
