import Foundation

struct CodexQuestion: Equatable {
  struct Field: Equatable {
    let title: String
    let options: [String]
  }
  let call: String
  let fields: [Field]
  let asynchronous: Bool
  var summary: String { fields.first?.title ?? "Answer in Codex" }
  var choices: String { fields.flatMap(\.options).joined(separator: "   ·   ") }

  init?(_ id: String, _ input: Object, async: Bool) {
    let items = input["questions"] as? [Object] ?? [input]
    let fields = items.compactMap { item -> Field? in
      let title = first(text(item["question"]), text(item["title"]), text(item["prompt"]))
      guard !title.isEmpty else { return nil }
      let options =
        item["options"] as? [String]
        ?? (item["options"] as? [Object] ?? []).map { text($0["label"]) }.filter { !$0.isEmpty }
      return Field(title: title, options: options)
    }
    guard !id.isEmpty, !fields.isEmpty else { return nil }
    call = id
    self.fields = fields
    asynchronous = async
  }
}

struct CodexSource: Equatable {
  let session: Session
  let url: URL
}

// Only structured events can raise an alert. A tool acknowledgement is delivery,
// not an answer. An async card may outlive its originating turn.
struct QuestionState {
  var pending = [CodexQuestion]()
  mutating func consume(_ line: Data) {
    guard line.count <= 262144, let row = json(line), let p = row["payload"] as? Object else {
      return
    }
    let kind = text(p["type"])
    let id = first(text(p["call_id"]), text(p["id"]))
    func decoded(_ value: Any?) -> Object {
      (value as? Object) ?? json(Data(text(value).utf8)) ?? [:]
    }
    func clear(_ call: String) {
      pending.removeAll { $0.call == call }
    }
    func add(_ call: String, _ obj: Object, _ async: Bool) {
      if let q = CodexQuestion(call, obj, async: async) {
        clear(call)
        pending.append(q)
      }
    }
    switch text(row["type"]) {
    case "response_item":
      switch kind {
      case "function_call":
        let name = text(p["name"])
        guard ["request_user_input_async", "request_user_input"].contains(name) else { return }
        add(id, decoded(p["arguments"]), name.hasSuffix("_async"))
      case "function_call_output":
        guard let q = pending.first(where: { $0.call == id }) else { return }
        let out = decoded(p["output"])
        if q.asynchronous, out["accepted"] as? Bool == true, out["answers"] == nil,
          out["answer"] == nil, out["cancelled"] as? Bool != true
        {
          return
        }
        clear(id)
      case "message":
        if text(p["role"]) == "user" { pending.removeAll() }
      default: break
      }
    case "event_msg":
      switch kind {
      case "item_completed":
        if let item = p["item"] as? Object, text(item["type"]) == "AgentMessage",
          text(item["delivery"]) == "async", item["questions"] != nil
        {
          add(text(item["id"]), item, true)
        }
      case "request_user_input", "request_user_input_async":
        add(id, p, kind.hasSuffix("_async"))
      case "user_input_response", "request_user_input_response", "request_user_input_cancelled",
        "user_input_dismissed", "user_input_answered":
        clear(id)
      case "task_complete", "turn_complete":
        pending.removeAll { !$0.asynchronous }
      case "turn_aborted", "task_failed", "task_started", "turn_started", "user_message":
        pending.removeAll()
      default: break
      }
    default: break
    }
  }
}

// Confined to one background queue. Follow appended lines including partial writes,
// with a bounded lookback on first launch. Do not store the transcript or answers.
final class CodexQuestions {
  private struct Cursor {
    var inode: UInt64 = 0, offset: UInt64 = 0
    var modified = Date.distantPast
    var state = QuestionState()
    var fragment = Data()
    var skipping = false
    mutating func ingest(_ data: Data) {
      var i = data.startIndex
      while i < data.endIndex {
        let next = data[i...].firstIndex(of: 10) ?? data.endIndex
        if !skipping {
          if fragment.count + next - i > 262144 {
            skipping = true
            fragment.removeAll()
          } else {
            fragment.append(data[i..<next])
          }
        }
        if next == data.endIndex { break }
        if !skipping { state.consume(fragment) }
        fragment.removeAll(keepingCapacity: true)
        skipping = false
        i = next + 1
      }
    }
    mutating func update(_ url: URL) {
      guard let attributes = try? fm.attributesOfItem(atPath: url.path),
        attributes[.type] as? FileAttributeType == .typeRegular,
        let size = attributes[.size] as? UInt64,
        let fileID = attributes[.systemFileNumber] as? UInt64,
        let stamp = attributes[.modificationDate] as? Date
      else {
        self = Cursor()
        return
      }
      if inode == fileID && size == offset && modified == stamp { return }
      guard let file = try? FileHandle(forReadingFrom: url) else { return }
      defer { try? file.close() }
      if inode != fileID || size <= offset {
        self = Cursor()
        inode = fileID
        offset = size - min(size, 4 * 1024 * 1024)
        if offset > 0 {
          offset -= 1
          skipping = true
        }
      }
      modified = stamp
      do {
        try file.seek(toOffset: offset)
        let end = min(size, offset + 8 * 1024 * 1024)
        while offset < end {
          guard let data = try file.read(upToCount: min(524288, Int(end - offset))), !data.isEmpty
          else { break }
          ingest(data)
          offset += UInt64(data.count)
        }
      } catch { return }
    }
  }
  private var cursors = [URL: Cursor]()
  func scan(_ sources: [CodexSource]) -> [String: [CodexQuestion]] {
    let paths = Set(sources.map(\.url))
    cursors = cursors.filter { paths.contains($0.key) }
    var found = [String: [CodexQuestion]]()
    for source in sources {
      cursors[source.url, default: Cursor()].update(source.url)
      if let q = cursors[source.url]?.state.pending, !q.isEmpty { found[source.session.id] = q }
    }
    return found
  }
}
