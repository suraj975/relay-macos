import AppKit
import Carbon
import SwiftUI

class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
  static let shared = App()
  let model = Model()
  var window: NSWindow!, panel: NSPanel!, item: NSStatusItem!
  var hot = [ShortcutAction: EventHotKeyRef]()
  var dock: FloatingDock?
  var smoke: URL?
  func applicationDidFinishLaunching(_ notification: Notification) {
    if CommandLine.arguments.contains("--studio") { model.mode = .studio }
    if CommandLine.arguments.contains("--overview") {
      model.mode = .studio
      model.studioTab = .overview
    }
    if CommandLine.arguments.contains("--rooms") {
      model.mode = .studio
      model.studioTab = .rooms
    }
    model.welcome = FirstLaunch.needed(.standard)
      && !CommandLine.arguments.contains("--smoke")
      && !CommandLine.arguments.contains("--counts")
      && !CommandLine.arguments.contains("--dock-only")
    let main = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1050, height: 800),
      styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window = main
    main.isReleasedWhenClosed = false
    main.title = "Relay"
    main.titleVisibility = .hidden
    main.titlebarAppearsTransparent = true
    main.backgroundColor = NSColor(red: 0.065, green: 0.083, blue: 0.117, alpha: 1)
    main.contentView = NSHostingView(rootView: Dashboard(m: model).padding(.top, 4).background(bg))
    let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 850)
    main.setContentSize(
      NSSize(width: min(frame.width - 48, 1400), height: min(frame.height - 42, 900)))
    main.center()
    let popup = QuickPanel(
      contentRect: NSRect(x: 0, y: 0, width: 510, height: 542),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel = popup
    popup.level = .floating
    popup.backgroundColor = .clear
    popup.isOpaque = false
    popup.hasShadow = true
    popup.isReleasedWhenClosed = false
    popup.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    popup.delegate = self
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.target = self
    item.button?.action = #selector(toggle)
    item.button?.image = NSImage(
      systemSymbolName: "waveform", accessibilityDescription: "Relay sessions")
    item.button?.imagePosition = .imageLeading
    model.onStatus = { [weak self] in self?.status() }
    status()
    menus()
    if let ix = CommandLine.arguments.firstIndex(of: "--smoke"),
      CommandLine.arguments.count > ix + 1
    {
      smoke = URL(fileURLWithPath: CommandLine.arguments[ix + 1])
      model.normal = [
        Session(
          provider: "Claude Code", key: "1", title: "Fix checkout", cwd: "/dev/storefront",
          source: "Claude Desktop", phase: .waiting, time: 0, detail: "Dialog open"),
        Session(
          provider: "Codex", key: "2", title: "Build onboarding", cwd: "/dev/atlas",
          source: "Codex thread", phase: .running, time: 0),
        Session(
          provider: "Terminal", key: "3", title: "npm run build", cwd: "/dev/storefront",
          source: "Terminal", phase: .idle, time: 0),
        Session(
          provider: "Claude Code", key: "4", title: "Review API changes", cwd: "/dev/service",
          source: "Claude Desktop", phase: .running, time: 0),
      ]
      model.studioFolders = Set(model.normal.map(\.cwd))
      model.combine()
      model.loading = false
      show()
      #if QUESTION_TEST
        checkQuestions()
      #elseif WELCOME_TEST
        checkWelcome()
      #elseif SIGNAL_TEST
        checkSignals()
      #elseif STUDIO_TEST
        checkStudio()
      #elseif DOCK_TEST
        checkDock()
      #else
        snapshot(0)
      #endif
      return
    }
    installDock()
    register()
    model.start()
    if !CommandLine.arguments.contains("--dock-only") || !model.dockPrefs.config.enabled { show() }
  }
  func snapshot(_ i: Int) {
    let modes: [Mode] = [.pro, .minimal, .studio, .studio]
    if i >= modes.count {
      model.mode = .studio
      NSApp.terminate(nil)
      return
    }
    model.mode = modes[i]
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
      let view = window.contentView!
      let rect = view.bounds
      if let rep = view.bitmapImageRepForCachingDisplay(in: rect) {
        view.cacheDisplay(in: rect, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(
          to: smoke!.appendingPathComponent(modes[i].rawValue + (i == 3 ? "2" : "") + ".png"))
      }
      snapshot(i + 1)
    }
  }
  func installDock() {
    let d = FloatingDock(model, model.dockPrefs)
    dock = d
    d.openSettings = { [weak self] in self?.dockSettings() }
    d.showMore = { [weak self] rect in
      guard let self else { return }
      self.panel.orderOut(nil)
      self.switcher(false, at: rect)
    }
    d.select = { [weak self] s in
      guard let self else { return }
      self.panel.orderOut(nil)
      self.model.settings = false
      if self.model.request(s) != nil || s.action.hasPrefix("Copy") {
        self.model.review(s)
        self.show()
      } else {
        self.model.jump(s)
      }
    }
  }
  @objc func toggleDock() { model.dockPrefs.config.enabled.toggle() }
  @objc func dockSettings() {
    show()
    model.dockTab = true
    model.settings = true
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func status() {
    dock?.refresh()
    let n = model.waiting.count
    item.button?.title = n > 0 ? " \(n) !" : " \(model.live.filter{$0.phase == .running}.count)"
    item.button?.contentTintColor = n > 0 ? .systemOrange : nil
    item.button?.toolTip = "Relay · \(n) waiting · \(model.live.count) live"
  }
  @objc func show() {
    panel.orderOut(nil)
    NSApp.activate(ignoringOtherApps: true)
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return false
  }
  func windowDidResignKey(_ notification: Notification) {
    if (notification.object as? NSWindow) === panel { panel.orderOut(nil) }
  }
  @objc func toggle() { switcher(true) }
  func switcher(_ top: Bool, at rect: CGRect? = nil) {
    if panel.isVisible {
      panel.orderOut(nil)
      return
    }
    panel.contentView = NSHostingView(
      rootView: Mini(m: model, close: { [weak self] in self?.panel.orderOut(nil) }, panel: true)
        .frame(width: 510, height: 542))
    if let rect {
      panel.setFrame(rect, display: true)
    } else if top, let win = item.button?.window, let frame = win.screen?.visibleFrame {
      panel.setFrameTopLeftPoint(
        NSPoint(
          x: min(frame.maxX - 520, max(frame.minX + 10, win.frame.midX - 255)), y: frame.maxY - 6))
    } else {
      panel.center()
    }
    panel.makeKeyAndOrderFront(nil)
  }
  @objc func find() {
    show()
    model.mode = .pro
    model.scope = .all
    model.focus += 1
  }
  @objc func welcome() {
    show()
    guard !model.settings else { return }
    model.welcome = true
  }
  @objc func connections() {
    if model.welcome { model.finishWelcome() }
    show()
    model.dockTab = false
    model.settings = true
  }
  @objc func studioView(_ sender: NSMenuItem) {
    model.mode = .studio
    model.studioTab = StudioTab.allCases[sender.tag]
    show()
  }
  @objc func changeMode(_ sender: NSMenuItem) {
    model.mode = Mode.allCases[sender.tag]
    show()
  }
  func menus() {
    let bar = NSMenu()
    func menu(_ title: String) -> NSMenu {
      let m = NSMenu(title: title)
      let i = NSMenuItem()
      bar.addItem(i)
      i.submenu = m
      return m
    }
    let app = menu("Relay")
    app.addItem(withTitle: "Welcome to Relay…", action: #selector(welcome), keyEquivalent: "").target = self
    app.addItem(withTitle: "Settings…", action: #selector(connections), keyEquivalent: ",")
      .target = self
    app.addItem(
      withTitle: "Hide Relay", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: "Quit Relay", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let edit = menu("Edit")
    for (key, title) in [("x", "Cut"), ("c", "Copy"), ("v", "Paste"), ("a", "Select All")] {
      edit.addItem(
        withTitle: title,
        action: NSSelectorFromString(key == "a" ? "selectAll:" : title.lowercased() + ":"),
        keyEquivalent: key)
    }
    edit.addItem(withTitle: "Find", action: #selector(find), keyEquivalent: "f").target = self
    let view = menu("View")
    for (i, mode) in Mode.allCases.enumerated() {
      let b = view.addItem(
        withTitle: mode.rawValue, action: #selector(changeMode(_:)), keyEquivalent: String(i + 1))
      b.tag = i
      b.target = self
    }
    view.addItem(.separator())
    for (i, tab) in StudioTab.allCases.enumerated() {
      let entry = view.addItem(
        withTitle: "Studio " + tab.rawValue, action: #selector(studioView(_:)),
        keyEquivalent: String(i + 1))
      entry.keyEquivalentModifierMask = [.option, .command]
      entry.target = self
      entry.tag = i
    }
    view.addItem(.separator())
    let toggle = view.addItem(
      withTitle: "Toggle Floating Dock", action: #selector(toggleDock), keyEquivalent: "d")
    toggle.keyEquivalentModifierMask = [.command, .shift]
    toggle.target = self
    view.addItem(
      withTitle: "Floating Dock Settings…", action: #selector(dockSettings), keyEquivalent: ""
    ).target = self
    view.addItem(withTitle: "Show Relay", action: #selector(show), keyEquivalent: "0").target = self
    view.addItem(
      withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.mainMenu = bar
  }
  func register() {
    var spec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        App.shared.hotKey(ShortcutAction(rawValue: id.id) ?? .switcher)
        return noErr
      }, 1, &spec, nil, nil)
    model.onHotKeys = { [weak self] in self?.registerHotKeys() }
    registerHotKeys()
  }
  /// (Re)registers every configured shortcut. A shortcut another app already
  /// owns fails here; the switcher then falls back to the menu bar.
  func registerHotKeys() {
    for ref in hot.values { UnregisterEventHotKey(ref) }
    hot = [:]
    var failed = [String]()
    for action in ShortcutAction.allCases {
      let hk = model.hotkeys[action]
      var ref: EventHotKeyRef?
      let code = RegisterEventHotKey(
        hk.code, hk.mods, EventHotKeyID(signature: 0x5245_4C59, id: action.rawValue),
        GetApplicationEventTarget(), 0, &ref)
      if code == noErr, let ref { hot[action] = ref } else { failed.append(hk.display) }
    }
    model.shortcut = hot[.switcher] != nil
    if !failed.isEmpty {
      model.notify("Shortcut unavailable: " + failed.joined(separator: ", "))
    }
  }
  func hotKey(_ action: ShortcutAction) {
    switch action {
    case .switcher: switcher(false)
    case .dockSearch:
      if let dock, dock.config.enabled { dock.search() } else { switcher(false) }
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    dock?.stop()
    if smoke == nil { try? fm.removeItem(at: Inbox.heartbeat) }
  }
}
final class QuickPanel: NSPanel { override var canBecomeKey: Bool { true } }
@main enum Main {
  static func main() {
    let args = CommandLine.arguments
    if args.count == 3 && args[1] == "--relay-hook" {
      print(
        Inbox.hook(
          args[2] == "claude" ? "Claude Code" : "Codex",
          FileHandle.standardInput.readDataToEndOfFile()))
      return
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.delegate = App.shared
    app.run()
  }
}
