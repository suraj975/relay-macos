import Foundation
import SQLite3

typealias Object = [String: Any]
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let dataRoot = home.appendingPathComponent("Library/Application Support/Relay")
let agents = dataRoot.appendingPathComponent("Providers")
func files(_ dir: URL) -> [URL] {
  (try? fm.contentsOfDirectory(
    at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles))
    ?? []
}
func stamp(_ url: URL) -> Double {
  (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?
    .timeIntervalSince1970) ?? 0
}
func json(_ d: Data) -> Object? { (try? JSONSerialization.jsonObject(with: d)) as? Object }
func read(_ f: URL, limit: Int = 2_000_000) -> Object? {
  guard
    (try? f.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])).map({
      $0.isRegularFile == true && $0.isSymbolicLink != true && ($0.fileSize ?? 0) <= limit
    }) == true, let d = try? Data(contentsOf: f)
  else { return nil }
  return json(d)
}
func text(_ a: Any?) -> String { a as? String ?? "" }
func number(_ a: Any?) -> Double { (a as? NSNumber)?.doubleValue ?? 0 }
func first(_ args: String...) -> String { args.first(where: { !$0.isEmpty }) ?? "" }
func compact(_ s: String) -> String {
  String(s.prefix(160)).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
func valid(_ x: String) -> Bool {
  !x.isEmpty && x.count <= 128
    && x.utf8.allSatisfy {
      (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
        || [45, 95, 46].contains($0)
    } && x != "." && x != ".."
}
func command(_ path: String, _ args: [String], timeout: Double = 2) -> Data? {
  let p = Process()
  let pipe = Pipe()
  p.executableURL = URL(fileURLWithPath: path)
  p.arguments = args
  p.standardOutput = pipe
  p.standardError = FileHandle.nullDevice
  p.standardInput = FileHandle.nullDevice
  do { try p.run() } catch { return nil }
  DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { if p.isRunning { p.terminate() } }
  let d = pipe.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  return p.terminationStatus == 0 ? d : nil
}
enum Phase: String, CaseIterable {
  case waiting = "Needs you"
  case failed = "Failed"
  case running = "Running"
  case idle = "Idle"
  case done = "Finished"
  case saved = "History"
  case offline = "Offline"
  var order: Int { Self.allCases.firstIndex(of: self)! }
  static func from(_ s: String) -> Phase {
    switch s.lowercased() {
    case "blocked", "waiting", "needs_input", "permission", "needs you", "awaiting_input",
      "waiting_for_input", "needs_permission", "waiting_for_permission", "awaiting_approval",
      "waiting_for_user":
      return .waiting
    case "busy", "active", "processing", "in_progress", "working", "running", "thinking",
      "streaming":
      return .running
    case "completed", "finished", "done": return .done
    case "failed", "error": return .failed
    case "idle", "ready": return .idle
    default: return .offline
    }
  }
}
struct Session: Identifiable, Equatable {
  var provider: String, key: String, title: String, cwd: String, source: String, phase: Phase,
    time: Double
  var desktop = "", pane = "", tty = "", host = "", detail = "", link = ""
  /// Codex thread that spawned this sub-agent; empty for top-level sessions.
  var parent = ""
  var pid = 0
  var questions = [CodexQuestion]()
  var requestID: String?
  var workTime: Double?
  var preview = DockActivity()
  var question: CodexQuestion? { questions.first }
  var id: String { provider + "|" + key }
  var project: String { cwd.isEmpty ? source : URL(fileURLWithPath: cwd).lastPathComponent }
  var live: Bool { phase != .saved && phase != .offline && phase != .done }
  /// Archived in Claude Desktop or Codex; the transcript itself is kept.
  var archived: Bool { source == "Desktop archive" || source == "Codex archive" }
  /// Shell command that continues this session in a terminal, if the provider has one.
  var resumeCommand: String? {
    guard UUID(uuidString: key) != nil else { return nil }
    let q: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    let dir = cwd.hasPrefix("/") ? "cd -- " + q(cwd) + " && " : ""
    switch provider {
    case "Claude Code":
      let root =
        detail.hasPrefix("/") && detail != home.path + "/.claude"
        ? "CLAUDE_CONFIG_DIR=" + q(detail) + " " : ""
      return dir + root + "claude --resume " + key
    case "Codex": return dir + "codex resume " + key
    default: return nil
    }
  }
  var search: String {
    [provider, key, title, cwd, source, phase.rawValue, pane, tty, desktop].joined(separator: " ")
  }
}
/// Parses a Codex `threads.source` value for a spawned helper agent.
/// Guardian safety checks and other sources return nil.
func codexSubagent(_ source: String) -> (parent: String, nickname: String, role: String)? {
  guard let x = json(Data(source.utf8)), let sub = x["subagent"] as? [String: Any],
    let spawn = sub["thread_spawn"] as? [String: Any],
    let parent = spawn["parent_thread_id"] as? String, UUID(uuidString: parent) != nil
  else { return nil }
  return (parent, text(spawn["agent_nickname"]), text(spawn["agent_role"]))
}
/// Escapes a value for use inside a double-quoted AppleScript string.
func appleScriptString(_ s: String) -> String {
  "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    + "\""
}

struct Proc {
  var pid: Int, parent: Int, group: Int, front: Int, tty: String, name: String
  static func list() -> [Int: Proc] {
    guard
      let d = command("/bin/ps", ["-U", NSUserName(), "-o", "pid=,ppid=,pgid=,tpgid=,tty=,comm="])
    else { return [:] }
    var result = [Int: Proc]()
    for line in String(decoding: d, as: UTF8.self).split(separator: "\n") {
      let a = line.split(maxSplits: 5, whereSeparator: { $0.isWhitespace })
      guard a.count == 6, let pid = Int(a[0]) else { continue }
      result[pid] = Proc(
        pid: pid, parent: Int(a[1]) ?? 0, group: Int(a[2]) ?? 0, front: Int(a[3]) ?? 0,
        tty: String(a[4]), name: (String(a[5]) as NSString).lastPathComponent)
    }
    return result
  }
  func owner(_ all: [Int: Proc]) -> String {
    var p: Proc? = self
    for _ in 0..<18 {
      guard let x = p else { break }
      if x.name == "herdr-core" { return "Herdr" }
      if [
        "Terminal", "iTerm2", "iTerm", "Code Helper (Plugin)", "Code Helper", "Electron", "Ghostty",
        "Warp", "tmux", "Antigravity Helper",
      ].contains(x.name) {
        return x.name
      }
      p = all[x.parent]
    }
    return ""
  }
}
let hc = home.appendingPathComponent(".local/bin/herdr-core").path
let ha = home.appendingPathComponent(".local/bin/herdr-app").path
func paneInfo(_ address: String) -> (Int, Int)? {
  guard valid(address), let d = command(hc, ["get", address, "--json"]), let a = json(d) else {
    return nil
  }
  return (Int(number(a["pid"])), Int(number((a["foreground"] as? Object)?["pid"])))
}
// Keep thread metadata and token accounting out of the dock's work order.
func codexWorkTime(_ row: Object, _ payload: Object) -> Double? {
  let type = text(row["type"]), kind = text(payload["type"])
  guard type == "response_item" || (type == "event_msg" && ![
    "thread_settings_applied", "thread_name_updated", "token_count", "task_complete",
    "turn_complete", "turn_aborted", "task_failed",
  ].contains(kind)) else { return nil }
  let value = text(row["timestamp"])
  let format = Date.ISO8601FormatStyle(includingFractionalSeconds: value.contains("."))
  return (try? format.parse(value))?.timeIntervalSince1970
}

func readEdges(_ f: URL, _ bytes: Int, head: Bool = false) -> [Data] {
  guard let file = try? FileHandle(forReadingFrom: f) else { return [] }
  defer { try? file.close() }
  let end = (try? file.seekToEnd()) ?? 0
  try? file.seek(toOffset: head ? 0 : end - min(UInt64(bytes), end))
  return ((try? file.read(upToCount: bytes)) ?? Data()).split(separator: 10).map { Data($0) }
}
func sql(_ path: String, _ query: String, immutable: Bool = false) -> [[String]] {
  var db: OpaquePointer?
  var stmt: OpaquePointer?
  defer {
    sqlite3_finalize(stmt)
    sqlite3_close(db)
  }
  let file = immutable ? URL(fileURLWithPath: path).absoluteString + "?immutable=1" : path
  guard sqlite3_open_v2(file, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
    sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK
  else { return [] }
  var rows = [[String]]()
  while sqlite3_step(stmt) == SQLITE_ROW {
    rows.append(
      (0..<sqlite3_column_count(stmt)).map { i in
        sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? ""
      })
  }
  return rows
}
struct Snapshot {
  var codexSources = [CodexSource]()
  var studioFolders = Set<String>()
  var folderCandidates = Set<String>()
  var sessions = [Session](), warnings = [String]()
}
final class Catalog {
  var codexSources = [CodexSource]()
  var studioSeen = [String: Double]()
  var saved = [String: Session](), lastIndex = 0.0, panes = [Int: String](), panePIDs = Set<Int>(),
    paneTime = 0.0
  var roots: [URL] {
    Array(
      Set(
        [home.appendingPathComponent(".claude")]
          + (UserDefaults.standard.stringArray(forKey: "extra") ?? []).map {
            URL(fileURLWithPath: $0)
          }))
  }
  var warnings = [String]()
  func history() {
    saved = [:]
    warnings = []
    var labels = [String: (String, String)]()
    for root in roots {
      for line in readEdges(root.appendingPathComponent("history.jsonl"), 4_000_000) {
        if let x = json(line), let id = x["sessionId"] as? String, labels[id] == nil {
          labels[id] = (compact(text(x["display"])), text(x["project"]))
        }
      }
      for folder in files(root.appendingPathComponent("projects")) {
        for f in files(folder) where f.pathExtension == "jsonl" {
          let id = f.deletingPathExtension().lastPathComponent
          guard UUID(uuidString: id) != nil else { continue }
          var title = labels[id]?.0 ?? ""
          var cwd = labels[id]?.1 ?? ""
          if cwd.isEmpty || title.isEmpty {
            for line in readEdges(f, 16384, head: true) {
              guard let obj = json(line) else { continue }
              cwd = first(cwd, text(obj["cwd"]))
              if obj["type"] as? String == "user", let msg = obj["message"] as? Object {
                title = first(title, compact(text(msg["content"])))
              }
              if !title.isEmpty && !cwd.isEmpty { break }
            }
          }
          let s = Session(
            provider: "Claude Code", key: id,
            title: first(title, "Session " + String(id.prefix(8))), cwd: cwd, source: "CLI history",
            phase: .saved, time: stamp(f), detail: root.path)
          if (saved[s.id]?.time ?? -1) < s.time { saved[s.id] = s }
        }
      }
    }
    for org in files(
      home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions"))
    {
      for user in files(org) {
        for file in files(user)
        where file.lastPathComponent.hasPrefix("local_") && file.pathExtension == "json" {
          guard let x = read(file, limit: 16_000_000), let desktop = x["sessionId"] as? String,
            valid(desktop)
          else { continue }
          let id = first(text(x["cliSessionId"]), desktop)
          let old = saved["Claude Code|" + id]
          let s = Session(
            provider: "Claude Code", key: id,
            title: first(compact(text(x["title"])), old?.title ?? "", String(id.prefix(12))),
            cwd: first(text(x["cwd"]), old?.cwd ?? ""),
            source: (x["isArchived"] as? Bool == true ? "Desktop archive" : "Claude Desktop"),
            phase: .saved, time: max(number(x["lastActivityAt"]) / 1000, old?.time ?? 0),
            desktop: desktop)
          saved[s.id] = s
        }
      }
    }
    for a in sql(
      home.path + "/.gemini/antigravity/conversation_summaries.db",
      "SELECT conversation_id,title,workspace_uris,strftime('%s',last_modified_time) from conversation_summaries",
      immutable: true)
    {
      let uri = (try? JSONDecoder().decode([String].self, from: Data(a[2].utf8)))?.first
      let s = Session(
        provider: "Antigravity", key: a[0], title: first(compact(a[1]), "Conversation"),
        cwd: uri.flatMap { URL(string: $0)?.path } ?? "", source: "Local index", phase: .saved,
        time: Double(a[3]) ?? 0)
      saved[s.id] = s
    }
  }
  /// Include helper agents spawned by Codex threads. Guardian checks stay hidden.
  var showSubagents = false
  func codex() -> [Session] {
    codexSources = []
    let root = home.appendingPathComponent(".codex")
    var results = [Session]()
    let tables = files(root).filter {
      $0.lastPathComponent.hasPrefix("state_") && $0.pathExtension == "sqlite"
    }.sorted {
      $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending
    }
    if let db = tables.first {
      for a in sql(
        db.path,
        "select id,substr(coalesce(nullif(name,''),title),1,160),cwd,updated_at,rollout_path,archived,source from threads where source != 'exec' and (source not like '%subagent%'"
          + (showSubagents ? " or source like '%thread_spawn%'" : "") + ") order by updated_at desc"
      ) {
        let spawn = showSubagents ? codexSubagent(a[6]) : nil
        guard UUID(uuidString: a[0]) != nil else { continue }
        let time = Double(a[3]) ?? 0
        var s = Session(
          provider: "Codex", key: a[0], title: first(compact(a[1]), String(a[0].prefix(8))),
          cwd: a[2],
          source: a[5] == "1"
            ? "Codex archive"
            : (spawn != nil ? "Codex sub-agent" : (a[6] == "cli" ? "Codex CLI" : "Codex thread")),
          phase: .saved, time: time)
        if let spawn {
          s.parent = spawn.parent
          let name = [spawn.nickname, spawn.role].filter { !$0.isEmpty }.joined(separator: " · ")
          if !name.isEmpty { s.title = name + " — " + s.title }
        }
        if a[5] == "0", a[4].hasPrefix(root.path + "/sessions/"),
          Date().timeIntervalSince1970 - time < 7200
        {
          let file = URL(fileURLWithPath: a[4])
          let age = Date().timeIntervalSince1970 - stamp(file)
          if age < 7200 {
            var fresh = false
            for line in readEdges(file, 131072).reversed() {
              guard let row = json(line), let obj = row["payload"] as? Object else { continue }
              if s.workTime == nil { s.workTime = codexWorkTime(row, obj) }
              s.preview.observe(obj)
              guard text(row["type"]) == "event_msg" else { continue }
              let kind = text(obj["type"])
              if ["token_count", "item_completed", "agent_message"].contains(kind) { fresh = true }
              if ["task_complete", "turn_complete", "turn_aborted", "task_failed", "task_started", "turn_started"].contains(kind) {
                s.phase =
                  kind == "task_started" || kind == "turn_started"
                  ? (age < 300 ? .running : .offline) : (kind == "task_failed" ? .failed : .done)
                if kind == "task_complete" || kind == "turn_complete" {
                  s.preview.result = compact(text(obj["last_agent_message"]))
                  let value = text(row["timestamp"])
                  s.preview.completedAt = (try? Date.ISO8601FormatStyle(
                    includingFractionalSeconds: value.contains(".")).parse(value))?.timeIntervalSince1970
                }
                s.detail = kind.replacingOccurrences(of: "_", with: " ")
                break
              }
            }
            if fresh && s.phase == .saved && age < 120 {
              s.phase = .running
              s.detail = "Recent activity · estimated"
            }
          }
        }
        if a[5] == "0", Date().timeIntervalSince1970 - time < 21600 {
          let path = URL(fileURLWithPath: a[4]).standardizedFileURL
          if path.path.hasPrefix(root.path + "/sessions/"), path.pathExtension == "jsonl" {
            codexSources.append(CodexSource(session: s, url: path))
          }
        }
        results.append(s)
      }
    }
    if results.isEmpty {
      var seen = Set<String>()
      for line in readEdges(root.appendingPathComponent("session_index.jsonl"), 8_000_000)
        .reversed()
      {
        guard let x = json(line), let id = x["id"] as? String, UUID(uuidString: id) != nil,
          seen.insert(id).inserted
        else { continue }
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        results.append(
          Session(
            provider: "Codex", key: id, title: first(compact(text(x["thread_name"])), id), cwd: "",
            source: "Local index", phase: .saved,
            time: fmt.date(from: text(x["updated_at"]))?.timeIntervalSince1970 ?? 0))
      }
    }
    return results
  }
}
