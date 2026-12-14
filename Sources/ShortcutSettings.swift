import AppKit
import Carbon
import SwiftUI

/// Settings tab that lets people record their own global shortcuts.
struct ShortcutSettings: View {
  @ObservedObject var m: Model
  @State var recording: ShortcutAction?
  @State var monitor: Any?
  @State var error = ""
  func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    recording = nil
  }
  func record(_ action: ShortcutAction) {
    stop()
    error = ""
    recording = action
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
      if e.keyCode == UInt16(kVK_Escape) {
        stop()
        return nil
      }
      var mods: UInt32 = 0
      let f = e.modifierFlags
      if f.contains(.control) { mods |= UInt32(controlKey) }
      if f.contains(.option) { mods |= UInt32(optionKey) }
      if f.contains(.shift) { mods |= UInt32(shiftKey) }
      if f.contains(.command) { mods |= UInt32(cmdKey) }
      let hk = HotKey(
        code: UInt32(e.keyCode), mods: mods,
        key: HotKey.name(code: e.keyCode, characters: e.charactersIgnoringModifiers ?? ""))
      if !hk.valid {
        error = "Use Control, Option or Command with another key."
      } else if let other = m.hotkeys.conflict(hk, except: action) {
        error = hk.display + " is already used to " + other.title.lowercased() + "."
      } else {
        m.hotkeys[action] = hk
        stop()
      }
      return nil
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Keyboard shortcuts").font(.system(size: 22, weight: .bold))
      Text("These work from any app while Relay is running.").foregroundStyle(dim)
        .padding(.bottom, 8)
      ForEach(ShortcutAction.allCases, id: \.self) { a in
        HStack(spacing: 16) {
          Text(a.title).fontWeight(.medium)
          Spacer()
          Button(recording == a ? "Press keys…  (Esc cancels)" : m.hotkeys[a].display) {
            recording == a ? stop() : record(a)
          }.frame(minWidth: 150)
          Button {
            m.hotkeys[a] = a.fallback
          } label: {
            Image(systemName: "arrow.uturn.backward")
          }.buttonStyle(.plain).foregroundStyle(dim).help("Reset to " + a.fallback.display)
            .disabled(m.hotkeys[a] == a.fallback)
        }.padding(.vertical, 9)
        Divider()
      }
      if !error.isEmpty { Text(error).foregroundStyle(amber).padding(.top, 6) }
      if !m.shortcut {
        Text("Another app owns the switcher shortcut. Pick a different one.").foregroundStyle(amber)
          .padding(.top, 6)
      }
    }.padding(23).frame(width: 530).onDisappear { stop() }
  }
}
