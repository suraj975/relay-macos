import AppKit
import ApplicationServices

/// Window selection never depends on the screen containing Relay or the pointer.
struct SessionWindow {
  let title: String
  let main: Bool
  let focused: Bool
  let minimized: Bool

  static func target(_ windows: [Self], title: String) -> Int? {
    func unique(_ matches: (Self) -> Bool) -> Int? {
      let ids = windows.indices.filter { matches(windows[$0]) }
      return ids.count == 1 ? ids.first : nil
    }
    let wanted = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !wanted.isEmpty,
      let match = unique({ $0.title.localizedCaseInsensitiveCompare(wanted) == .orderedSame })
    {
      return match
    }
    if windows.count == 1 { return 0 }
    // Let the app choose its main document after handling the session URL.
    return unique { $0.main } ?? unique { $0.focused }
  }
}

final class WindowFocus {
  private let work = DispatchQueue(label: "relay.window-focus", qos: .userInitiated)
  private(set) var current = 0
  func begin() -> Int {
    current += 1
    return current
  }

  /// Open the URL once. Use the actual handler returned by Launch Services,
  /// which can vary between Codex, ChatGPT and other installations.
  func open(_ url: URL, title: String, token: Int, failed: @escaping () -> Void) {
    let ws = NSWorkspace.shared
    guard let handler = ws.urlForApplication(toOpen: url) else {
      failed()
      return
    }
    let origin = ws.frontmostApplication?.processIdentifier
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    config.createsNewApplicationInstance = false
    ws.open([url], withApplicationAt: handler, configuration: config) { app, _ in
      DispatchQueue.main.async {
        guard token == self.current else { return }
        guard let app else {
          failed()
          return
        }
        self.raise(app, title: title, token: token, origin: origin)
      }
    }
  }

  func raise(_ app: NSRunningApplication, title: String, token: Int, origin: pid_t? = nil) {
    guard token == current, !app.isTerminated else { return }
    let previous = origin ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
    // Reopen before activation when there is no visible window. An application
    // can become frontmost while every window remains minimized.
    if !AXIsProcessTrusted(), app.isFinishedLaunching, !app.isHidden,
      !Self.hasVisibleWindow(app.processIdentifier), let location = app.bundleURL
    {
      Self.reopen(location)
      return
    }
    if app.isHidden { app.unhide() }
    if NSApp.isActive { NSApp.yieldActivation(to: app) }
    app.activate(options: [])
    let pid = app.processIdentifier
    // Give the app time to select its pane. Don't steal focus back if the
    // user has switched to another application in the meantime.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [self] in
      guard token == current, !app.isTerminated else { return }
      let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
      guard front == pid || front == previous else { return }
      work.async {
        let success = AXIsProcessTrusted() && Self.restore(pid: pid, title: title)
        let visible = success || Self.hasVisibleWindow(pid)
        // A minimize animation can finish after activation. Check once when
        // the restored window can become key, and only for the latest jump.
        DispatchQueue.main.asyncAfter(deadline: .now() + (success ? 0.32 : 0)) {
          guard self.current == token, !app.isTerminated, let location = app.bundleURL else {
            return
          }
          let now = NSWorkspace.shared.frontmostApplication?.processIdentifier
          guard now == pid || now == previous else { return }
          if visible {
            if now != pid { app.activate(options: []) }
            return
          }
          // Use a Dock-style reopen when no document is visible.
          // This also works when Relay has no Accessibility access.
          Self.reopen(location)
        }
      }
    }
  }

  private static func reopen(_ location: URL) {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    config.createsNewApplicationInstance = false
    NSWorkspace.shared.openApplication(at: location, configuration: config)
  }

  private static func hasVisibleWindow(_ pid: pid_t) -> Bool {
    guard
      let list = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements],
        kCGNullWindowID) as? [[String: Any]]
    else { return true }
    return list.contains { info in
      guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
        info[kCGWindowLayer as String] as? Int == 0,
        let rect = info[kCGWindowBounds as String] as? [String: Any]
      else { return false }
      return (rect["Width"] as? Double ?? 0) > 160 && (rect["Height"] as? Double ?? 0) > 100
    }
  }

  private static func restore(pid: pid_t, title: String) -> Bool {
    let application = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(application, 0.25)
    func get<T>(_ element: AXUIElement, _ key: String) -> T? {
      var raw: CFTypeRef?
      guard AXUIElementCopyAttributeValue(element, key as CFString, &raw) == .success else {
        return nil
      }
      return raw as? T
    }
    let all: [AXUIElement] = get(application, kAXWindowsAttribute) ?? []
    let windows = all.filter { window in
      let role: String? = get(window, kAXSubroleAttribute)
      // Some apps expose their single minimized document as a dialog.
      let minimized: Bool = get(window, kAXMinimizedAttribute) ?? false
      return role == kAXStandardWindowSubrole
        || (all.count == 1 && role == kAXDialogSubrole && minimized)
    }
    let candidates = windows.map { window in
      SessionWindow(
        title: get(window, kAXTitleAttribute) ?? "",
        main: get(window, kAXMainAttribute) ?? false,
        focused: get(window, kAXFocusedAttribute) ?? false,
        minimized: get(window, kAXMinimizedAttribute) ?? false)
    }
    guard let index = SessionWindow.target(candidates, title: title) else {
      return !windows.isEmpty  // ambiguous documents stay under provider control
    }
    let window = windows[index]
    if candidates[index].minimized {
      guard
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
          == .success
      else { return false }
    }
    AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
    return AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success
  }
}
