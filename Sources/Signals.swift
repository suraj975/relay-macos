import Foundation

// Claude Desktop may finish the model turn (CLI idle) while its choice UI is
// still blocked on a human. Never promote a mere set of suggested follow-ups.
struct DesktopSignal {
  let cli: String, title: String, time: Double, awaiting: Bool
  init(_ record: Object) {
    cli = text(record["cliSessionId"])
    title = compact(text(record["title"]))
    let edge = number(record["lastTurnEdgeAt"])
    let latest = number(record["latestUserFrameAt"])
    let ask = number((record["standingAsk"] as? Object)?["at"])
    let answer = record["answerBox"] as? Object
    let wrap = record["turnWrapUp"] as? Object
    let after = text(answer?["afterUuid"])
    let origin = text(record["lastAssistantCliSessionId"])
    let sameReply = !after.isEmpty && after == text(record["lastAssistantUuid"])
    let blocked =
      sameReply && (answer?["blocked"] as? Bool == true)
      && (wrap?["asksUser"] as? Bool == true || !text(answer?["ask"]).isEmpty)
    let openAsk = ask > 0 && ask >= edge && ask >= latest
    let current = edge > 0 && edge >= latest
    awaiting =
      record["isArchived"] as? Bool != true
      && (origin.isEmpty || cli.isEmpty || origin == cli)
      && (openAsk || (blocked && current))
    time = max(edge, ask) / 1000
  }
}
struct LiveClaude: Equatable {
  let key: String, desktop: String, title: String, folder: String, pid: Int, phase: Phase,
    detail: String, time: Double
  let preview: DockActivity
  init?(registry: Object, signal: DesktopSignal?, modified: Double) {
    let id = text(registry["sessionId"])
    guard valid(id), number(registry["pid"]) > 0 else { return nil }
    key = id
    pid = Int(number(registry["pid"]))
    desktop = text(registry["hostSessionId"])
    folder = text(registry["cwd"])
    let meta = signal.flatMap { $0.cli.isEmpty || $0.cli == id ? $0 : nil }
    title = first(compact(text(registry["name"])), meta?.title ?? "")
    let status = Phase.from(text(registry["status"]))
    var info = DockActivity(registry)
    if info.label.isEmpty && text(registry["status"]) == "thinking" { info.label = "Thinking" }
    preview = info
    let pending = compact(text(registry["waitingFor"]))
    let userInput = status == .idle && meta?.awaiting == true
    phase = userInput || !pending.isEmpty ? .waiting : status
    detail =
      userInput ? "Claude Desktop is waiting for your answer. Open the session to reply." : pending
    let stamp = max(number(registry["updatedAt"]), number(registry["statusUpdatedAt"])) / 1000
    time = max(stamp > 0 ? stamp : modified, userInput ? meta?.time ?? 0 : 0)
  }
  func merged(_ prior: Session?) -> Session {
    let linked = prior?.pid == pid ? prior : nil
    var s =
      linked
      ?? Session(
        provider: "Claude Code", key: key, title: "", cwd: folder,
        source: desktop.isEmpty ? "Claude CLI" : "Claude Desktop", phase: phase, time: time,
        pid: pid)
    s.title = first(title, prior?.title ?? "", String(key.prefix(8)))
    s.cwd = first(folder, prior?.cwd ?? "")
    s.desktop = first(desktop, linked?.desktop ?? "")
    s.phase = phase
    s.detail = detail
    s.time = time
    s.preview = preview
    return s
  }
  static func overlay(_ signals: [String: LiveClaude], on catalog: [Session]) -> [Session] {
    var missing = signals
    var list = [Session]()
    for s in catalog {
      if s.provider != "Claude Code" {
        list.append(s)
        continue
      }
      if let signal = missing.removeValue(forKey: s.key) {
        list.append(signal.merged(s))
      } else if s.pid == 0 {
        list.append(s)
      }
    }
    for s in missing.values { list.append(s.merged(nil)) }
    return list.sorted(by: Session.priority)
  }
}

extension Session {
  static func priority(_ a: Session, _ b: Session) -> Bool {
    if a.phase != b.phase { return a.phase.order < b.phase.order }
    if a.time != b.time { return a.time > b.time }
    return a.id < b.id
  }
}

// Confined to the live queue. Cache only the derived status and display label,
// never the answer choices or question contents. Retry a partially written file.
final class ClaudeMonitor {
  var base = home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
  private var directories = [URL]()
  private var nextDiscovery = 0.0
  private var cache = [String: (Double, DesktopSignal)]()
  private var previous = [String: LiveClaude]()
  private func metadata(_ host: String) -> DesktopSignal? {
    guard host.hasPrefix("local_"), valid(host) else { return nil }
    for dir in directories {
      let f = dir.appendingPathComponent(host + ".json", isDirectory: false)
      let m = stamp(f)
      guard m > 0 else { continue }
      if let known = cache[host], known.0 == m { return known.1 }
      guard let row = read(f, limit: 16_000_000), text(row["sessionId"]) == host else {
        return cache[host]?.1
      }
      let info = DesktopSignal(row)
      cache[host] = (m, info)
      return info
    }
    cache.removeValue(forKey: host)
    return nil
  }
  func scan(_ roots: [URL]) -> [String: LiveClaude] {
    let now = ProcessInfo.processInfo.systemUptime
    if now >= nextDiscovery {
      directories = files(base).flatMap(files)
      nextDiscovery = now + 5
    }
    var results = [String: LiveClaude]()
    for root in roots {
      for file in files(root.appendingPathComponent("sessions")) where file.pathExtension == "json"
      {
        guard let row = read(file) else {
          if let p = Int(file.deletingPathExtension().lastPathComponent),
            let old = previous.values.first(where: { $0.pid == p })
          {
            results[old.key] = old
          }
          continue
        }
        let pid = number(row["pid"])
        guard pid > 0, pid < Double(Int32.max), kill(Int32(pid), 0) == 0 || errno == EPERM else {
          continue
        }
        let meta = metadata(text(row["hostSessionId"]))
        guard let value = LiveClaude(registry: row, signal: meta, modified: stamp(file)) else {
          continue
        }
        if let old = results[value.key], old.time > value.time { continue }
        results[value.key] = value
      }
    }
    let hosts = Set(results.values.map(\.desktop))
    cache = cache.filter { hosts.contains($0.key) }
    previous = results
    return results
  }
}
