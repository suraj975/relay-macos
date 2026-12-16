#if SIGNAL_TEST
  import AppKit
  extension App {
    func checkSignals() {
      precondition(Bundle.main.bundleIdentifier == "local.relay.signalcheck")
      let tmp = smoke!.appendingPathComponent(UUID().uuidString)
      let sessions = tmp.appendingPathComponent("sessions")
      let base = tmp.appendingPathComponent("desktop")
      let account = base.appendingPathComponent("org/profile")
      try! fm.createDirectory(at: account, withIntermediateDirectories: true)
      try! fm.createDirectory(at: sessions, withIntermediateDirectories: true)
      Inbox.dir = tmp.appendingPathComponent("Requests")
      try! Inbox.prepare()
      model.rootsForTesting = [tmp]
      model.monitor.base = base
      model.busy = true
      model.indexing = true
      model.dockPrefs.config = DockConfig()
      model.normal = (0..<10).map { i in
        Session(
          provider: "Codex", key: "other-\(i)", title: "Other session", cwd: tmp.path,
          source: "Test", phase: .idle, time: Date().timeIntervalSince1970)
      }
      model.folderQueue.isSuspended = true
      model.validateFolders([tmp.path], force: true)
      precondition(!model.checking.isEmpty)
      model.combine()
      installDock()
      window.close()
      let d = dock!
      let desktop = account.appendingPathComponent("local_example.json")
      let registry = sessions.appendingPathComponent("\(getpid()).json")
      func write(_ obj: Object, _ path: URL) {
        try! JSONSerialization.data(withJSONObject: obj).write(to: path, options: .atomic)
      }
      let reg: Object = [
        "sessionId": "sample", "hostSessionId": "local_example", "name": "Example", "cwd": tmp.path,
        "pid": getpid(), "status": "idle", "statusUpdatedAt": 1000,
      ]
      var record: Object = [
        "sessionId": "local_example", "cliSessionId": "sample", "lastAssistantUuid": "reply",
        "lastTurnEdgeAt": 1000, "latestUserFrameAt": 900,
      ]
      write(reg, registry)
      write(record, desktop)
      model.beginUpdates()
      var times = [Int]()
      func check(_ phase: Phase, _ started: Double, _ then: @escaping () -> Void) {
        let ms = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
        if let b = d.buttons.first(where: { $0.session.key == "sample" }), b.session.phase == phase
        {
          if phase == .waiting {
            precondition(d.buttons.first === b && d.window.isVisible && !d.collapsed)
            precondition(d.document.visibleRect.intersects(b.frame))
            precondition(d.more.title.contains("!"))
          }
          times.append(ms)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.025, execute: then)
        } else {
          precondition(ms < 3000, "Status not visible in three seconds")
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { check(phase, started, then) }
        }
      }
      func cycle(_ i: Int) {
        if i == 6 {
          precondition(!model.checking.isEmpty)
          model.folderQueue.cancelAllOperations()
          model.folderQueue.isSuspended = false
          model.timer?.cancel()
          print(
            "PASS idle, blocked, answered, waiting, running, idle, standing ask. Native dock latency (ms)",
            times)
          try? fm.removeItem(at: tmp)
          NSApp.terminate(nil)
          return
        }
        var changed = reg
        if i == 0 {
          d.scroll.contentView.scroll(to: NSPoint(x: 0, y: 220))
          d.tuck()
          record["answerBox"] = ["afterUuid": "reply", "blocked": true, "ask": "Which option?"]
          record["turnWrapUp"] = ["asksUser": true]
          record["standingAsk"] = ["at": 1000]
        } else if i == 1 {
          record["latestUserFrameAt"] = 1500
        } else if i == 2 {
          changed["status"] = "waiting_for_input"
        } else if i == 3 {
          changed["status"] = "running"
        } else if i == 5 {
          record["standingAsk"] = ["at": 2500]
          record["lastTurnEdgeAt"] = 2500
          record.removeValue(forKey: "answerBox")
          record.removeValue(forKey: "turnWrapUp")
        }
        let begin = ProcessInfo.processInfo.systemUptime
        write(record, desktop)
        if (2...4).contains(i) { write(changed, registry) }
        let expected: [Phase] = [.waiting, .idle, .waiting, .running, .idle, .waiting]
        check(expected[i], begin) {
          self.model.combine()
          precondition(self.model.sessions.first { $0.key == "sample" }?.phase == expected[i])
          cycle(i + 1)
        }
      }
      check(.idle, ProcessInfo.processInfo.systemUptime) { cycle(0) }
    }
  }
#endif
