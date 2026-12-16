import AppKit
import Carbon
import Foundation

@main struct Check {
  static func main() throws {
    if CommandLine.arguments.contains("--movie") {
      let img = NSImage(contentsOfFile: "Assets/Studio.png")!.cgImage(
        forProposedRect: nil, context: nil, hints: nil)!
      let c = CGContext(
        data: nil, width: 1152, height: 768, bitsPerComponent: 8, bytesPerRow: 4608,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.scaleBy(x: 0.75, y: 0.75)
      for frame in 0..<288 {
        let t = Double(frame) / 24
        c.draw(img, in: CGRect(x: 0, y: 0, width: 1536, height: 1024))
        c.saveGState()
        c.translateBy(x: 0, y: 1024)
        c.scaleBy(x: 1, y: -1)
        let states: [Phase] = [
          t < 4 ? .running : .waiting, .idle, t < 8 ? .idle : .running, t < 9 ? .running : .done,
        ]
        let actors = states.enumerated().compactMap { i, p -> Actor? in
          let age = i == 3 ? t - 2 : (i == 0 && t >= 4 ? t - 4 : t + 3)
          return age >= 0 ? Actor(slot: i, phase: p, age: age) : nil
        }
        Paint(g: c).animate(actors, time: t)
        c.restoreGState()
        FileHandle.standardOutput.write(Data(bytes: c.data!, count: 4608 * 768))
      }
      return
    }
    let a = SessionWindow(title: "Other", main: true, focused: true, minimized: false)
    let b = SessionWindow(title: "Project", main: false, focused: false, minimized: true)
    precondition(SessionWindow.target([a, b], title: "project") == 1)
    precondition(SessionWindow.target([a, b], title: "Unknown") == 0)
    precondition(SessionWindow.target([b], title: "Herdr") == 0)
    precondition(SessionWindow.target([b, b], title: "Project") == nil)
    precondition(SessionWindow.target([], title: "") == nil)
    let tmp = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(
      UUID().uuidString)
    Inbox.dir = tmp
    try Inbox.prepare()
    defer { try? fm.removeItem(at: tmp) }
    let room = tmp.appendingPathComponent("room")
    try fm.createDirectory(at: room, withIntermediateDirectories: true)
    precondition(!Catalog.populated("") && !Catalog.populated("/") && !Catalog.populated(home.path))
    precondition(!Catalog.populated(room.path))
    try Data().write(to: room.appendingPathComponent(".DS_Store"))
    precondition(!Catalog.populated(room.path))
    try Data().write(to: room.appendingPathComponent("main.swift"))
    precondition(Catalog.populated(room.path))
    print(
      "PASS: projectless, home, empty and hidden-only folders excluded, populated folders included")
    let stampNow = Date().timeIntervalSince1970
    let screen = CGRect(x: -1440, y: -270, width: 1440, height: 840)
    var prefs = DockConfig()
    for small in [false, true] {
      prefs.small = small
      for n in [0, 1, 7, 100] {
        let base = DockLayout(screen: screen, prefs: prefs, count: n)
        for point in [CGPoint(x: -1430, y: 980), CGPoint(x: -8, y: -410)] {
          let cfg = base.moved(pointer: point, fromTop: 15)
          let layout = DockLayout(screen: screen, prefs: cfg, count: n)
          precondition(screen.contains(layout.expanded) && screen.contains(layout.tab))
          precondition(layout.slots == min(n, 6))
          precondition(cfg.edge == (point.x < screen.midX ? .left : .right))
          precondition(cfg.fraction == (point.y < screen.minY ? 0 : 1))
          let card = layout.beside(size: CGSize(width: 306, height: 142), centerY: point.y)
          precondition(screen.contains(card) && !card.intersects(layout.expanded))
        }
      }
    }
    var sample = Session(
      provider: "Test", key: "demo", title: "Demo", cwd: "", source: "",
      phase: .done, time: stampNow)
    precondition(DockFilter.all.includes(sample, now: stampNow))
    precondition(!DockFilter.all.includes(sample, now: stampNow + 1801))
    sample.phase = .idle
    precondition(!DockFilter.active.includes(sample, now: stampNow))
    sample.phase = .running
    precondition(DockFilter.active.includes(sample, now: stampNow))
    precondition(!DockFilter.alerts.includes(sample, now: stampNow))
    sample.phase = .waiting
    precondition(DockFilter.alerts.includes(sample, now: stampNow))
    print("PASS: secondary display, both dock edges, clamping, sizes, overflow and filters")
    var order = DockOrder()
    var newer = sample, older = sample, third = sample
    newer.key = "newer"
    older.key = "older"
    third.key = "third"
    older.time -= 60
    third.time -= 120
    newer.phase = .running
    older.phase = .running
    third.phase = .running
    func checkOrder(_ offset: Double, _ expected: [Session]) {
      let all = [third, older, newer]
      order.update(all, now: stampNow + offset)
      precondition(order.rows(all, now: stampNow + offset) == expected)
      precondition(order.rows(all, query: "Demo") == expected)
    }
    checkOrder(0, [newer, older, third])
    newer.phase = .done
    newer.time = stampNow + 1
    checkOrder(1, [newer, older, third])
    older.time = stampNow + 2
    checkOrder(2, [older, newer, third])
    third.phase = .waiting
    checkOrder(3, [third, older, newer])
    newer.time = stampNow + 4
    older.time = stampNow + 4
    checkOrder(4, [third, older, newer])
    newer.phase = .running
    checkOrder(5, [third, newer, older])
    older.phase = .waiting
    older.requestID = "approval"
    checkOrder(6, [older, third, newer])
    third.time = stampNow + 7
    checkOrder(7, [older, third, newer])
    older.phase = .running
    older.requestID = nil
    checkOrder(8, [third, older, newer])
    newer.phase = .done
    newer.time = stampNow + 9
    checkOrder(9, [third, older, newer])
    let both = [older, newer]
    precondition(order.rows(both, filter: .active) == [older])
    precondition(order.rows(both, now: stampNow + 1809) == [older])
    precondition(order.rows(both, query: "Finished", now: stampNow + 1809) == [newer])
    let workEvent: Object = ["type": "event_msg", "timestamp": "2026-12-15T13:00:00.200Z"]
    precondition(codexWorkTime(workEvent, ["type": "item_completed"]) != nil)
    precondition(codexWorkTime(workEvent, ["type": "token_count"]) == nil)
    precondition(codexWorkTime(workEvent, ["type": "task_complete"]) == nil)
    print("PASS: requests first, latest work next, completions stay in place in dock and search")
    let oldDock = Data(#"{"enabled":true,"autoHide":true,"small":true,"animate":false,"edge":"Left","filter":"Active","display":"test","fraction":0.2}"#.utf8)
    let migrated = try JSONDecoder().decode(DockConfig.self, from: oldDock)
    precondition(migrated.expansion == .hover && migrated.freezeOrder && migrated.small && migrated.display == "test")
    let receiptStore = UserDefaults(suiteName: "relay.receipts.test.\(getpid())")!
    var receipts = DockReceipts(receiptStore)
    precondition(receipts.unread(newer))
    receipts.mark(newer)
    precondition(!DockReceipts(receiptStore).unread(newer))
    var resumed = newer
    resumed.phase = .running
    receipts.resetRunning([resumed])
    precondition(receipts.unread(newer))
    receiptStore.removePersistentDomain(forName: "relay.receipts.test.\(getpid())")
    precondition(DockOrder.frozen([third, older, newer], previous: [newer, older]) == [newer, older, third])
    let fields = DockActivity(["completed": 3, "total": 2])
    precondition(fields.completed == nil)
    precondition(DockActivity.action(["type":"function_call","name":"exec_command","arguments":#"{"cmd":"npm test"}"#]) == "Running tests")
    var plan = DockActivity()
    plan.observe(["type": "function_call", "name":"update_plan", "arguments":
      #"{"plan":[{"step":"Fix API","status":"completed"},{"step":"Verify fix","status":"in_progress"}]}"#])
    precondition(plan.steps == ["Fix API"] && plan.completed == 1 && plan.total == 2 && plan.label == "Verify fix")
    print("PASS: dock migration, read receipts, hover freeze and work signals")
    var keys = HotKeys()
    precondition(keys.switcher.display == "⌃ ⌥ Space" && keys.dockSearch.display == "⌃ ⌥ F")
    precondition(keys.conflict(keys.switcher, except: .dockSearch) == .switcher)
    precondition(keys.conflict(keys.switcher, except: .switcher) == nil)
    precondition(!HotKey(code: 3, mods: UInt32(shiftKey), key: "F").valid)
    precondition(HotKey(code: 40, mods: UInt32(cmdKey | shiftKey), key: "K").display == "⇧ ⌘ K")
    precondition(HotKey.name(code: 49, characters: " ") == "Space")
    precondition(HotKey.name(code: 0, characters: "a") == "A")
    keys.dockSearch = HotKey(code: 40, mods: UInt32(cmdKey | optionKey), key: "K")
    let keyStore = UserDefaults(suiteName: "relay.check.\(getpid())")!
    keys.save(keyStore)
    precondition(HotKeys.read(keyStore) == keys)
    keyStore.removePersistentDomain(forName: "relay.check.\(getpid())")
    print("PASS: shortcut defaults, display, validation, conflicts and persistence")
    var archivedCodex = Session(
      provider: "Codex", key: "019f279e-a9a3-77a3-871c-8ba9aee7cb7f", title: "Old", cwd: "/tmp/it's",
      source: "Codex archive", phase: .saved, time: 0)
    precondition(archivedCodex.archived)
    precondition(
      archivedCodex.resumeCommand
        == "cd -- '/tmp/it'\\''s' && codex resume 019f279e-a9a3-77a3-871c-8ba9aee7cb7f")
    archivedCodex.source = "Codex thread"
    precondition(!archivedCodex.archived)
    let desktop = Session(
      provider: "Claude Code", key: "60b1d32e-88f2-4a05-ba10-7958c9e9720d", title: "D", cwd: "",
      source: "Desktop archive", phase: .saved, time: 0, desktop: "local_x")
    precondition(desktop.archived && desktop.resumeCommand == "claude --resume " + desktop.key)
    precondition(sample.resumeCommand == nil && !sample.archived)
    precondition(appleScriptString("a \"b\" \\c") == "\"a \\\"b\\\" \\\\c\"")
    let skillRoot = tmp.appendingPathComponent("skill-home")
    for (dir, body) in [
      (".claude/skills/alpha", "---\nname: alpha\ndescription: \"Quoted: with colon\"\n---\n# A"),
      (".claude/skills/no-header", "# none"),
      (".codex/skills/beta", "---\nname: beta\ndescription: plain\n---\n"),
    ] {
      let d = skillRoot.appendingPathComponent(dir)
      try! fm.createDirectory(at: d, withIntermediateDirectories: true)
      try! Data(body.utf8).write(to: d.appendingPathComponent("SKILL.md"))
    }
    let skills = SkillIndex.scan(projects: [], home: skillRoot)
    precondition(skills.map(\.name) == ["alpha", "no-header", "beta"])
    precondition(skills[0].summary == "Quoted: with colon" && skills[2].provider == "Codex")
    let spawned = codexSubagent(
      #"{"subagent":{"thread_spawn":{"parent_thread_id":"01a0c30f-e819-7eb2-8401-f833ad4f8850","depth":1,"agent_path":"/root/x","agent_nickname":"Fermat","agent_role":null}}}"#
    )
    precondition(
      spawned?.parent == "01a0c30f-e819-7eb2-8401-f833ad4f8850" && spawned?.nickname == "Fermat"
        && spawned?.role == "")
    precondition(codexSubagent(#"{"subagent":{"other":"guardian"}}"#) == nil)
    precondition(codexSubagent("vscode") == nil && codexSubagent("cli") == nil)
    print("PASS: archived sessions, terminal resume commands, AppleScript quoting and skill index")
    var log = ActivityLog()
    sample.phase = .running
    sample.cwd = "/alpha/work"
    var second = sample
    second.key = "second"
    second.cwd = "/beta/work"
    let rooms = ProjectRoom.group([sample, second])
    precondition(rooms.count == 2 && rooms[0].name != rooms[1].name)
    log.sample([sample, second], at: 100)
    log.sample([sample, second], at: 103)
    sample.phase = .waiting
    log.sample([sample], at: 106)
    log.sample([sample], at: 109)
    let spans = log.tracks[sample.id]!.visible(since: 102, now: 108)
    precondition(
      spans == [
        ActivitySpan(phase: .running, start: 102, end: 106),
        ActivitySpan(phase: .waiting, start: 106, end: 108),
      ])
    precondition(
      log.list(includePast: true, since: 100).count == 2
        && log.list(includePast: false, since: 100).count == 1)
    precondition(log.tracks[second.id]!.spans.last?.end == 103)
    log.sample([sample], at: 401)
    precondition(log.tracks[sample.id]!.spans.count == 3)
    precondition(log.tracks[sample.id]!.visible(since: 110, now: 400).isEmpty)
    log.sample([], at: 2300)
    precondition(log.tracks.isEmpty && log.events.isEmpty)
    print(
      "PASS: project identity, observed durations, missing sessions, sleep gaps and timeline expiry"
    )
    var ext: Object = [
      "provider": "Test", "id": "one", "status": "running", "title": "hello", "updatedAt": stampNow,
    ]
    precondition(Catalog.external(ext, now: stampNow)?.phase == .running)
    precondition(Catalog.external(ext, now: stampNow + 130)?.phase == .offline)
    ext["url"] = "file:///etc"
    precondition(Catalog.external(ext, now: stampNow) == nil)
    let test = Connector(provider: "Claude Code", file: tmp.appendingPathComponent("test.json"))
    try Data(
      #"{"other":1,"hooks":{"Stop":[],"PermissionRequest":[{"hooks":[{"type":"command","command":"other"}]}]}}"#
        .utf8
    ).write(to: test.file)
    for enable in [true, true, false] {
      try test.change(enable: enable, executable: "/tmp/Relay.app/Contents/MacOS/Relay")
      precondition(
        test.enabled == enable && test.groups(read(test.file)!).count == (enable ? 2 : 1))
      precondition(number(read(test.file)!["other"]) == 1)
    }
    let data = Data(
      #"{"hook_event_name":"PermissionRequest","cwd":"/tmp","session_id":"test","tool_name":"Bash","tool_input":{"command":"echo demo"}}"#
        .utf8)
    precondition(Inbox.hook("Codex", data) == "{}")
    try Data().write(to: Inbox.heartbeat)
    let sid = UUID().uuidString
    let folder = tmp.appendingPathComponent("sessions")
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let transcript = folder.appendingPathComponent("rollout-" + sid + ".jsonl")
    let event: Object = [
      "session_id": sid, "turn_id": "active", "transcript_path": transcript.path,
      "hook_event_name": "PermissionRequest", "tool_name": "Bash",
      "tool_input": ["command": "echo demo"], "cwd": "/tmp",
    ]
    let codex = try JSONSerialization.data(withJSONObject: event)
    func context(_ turn: String, _ reviewer: String) -> Data {
      let obj: Object = [
        "type": "turn_context", "payload": ["turn_id": turn, "approvals_reviewer": reviewer],
      ]
      return try! JSONSerialization.data(withJSONObject: obj) + Data([10])
    }
    let large = Data(repeating: 32, count: 1_300_000) + Data([10])
    for ctx in [
      Data(), context("previous", "user"),
      context("previous", "user") + context("active", "auto_review") + large,
      context("active", "unknown"),
    ] {
      try ctx.write(to: transcript)
      let start = Date()
      precondition(Inbox.hook("Codex", codex, timeout: 2, codexRoot: tmp) == "{}")
      precondition(Date().timeIntervalSince(start) < 1 && Inbox.pending().isEmpty)
    }
    try (context("active", "user") + large).write(to: transcript)
    precondition(CodexReview.isManual(event, session: sid, root: tmp))
    for (name, expected) in [
      ("Claude Code", "deny"), ("Codex", "allow"), ("Codex", "handoff"), ("Claude Code", "handoff"),
    ] {
      try Data().write(to: Inbox.heartbeat)
      let sem = DispatchSemaphore(value: 0)
      DispatchQueue.global().async {
        let output = Inbox.hook(name, name == "Codex" ? codex : data, timeout: 3, codexRoot: tmp)
        precondition(expected == "handoff" ? output == "{}" : output.contains(expected))
        sem.signal()
      }
      for _ in 0..<100 where Inbox.pending().isEmpty { Thread.sleep(forTimeInterval: 0.01) }
      guard let req = Inbox.pending().first else { fatalError("Manual request did not arrive") }
      precondition(
        expected == "handoff" ? Inbox.handoff(req) : Inbox.decide(req, allow: expected == "allow"))
      precondition(!Inbox.handoff(req) && !Inbox.decide(req, allow: true))
      precondition(sem.wait(timeout: .now() + 4) == .success && Inbox.pending().isEmpty)
    }
    print(
      "PASS automatic and unknown reviewers return to Codex, manual review, large logs, no-decision handoff"
    )
    precondition(Inbox.hook("Claude Code", data, timeout: 0.15) == "{}")
    print(
      "PASS: extensions, expiry, hook merge/remove, one-shot decisions, denial, timeout and offline fallback"
    )
    var idle: Object = [
      "sessionId": "target", "pid": getpid(), "hostSessionId": "local_test", "status": "idle",
    ]
    var question: Object = [
      "sessionId": "local_test", "cliSessionId": "target", "lastAssistantUuid": "latest",
      "lastTurnEdgeAt": 2000, "latestUserFrameAt": 1500,
      "standingAsk": ["at": 2000],
      "answerBox": ["afterUuid": "latest", "ask": "Pick one", "blocked": true],
      "turnWrapUp": ["asksUser": true],
    ]
    func checkPhase(_ expected: Phase) {
      let signal = LiveClaude(registry: idle, signal: DesktopSignal(question), modified: 0)!
      precondition(signal.phase == expected)
    }
    checkPhase(.waiting)
    question["latestUserFrameAt"] = 2001
    checkPhase(.idle)
    question["latestUserFrameAt"] = 1500
    question.removeValue(forKey: "standingAsk")
    checkPhase(.waiting)
    idle["status"] = "running"
    checkPhase(.running)
    idle["status"] = "idle"
    question["lastAssistantUuid"] = "new"
    checkPhase(.idle)
    question["lastAssistantUuid"] = "latest"
    question["answerBox"] = ["afterUuid": "latest", "ask": "Optional suggestions"]
    checkPhase(.idle)
    question["standingAsk"] = ["at": 2000]
    question["cliSessionId"] = "unrelated"
    checkPhase(.idle)
    question["cliSessionId"] = "target"
    question["isArchived"] = true
    checkPhase(.idle)
    print(
      "PASS: idle registry, blocking choice, later reply, running turn, optional suggestions, stale ID and archive"
    )
    if CommandLine.arguments.contains("--fixtures-only") { return }
    let cat = Catalog()
    let monitor = ClaudeMonitor()
    let began = ProcessInfo.processInfo.systemUptime
    let current = monitor.scan(cat.roots)
    let after = ProcessInfo.processInfo.systemUptime
    let next = monitor.scan(cat.roots)
    print(
      "Fast Claude scans ms", Int((after - began) * 1000),
      Int((ProcessInfo.processInfo.systemUptime - after) * 1000), "sessions", current.count,
      "waiting", next.values.filter { $0.phase == .waiting }.count)
    let snapshot = cat.scan()
    let ss = snapshot.sessions
    let projectSessions = ss.filter { $0.live && snapshot.studioFolders.contains($0.cwd) }
    precondition(projectSessions.allSatisfy { Catalog.populated($0.cwd) })
    print(
      "Studio live", projectSessions.count, "across", ProjectRoom.group(projectSessions).count,
      "nonempty projects, including", projectSessions.filter { $0.provider == "Terminal" }.count,
      "terminal sessions")
    precondition(Set(ss.map(\.id)).count == ss.count)
    for (k, v) in Dictionary(grouping: ss, by: \.provider) {
      print(
        k, v.count, "live", v.filter(\.live).count, "Herdr", v.filter { !$0.pane.isEmpty }.count,
        "desktop", v.filter { !$0.desktop.isEmpty && $0.live }.count,
        Dictionary(grouping: v, by: { $0.phase.rawValue }).mapValues(\.count))
    }
    print(snapshot.warnings)
    let live = ss.filter { $0.provider == "Claude Code" && $0.pid > 0 }
    let ids = Set(
      files(home.appendingPathComponent(".claude/sessions")).filter { $0.pathExtension == "json" }
        .compactMap { read($0)?["sessionId"] as? String })
    print("Claude registry", ids.count, "matched", ids.intersection(live.map(\.key)).count)
    if CommandLine.arguments.contains("--real") {
      precondition(!ids.isEmpty && ids.isSubset(of: live.map(\.key)))
      precondition(
        live.filter { $0.host == "Herdr" }.allSatisfy {
          !$0.pane.isEmpty && paneInfo($0.pane)?.1 == $0.pid
        })
      print("Verified foreground PID matches and registry coverage")
    }
  }
}
