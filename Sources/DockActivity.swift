import Foundation

// Only short display fields enter a preview. Never retain command arguments,
// file contents or raw tool output in dock state.
struct DockActivity: Equatable {
  var label = "", result = ""
  var steps: [String] = []
  var completed: Int?, total: Int?, filesChanged: Int?, testsPassed: Int?
  var completedAt: Double?
  init(_ fields: Object = [:]) {
    label = compact(text(fields["activity"]))
    result = compact(text(fields["result"]))
    steps = (fields["steps"] as? [String] ?? []).suffix(2).map(compact).filter { !$0.isEmpty }
    func count(_ key: String) -> Int? {
      guard let value = fields[key] as? Int, (0...1_000_000).contains(value) else { return nil }
      return value
    }
    if let n = count("completed"), let limit = count("total"), limit > 0, n <= limit {
      completed = n
      total = limit
    }
    filesChanged = count("filesChanged")
    testsPassed = count("testsPassed")
  }
  // Called newest first while scanning a single turn.
  mutating func observe(_ payload: Object) {
    if total == nil, text(payload["name"]) == "update_plan",
      let plan = json(Data(text(payload["arguments"]).utf8))?["plan"] as? [Object],
      !plan.isEmpty, plan.allSatisfy({ $0["step"] is String })
    {
      let done = plan.filter { text($0["status"]) == "completed" }
      completed = done.count
      total = plan.count
      steps = done.suffix(2).map { compact(text($0["step"])) }
      if label.isEmpty {
        let current = plan.first { text($0["status"]) == "in_progress" }
        label = first(compact(text(current?["step"])), "Updating plan")
      }
    }
    if label.isEmpty { label = Self.action(payload) }
  }
  static func action(_ payload: Object) -> String {
    switch text(payload["type"]) {
    case "task_started", "turn_started", "user_message": return "Starting work"
    case "agent_message": return "Writing a response"
    case "agent_reasoning", "reasoning": return "Thinking"
    case "web_search_call", "web_search_begin": return "Searching the web"
    case "exec_command_begin": return "Running a command"
    case "patch_apply_begin": return "Editing files"
    case "function_call", "custom_tool_call":
      switch text(payload["name"]) {
      case "apply_patch": return "Editing files"
      case "exec_command", "shell", "shell_command":
        let args = json(Data(text(payload["arguments"]).utf8))
        let cmd = text(args?["cmd"]).lowercased()
        return cmd.range(
          of: #"\b(pytest|jest|vitest|test|xcodebuild test)\b"#,
          options: .regularExpression) == nil ? "Running a command" : "Running tests"
      case "web_search": return "Searching the web"
      default: return "Using a tool"
      }
    default: return ""
    }
  }
}

extension Session {
  var dockLabel: String {
    switch phase {
    case .running:
      if !preview.label.isEmpty { return preview.label }
      if provider == "Terminal" { return title }
      return phase.rawValue
    case .waiting:
      if requestID != nil { return "Approval needed" }
      return question != nil ? "Question" : "Needs you"
    default: return phase.rawValue
    }
  }
  var resultAt: Double { preview.completedAt ?? time }
}

// Read receipts stay local. A new run re-arms the dot even for coarse provider clocks.
struct DockReceipts {
  private(set) var read: [String: Double] = [:]
  private let defaults: UserDefaults?
  private let key = "dock.read.v1"
  init(_ defaults: UserDefaults? = nil) {
    self.defaults = defaults
    read = defaults?.dictionary(forKey: key) as? [String: Double] ?? [:]
  }
  func unread(_ s: Session) -> Bool {
    s.phase == .done && read[s.id] != s.resultAt
  }
  mutating func mark(_ s: Session) {
    guard unread(s) else { return }
    read[s.id] = s.resultAt
    if read.count > 400 {
      read = Dictionary(
        uniqueKeysWithValues: read.sorted { $0.value > $1.value }.prefix(400).map {
          ($0.key, $0.value)
        })
    }
    defaults?.set(read, forKey: key)
  }
  mutating func resetRunning(_ sessions: [Session]) {
    guard !read.isEmpty else { return }
    let count = read.count
    for s in sessions where s.phase == .running { read.removeValue(forKey: s.id) }
    if count != read.count { defaults?.set(read, forKey: key) }
  }
}
