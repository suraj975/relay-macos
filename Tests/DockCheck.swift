#if DOCK_TEST
  import AppKit

  extension App {
    func capture(_ view: NSView, _ name: String) {
      view.layoutSubtreeIfNeeded()
      let rect = view.bounds
      guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else { fatalError(name) }
      view.cacheDisplay(in: rect, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: smoke!.appendingPathComponent(name + ".png"))
    }
    func checkDock() {
      precondition(Bundle.main.bundleIdentifier == "local.relay.dockcheck")
      model.dockPrefs.config = DockConfig()
      model.mode = .studio
      installDock()
      let d = dock!
      let prefs = model.dockPrefs
      let screen = d.activeScreen.visibleFrame
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [self] in
        precondition(d.window.isVisible && !d.window.canBecomeKey && !d.window.hidesOnDeactivate)
        precondition(d.window.frame == d.layout.expanded && d.buttons.count == 4)
        capture(d.container, "right")
        let original = model.normal
        let five: [Phase] = [.waiting, .running, .idle, .done, .failed]
        prefs.config.animate = false
        let now = Date().timeIntervalSince1970
        model.normal = five.enumerated().map { i, phase in
          Session(
            provider: "Claude Code", key: "sample-\(i)", title: "Example", cwd: "/dev/storefront",
            source: "Demo", phase: phase, time: now - Double(i))
        }
        model.combine()
        for small in [false, true] {
          prefs.config.small = small
          precondition(
            d.buttons.map { $0.session.phase } == five
              && d.buttons.allSatisfy { $0.session.robotColor == 0 })
          precondition(d.buttons.allSatisfy { $0.frame.width == (small ? 44 : 72) })
          capture(d.container, small ? "Compact" : "Regular")
        }
        let sameButton = d.buttons[0]
        for phase in five {
          model.normal[0].phase = phase
          model.combine()
          let picker = Mini(m: model, close: {}, panel: true)
          precondition(picker.matches.map(\.id) == d.buttons.map { $0.session.id })
          precondition(
            d.buttons[0] === sameButton && sameButton.session.phase == phase
              && sameButton.clockTime == 0)
        }
        model.normal[3].phase = .waiting
        model.normal[2].phase = .running
        model.combine()
        func checkOrder(_ expected: [Int]) {
          let keys = expected.map { "sample-\($0)" }
          precondition(d.buttons.map { $0.session.key } == keys)
          precondition(Mini(m: model, close: {}, panel: true).matches.map(\.key) == keys)
        }
        checkOrder([3, 2, 0, 1, 4])
        model.normal[1].time = Date().timeIntervalSince1970
        model.combine()
        checkOrder([3, 1, 2, 0, 4])
        model.normal[2].phase = .done
        model.normal[2].time = Date().timeIntervalSince1970
        model.combine()
        checkOrder([3, 1, 2, 0, 4])
        prefs.config.small = false
        prefs.config.expansion = .always
        prefs.config.hoverDelay = 0.5
        precondition(d.window.frame.width == 332 && DockPreferences().config == prefs.config)
        let names = ["Docs site", "Atlas API", "Orbit Mobile", "Storefront", "Northstar"]
        for i in names.indices { model.normal[i].cwd = "/dev/" + names[i] }
        model.normal[0].phase = .idle
        model.normal[4].phase = .idle
        model.normal[1].desktop = "local_demo"
        model.normal[2].desktop = "local_demo"
        model.normal[1].title = "Fix token refresh"
        model.normal[1].preview = DockActivity([
          "activity": "Running tests", "completed": 18, "total": 24,
          "steps": ["Updated auth middleware", "Added regression tests"],
        ])
        model.normal[2].title = "Fix the iOS login redirect"
        model.normal[2].preview = DockActivity([
          "result": "Fixed the login redirect on iOS.",
          "filesChanged": 3, "testsPassed": 12,
        ])
        model.combine()
        d.showPreview(d.buttons[1])
        capture(d.container, "Wide")
        capture(d.preview.contentView!, "Live")
        precondition(d.buttons[2].unread && !d.preview.ignoresMouseEvents)
        d.showPreview(d.buttons[2])
        capture(d.preview.contentView!, "Result")
        precondition(d.buttons[2].unread)
        model.markRead(d.buttons[2].session)
        precondition(!d.buttons[2].unread)
        prefs.config.expansion = .never
        d.setExpanded(true)
        precondition(!d.wide && d.window.frame.width == 82)
        prefs.config.expansion = .hover
        d.setExpanded(true)
        precondition(d.wide && d.window.frame.width == 332)
        d.leaveDock()
        precondition(!d.wide && d.window.frame.width == 82)
        print("PASS: dock expansion modes, live and unread cards, mark as read")
        prefs.config = DockConfig()
        model.normal = original
        model.combine()
        print("PASS: same session, five reactions, fixed provider, both sizes and motion off")
        d.showPreview(d.buttons[0])
        precondition(d.preview.frame.maxX < d.window.frame.minX)
        capture(d.preview.contentView!, "peek")
        window.close()
        precondition(!window.isVisible && d.window.isVisible)
        func send(_ type: NSEvent.EventType, _ p: CGPoint, clicks: Int = 1) {
          let w = d.window
          let event = NSEvent.mouseEvent(
            with: type, location: w.convertPoint(fromScreen: p), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
            context: nil, eventNumber: 1, clickCount: clicks, pressure: 1)!
          w.sendEvent(event)
        }
        func move(_ to: CGPoint) {
          send(.leftMouseDown, CGPoint(x: d.window.frame.midX, y: d.window.frame.maxY - 14))
          precondition(d.dragOffset != nil)
          send(.leftMouseDragged, to)
          send(.leftMouseUp, to)
          precondition(d.dragOffset == nil && screen.contains(d.window.frame))
          precondition(DockPreferences().config == d.config)
        }
        move(CGPoint(x: screen.minX + 20, y: screen.minY + 30))
        precondition(
          d.config.edge == .left && d.config.fraction == 0 && d.window.frame.minX == screen.minX + 6
        )
        d.showPreview(d.buttons[1])
        precondition(d.preview.frame.minX > d.window.frame.maxX)
        move(CGPoint(x: screen.minX + 20, y: screen.maxY - 1))
        precondition(d.config.edge == .left && d.config.fraction == 1)
        move(CGPoint(x: screen.maxX - 20, y: screen.midY))
        precondition(d.config.edge == .right && d.window.frame.maxX == screen.maxX - 6)
        d.center()
        precondition(d.config.fraction == 0.5)
        prefs.config.small = true
        prefs.config.filter = .alerts
        precondition(d.buttons.count == 1 && d.window.frame.width == 54)
        prefs.config.autoHide = true
        d.tuck()
        precondition(d.window.frame.width == 16)
        d.reveal()
        precondition(d.window.frame.width == 54)
        toggleDock()
        precondition(!d.window.isVisible)
        toggleDock()
        precondition(d.window.isVisible)
        prefs.config = DockConfig()
        model.requests = [
          Request(
            id: UUID().uuidString, provider: "Claude Code", session: "1", folder: "/dev/storefront",
            tool: "Bash", input: "echo example", expires: Date().timeIntervalSince1970 + 90,
            pid: getpid())
        ]
        model.combine()
        d.buttons[0].performClick(nil)
        precondition(
          window.isVisible && model.scope == .inbox && model.selected?.key == "1"
            && model.requests.count == 1)
        model.requests = []
        model.normal += (5...12).map {
          Session(
            provider: "Codex", key: String($0), title: "Build \($0)", cwd: "/dev/storefront",
            source: "Codex thread", phase: .running, time: 0)
        }
        model.combine()
        precondition(
          d.buttons.count == 12 && d.layout.slots <= 6
            && d.document.bounds.height > d.scroll.frame.height)
        var selected = ""
        d.select = { selected = $0.key }
        let expected = d.buttons[8].session.key
        d.buttons[8].performClick(nil)
        precondition(selected == expected)
        let previous = model.normal
        model.normal[0].phase = .running
        model.normal += (13...21).map {
          Session(
            provider: "Codex", key: String($0), title: "Build \($0)", cwd: "/dev/relay",
            source: "Codex thread", phase: .running, time: 0)
        }
        model.combine()
        for small in [false, true] {
          prefs.config.small = small
          precondition(d.more.title == "+15" && d.more.showsGrid == !small)
          precondition(d.more.frame.midX == d.container.bounds.midX)
          capture(d.container, small ? "OverflowSmall" : "Overflow")
        }
        prefs.config.small = false
        model.normal = previous
        model.combine()
        d.more.performClick(nil)
        precondition(panel.isVisible && panel.frame.maxX < d.window.frame.minX)
        panel.orderOut(nil)
        precondition(!d.searchButton.isHidden && d.searchButton.frame.maxY <= d.scroll.frame.minY)
        precondition(
          !d.refreshButton.isHidden && d.refreshButton.frame.minX >= d.searchButton.frame.maxX
            && d.refreshButton.frame.maxX <= d.container.bounds.maxX)
        d.refreshButton.performClick(nil)
        precondition(model.refreshing)
        d.searchButton.performClick(nil)
        precondition(panel.isVisible && panel.frame.maxX < d.window.frame.minX)
        panel.orderOut(nil)
        d.tuck()
        d.search()
        precondition(!d.collapsed && panel.isVisible)
        panel.orderOut(nil)
        d.gear.performClick(nil)
        precondition(model.settings && model.dockTab)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
          capture(window.attachedSheet!.contentView!, "settings")
          model.dockTab = false
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
            precondition(window.attachedSheet != nil)
            capture(window.attachedSheet!.contentView!, "connections")
            print(
              "PASS dock drag, edges, limits, persistence, closed window, preview, filters, auto-hide, toggle, request review, selection, overflow, switcher, dock search, refresh and settings"
            )
            model.settings = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
              precondition(window.attachedSheet == nil)
              NSApp.terminate(nil)
            }
          }
        }
      }
    }
  }
#endif
