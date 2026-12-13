import SwiftUI

extension App {
  func checkWelcome() {
    let suite = "local.relay.welcomecheck." + UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    precondition(FirstLaunch.needed(prefs))
    prefs.set("Studio", forKey: "mode")
    precondition(!FirstLaunch.needed(prefs))
    prefs.removeObject(forKey: "mode")
    FirstLaunch.finish(prefs)
    precondition(!FirstLaunch.needed(prefs))
    let root = smoke!.appendingPathComponent(UUID().uuidString)
    try! fm.createDirectory(at: root, withIntermediateDirectories: true)
    let tools = ["Claude Code", "Codex"].map {
      Connector(provider: $0, file: root.appendingPathComponent($0).appendingPathComponent("settings.json"))
    }
    let exe = Bundle.main.executableURL!.path
    let old = "/tmp/Old Relay.app/Contents/MacOS/Relay"
    let mounted = "/Volumes/Relay Installer/Relay.app/Contents/MacOS/Relay"
    for c in tools {
      precondition(!c.configured && !c.enabled)
      try! fm.createDirectory(at: c.file.deletingLastPathComponent(), withIntermediateDirectories: true)
      precondition(c.configured)
      precondition((try? c.change(enable: true, executable: mounted)) == nil)
      precondition(!fm.fileExists(atPath: c.file.path))
      try! c.change(enable: true, executable: old)
      precondition(c.enabled && !c.connected(to: exe))
      try! c.change(enable: true, executable: exe)
      precondition(c.connected(to: exe) && c.groups(read(c.file)!).count == 1)
      try! c.change(enable: false, executable: exe)
      precondition(!c.enabled)
    }
    try! tools[0].change(enable: true, executable: exe)
    precondition(!tools[1].enabled)
    let view = NSHostingView(rootView: Welcome(m: model, connectors: tools))
    let sheet = NSWindow(contentViewController: NSHostingController(rootView: EmptyView()))
    sheet.contentView = view
    sheet.setContentSize(view.fittingSize)
    sheet.isReleasedWhenClosed = false
    window.beginSheet(sheet)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
      let rect = view.bounds
      precondition(rect.width == 568 && rect.height >= 360)
      let rep = view.bitmapImageRepForCachingDisplay(in: rect)!
      view.cacheDisplay(in: rect, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(to: smoke!.appendingPathComponent("Welcome.png"))
      window.endSheet(sheet)
      try! fm.removeItem(at: root)
      print("PASS first launch, upgrade, mounted volume, separate connections, relocation, removal and native setup")
      NSApp.terminate(nil)
    }
  }
}
