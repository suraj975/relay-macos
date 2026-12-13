#if STUDIO_TEST
  import AppKit
  import SwiftUI

  extension App {
    func checkOverview(_ index: Int) {
      let names = ["Live", "Project", "Request", "Compact", "Review"]
      guard index < names.count else {
        print(
          "PASS project filtering, live list, folding, global request, compact screen, and inline approval eligibility"
        )
        NSApp.terminate(nil)
        return
      }
      let now = Date().timeIntervalSince1970
      let namesByProject = [
        "Storefront", "Atlas Mobile", "Library", "Checkout", "Forecast", "Crossword",
        "Recipes", "Dashboard", "Compass", "Calendar", "Watchtower",
        "Orbit", "Reporting", "Design Kit",
      ]
      let entries = [
        "Refresh the product catalog", "Improve onboarding",
        "Index the library", "Verify coupon codes",
        "Check the shopping cart", "zsh", "Render the weekend forecast",
        "Build a word list", "Sort by ingredients", "Cache weekly summaries",
        "Test notification settings", "Fix map toolbar", "Sync calendars",
        "Add uptime checks", "Replay the simulation", "Export a PDF", "Check book covers",
        "Component library",
      ]
      let mapping = [0, 1, 2, 3, 0, 0, 4, 5, 6, 7, 1, 8, 9, 10, 11, 12, 2, 13]
      let asking = index >= 2
      var log = ActivityLog()
      var rows = [Session]()
      for t in stride(from: 1800, through: 0, by: -6) {
        rows = []
        for i in entries.indices {
          let target: Phase =
            i == 0 ? .running : i < 4 ? .done : i == 4 && asking ? .waiting : .idle
          let p: Phase =
            t <= 60 * (1 + i % 7) ? target : ((t + 90 * i) % 450 < 180 ? .idle : .running)
          let provider =
            i == 5 ? "Terminal" : [1, 2, 10, 11, 16].contains(i) ? "Codex" : "Claude Code"
          rows.append(
            Session(
              provider: provider, key: "demo-\(i)", title: entries[i],
              cwd: "/Projects/" + namesByProject[mapping[i]], source: "Example", phase: p,
              time: now - Double(i * 60), desktop: i == 0 ? "local_example" : ""))
        }
        log.sample(rows, at: now - Double(t))
      }
      let all = log.list(includePast: false, since: now - 1800)
      precondition(log.tracks[rows[0].id]?.spans.last?.start == now - 60)
      var selection = OverviewSelection()
      let group = ProjectRoom.group(all).first { $0.name == "Storefront" }!
      let req = Request(
        id: UUID().uuidString, provider: "Claude Code", session: "demo-4",
        folder: "/Projects/Storefront", tool: "Bash", input: #"{"command":"npm test"}"#,
        expires: now + 90, pid: getpid())
      var long = req
      long.input = #"{"command":"npm test","other":"also visible"}"#
      precondition(req.inlineCommand == "npm test" && long.inlineCommand == nil)
      func make(_ phase: Phase? = nil, _ searching: Bool = false) -> OverviewList {
        OverviewList(
          all: all, matches: all, phase: phase, selection: selection, searching: searching,
          routed: [rows[4].id])
      }
      precondition(make().rooms.count == 14 && make().rows.count == 18 && make().fold)
      precondition(!make(.idle).fold && !make(nil, true).fold)
      selection.expanded = true
      precondition(!make().fold)
      selection.choose(group)
      precondition(
        make().rows.count == 3 && make().detail?.id == rows[0].id && make(.running).rows.count == 1)
      selection.choose(ProjectRoom.group(all).first { $0.name == "Atlas Mobile" })
      precondition(make().rows.count == 2 && (make().alert?.id == rows[4].id) == asking)
      selection.choose(index == 1 ? group : nil)
      model.studioTab = .overview
      model.sessions = rows
      model.normal = rows
      model.requests = asking ? [index == 4 ? long : req] : []
      model.studioFolders = Set(rows.map(\.cwd))
      model.activity = log
      window.setContentSize(
        index == 3 ? NSSize(width: 910, height: 660) : NSSize(width: 1400, height: 900))
      window.contentView = NSHostingView(
        rootView: StudioWorkspace(m: model, overviewState: selection))
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [self] in
        let v = window.contentView!
        let rect = v.bounds
        let rep = v.bitmapImageRepForCachingDisplay(in: rect)!
        v.cacheDisplay(in: rect, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: smoke!.appendingPathComponent(names[index] + ".png"))
        checkOverview(index + 1)
      }
    }
    func checkStudio() {
      precondition(Bundle.main.bundleIdentifier == "local.relay.studiocheck")
      let expected: [LoftLight] =
        Array(repeating: .night, count: 6) + Array(repeating: .morning, count: 6)
        + Array(repeating: .afternoon, count: 5) + Array(repeating: .sunset, count: 3)
        + Array(repeating: .night, count: 4)
      for hour in 0..<24 {
        precondition(LoftLight.auto.at(hour) == expected[hour])
        for fixed in LoftLight.allCases where fixed != .auto {
          precondition(fixed.at(hour) == fixed)
        }
      }
      precondition(LoftArt.pictures.count == 6)
      let now = Date().timeIntervalSince1970
      let projects = ["Storefront", "Atlas Mobile", "Core API", "Finance"]
      let tasks = [
        "Fix checkout", "Redesign cart", "Build storefront", "Product search",
        "Onboarding flow", "Sign-in tests", "Push alerts", "App icons",
        "Retry policy", "API tests", "Session cache", "Local server",
        "Balance charts", "Import statements", "Rebuild reports", "PDF export",
      ]
      let providers = [
        "Claude Code", "Codex", "Terminal", "Codex", "Codex", "Terminal", "Claude Code",
        "Antigravity",
      ]
      let phases: [Phase] = [
        .waiting, .running, .running, .idle, .running, .failed, .running, .done, .waiting, .running,
        .running, .idle, .running, .running, .idle, .done,
      ]
      let ages = [3, 8, 5, 12, 19, 2, 6, 9, 8, 7, 10, 20, 4, 6, 9, 4]
      var log = ActivityLog()
      var examples = [Session]()
      for tick in stride(from: 1800, through: 0, by: -6) {
        examples = []
        for i in tasks.indices where tick <= 1800 - (i * 174) % 510 {
          let age = ages[i] * 60
          let earlier: Phase = (tick + 47 * i) % 712 < 165 ? .idle : .running
          let phase: Phase =
            tick <= age
            ? phases[i] : tick <= age + 90 ? (phases[i] == .running ? .idle : .running) : earlier
          examples.append(
            Session(
              provider: providers[i % 8], key: "example-\(i)", title: tasks[i],
              cwd: "/Projects/" + projects[i / 4], source: "Example", phase: phase,
              time: now - Double(age)))
        }
        log.sample(examples, at: now - Double(tick))
      }
      let loft = LoftGroup(examples)
      precondition(loft.pages == 2 && loft.idle.count == 3 && loft.visible(0).count == 8)
      precondition(loft.visible(8).count == 5 && loft.visible(0).allSatisfy { $0.phase != .idle })
      precondition(LoftGroup(loft.idle).visible(0) == loft.idle)
      precondition(LoftGroup([]).visible(0).isEmpty)
      model.studioFolders = Set(examples.map(\.cwd))
      model.normal = examples
      model.sessions = examples
      model.activity = log
      precondition(log.tracks.count == 16 && ProjectRoom.group(examples).count == 4)
      precondition(log.tracks.values.allSatisfy { $0.spans.count > 1 })
      model.mode = .studio
      window.setContentSize(NSSize(width: 1400, height: 900))
      window.center()
      if CommandLine.arguments.contains("--overview-check") {
        checkOverview(0)
        return
      }
      renderStudio(0)
    }
    func renderStudio(_ index: Int) {
      let names = [
        "Overview", "Rooms", "Focus", "Timeline", "Laptop", "SmallRooms", "SmallTimeline", "Harbor",
        "City", "Snow", "Classic", "Sleeping",
      ]
      if index >= names.count {
        print("PASS native Studio tabs, sample activity history, room focus and compact layouts")
        checkOverview(0)
        return
      }
      let presets: [Int: (LoftPlace, LoftLight, LoftWeather)] = [
        0: (.pine, .auto, .clear), 5: (.pine, .morning, .clear), 7: (.harbor, .afternoon, .clear),
        8: (.city, .night, .rain), 9: (.harbor, .sunset, .snow), 10: (.classic, .night, .rain),
        11: (.pine, .night, .clear),
      ]
      if let (room, light, weather) = presets[index] {
        let settings = UserDefaults.standard
        settings.set(room.rawValue, forKey: "loft.place")
        settings.set(light.rawValue, forKey: "loft.light")
        settings.set(weather.rawValue, forKey: "loft.weather")
      }
      if index == 7 { window.setContentSize(NSSize(width: 1400, height: 900)) }
      if index == 11 {
        var log = ActivityLog()
        let sleeping = model.normal.map { item in
          var s = item
          s.phase = .idle
          return s
        }
        log.sample(sleeping, at: Date().timeIntervalSince1970)
        model.activity = log
      }
      if index == 4 { window.setContentSize(NSSize(width: 910, height: 660)) }
      if index == 2 {
        model.roomFocus = true
      } else {
        let menu = NSApp.mainMenu!.items.compactMap { $0.submenu }.flatMap { $0.items }
        let tab = StudioTab.allCases[[0, 1, 1, 2, 0, 1, 2, 1, 1, 1, 1, 1][index]]
        let command = menu.first { $0.title == "Studio " + tab.rawValue }!
        precondition(NSApp.sendAction(command.action!, to: command.target, from: command))
        precondition(model.mode == .studio && model.studioTab == tab)
      }
      DispatchQueue.main.asyncAfter(
        deadline: .now() + (index >= 7 || index == 1 || index == 5 ? 1.5 : 0.7)
      ) {
        [self] in
        if index >= 7 { precondition(model.studioTab == .rooms) }
        let view = window.contentView!
        let rect = view.bounds
        let rep = view.bitmapImageRepForCachingDisplay(in: rect)!
        view.cacheDisplay(in: rect, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: smoke!.appendingPathComponent(names[index] + ".png"))
        renderStudio(index + 1)
      }
    }
  }
#endif
