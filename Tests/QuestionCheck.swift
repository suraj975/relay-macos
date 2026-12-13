#if QUESTION_TEST
  import AppKit
  extension App {
    func checkQuestions() {
      precondition(Bundle.main.bundleIdentifier == "local.relay.questioncheck")
      let base = smoke!.appendingPathComponent(UUID().uuidString)
      try! fm.createDirectory(at: base, withIntermediateDirectories: true)
      let log = base.appendingPathComponent("sample.jsonl")
      let file = FileManager.default
      file.createFile(atPath: log.path, contents: nil)
      let output = try! FileHandle(forWritingTo: log)
      func write(_ obj: Object) {
        try! output.write(contentsOf: JSONSerialization.data(withJSONObject: obj) + Data([10]))
      }
      let names = [
        "Relay", "Storefront", "Studio", "Backend", "Research", "Catalog", "CLI", "Archive",
      ]
      let tools = [
        "Codex", "Claude Code", "Codex", "Terminal", "Claude Code", "Codex", "Claude Code", "Codex",
      ]
      let phases: [Phase] = [.running, .running, .running, .failed, .done, .idle, .idle, .idle]
      let now = Date().timeIntervalSince1970
      model.normal = names.indices.map { i in
        Session(
          provider: tools[i], key: "demo-\(i)",
          title: [
            "Prepare the Mac release", "Build checkout", "Generate previews", "Run tests",
            "Research ideas", "Check prices", "Audit changes", "Summarize issues",
          ][i], cwd: "/dev/" + names[i], source: tools[i], phase: phases[i],
          time: now - Double(i * 60))
      }
      let source = CodexSource(session: model.normal[0], url: log)
      let id = source.session.id
      let monitor = CodexQuestions()
      let q: Object = [
        "title": "Which build should I prepare?",
        "options": ["Local DMG", "Signed release", "Both builds"],
      ]
      let call = UUID().uuidString
      let ask: Object = [
        "type": "response_item",
        "payload": [
          "type": "function_call", "name": "request_user_input_async",
          "arguments": ["questions": [q]], "call_id": call,
        ] as Object,
      ]
      func event(_ kind: String, _ args: Object = [:]) -> Object {
        ["type": "event_msg", "payload": args.merging(["type": kind]) { _, new in new }]
      }
      func result(_ output: String) -> Object {
        [
          "type": "response_item",
          "payload": ["type": "function_call_output", "call_id": call, "output": output],
        ]
      }
      func read() -> [CodexQuestion] { monitor.scan([source])[id] ?? [] }
      write(event("task_started"))
      write([
        "type": "response_item",
        "payload": ["type": "message", "role": "assistant", "content": "Question?"],
      ])
      let partial = try! JSONSerialization.data(withJSONObject: ask)
      try! output.write(contentsOf: partial.prefix(10))
      precondition(read().isEmpty)
      try! output.write(contentsOf: partial.dropFirst(10) + Data([10]))
      precondition(read().first?.fields.first?.options.count == 3)
      write(
        event(
          "item_completed",
          [
            "item": ["type": "AgentMessage", "delivery": "async", "id": call, "questions": [q]]
              as Object
          ]))
      write(result(#"{"accepted":true}"#))
      write(event("token_count"))
      write(event("task_complete"))
      precondition(read().count == 1)
      try! output.write(contentsOf: Data(repeating: 65, count: 5_300_000) + Data([10]))
      precondition(read().count == 1)
      write(event("user_input_dismissed", ["call_id": "other"]))
      precondition(read().count == 1)
      write(event("user_input_dismissed", ["call_id": call]))
      precondition(read().isEmpty)
      write(
        event("request_user_input", ["call_id": call, "questions": [["question": "What name?"]]]))
      precondition(read().first?.choices == "")
      write(result(#"{"answers":{"name":"test"}}"#))
      precondition(read().isEmpty)
      write(ask)
      write(event("turn_aborted"))
      precondition(read().isEmpty)
      write(ask)
      write(event("task_started"))
      precondition(read().isEmpty)
      print(
        "PASS partial append, deduplication, async acknowledgement, background work, oversized output, free text, answers, cancellation and next turn"
      )
      model.codexSources = [source]
      model.studioFolders = Set(model.normal.map(\.cwd))
      model.mode = .studio
      model.studioTab = .overview
      model.dockPrefs.config = DockConfig()
      model.dockPrefs.config.edge = .left
      model.dockPrefs.config.animate = false
      model.combine()
      installDock()
      let d = dock!
      d.tuck()
      model.busy = true
      model.polling = true  // Keep live Claude sessions out of this isolated fixture.
      model.indexing = true
      Inbox.dir = base.appendingPathComponent("Requests")
      try! Inbox.prepare()
      model.beginUpdates()
      let started = ProcessInfo.processInfo.systemUptime
      write(ask)
      write(result(#"{"accepted":true}"#))
      func wait(_ waiting: Bool, _ then: @escaping () -> Void) {
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        precondition(elapsed < 7)
        if (model.sessions.first { $0.id == id }?.question != nil) == waiting {
          print("Dock and model question", waiting, "at", Int(elapsed * 1000), "ms")
          then()
        } else {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { wait(waiting, then) }
        }
      }
      wait(true) { [self] in
        precondition(d.buttons.first?.session.id == id && !d.collapsed)
        precondition(model.waiting.first?.id == id && model.requests.isEmpty)
        precondition(model.activity.tracks[id]?.session.question?.summary == q["title"] as? String)
        d.showPreview(d.buttons[0])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
          func snap(_ view: NSView, _ name: String) {
            view.layoutSubtreeIfNeeded()
            let rect = view.bounds
            let rep = view.bitmapImageRepForCachingDisplay(in: rect)!
            view.cacheDisplay(in: rect, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(
              to: smoke!.appendingPathComponent(name + ".png"))
          }
          snap(d.container, "Dock")
          snap(d.preview.contentView!, "Preview")
          snap(window.contentView!, "Question")
          d.hidePreview()
          var selected = ""
          d.select = { selected = $0.id }
          d.buttons[0].performClick(nil)
          precondition(selected == id)
          let other = CodexQuestion(
            UUID().uuidString, ["questions": [["title": "Another option?"]]], async: true)!
          let first = model.waiting[0].question!
          d.tuck()
          model.pendingQuestions[id] = [first, other]
          model.combine()
          precondition(!d.collapsed && d.buttons[0].session.questions.count == 2)
          model.hideQuestion(first)
          precondition(model.waiting[0].question == other)
          write(["type": "response_item", "payload": ["type": "message", "role": "user"]])
          wait(false) { [self] in
            precondition(
              model.waiting.isEmpty
                && d.buttons.first(where: { $0.session.id == id })?.session.phase == .running)
            model.timer?.cancel()
            try! output.close()
            try! fm.removeItem(at: base)
            print(
              "PASS native question, priority, dock wake, direct session selection, Overview, reply clears alert"
            )
            NSApp.terminate(nil)
          }
        }
      }
    }
  }
#endif
