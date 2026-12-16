import SwiftUI

struct RelaySettings: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Mark()
        Spacer()
        Picker(
          "",
          selection: Binding(
            get: { m.shortcutsTab ? 2 : (m.dockTab ? 1 : 0) },
            set: {
              m.shortcutsTab = $0 == 2
              m.dockTab = $0 == 1
            })
        ) {
          Text("Connections").tag(0)
          Text("Floating dock").tag(1)
          Text("Shortcuts").tag(2)
        }.pickerStyle(.segmented).frame(width: 340).labelsHidden()
        Spacer()
        Button("Done") { m.settings = false }.keyboardShortcut(.cancelAction)
      }.padding(20)
      Divider()
      if m.shortcutsTab {
        ShortcutSettings(m: m)
      } else if m.dockTab {
        ScrollView { DockSettings(prefs: m.dockPrefs) }.frame(height: 540)
      } else {
        ScrollView { Connections(m: m) }.frame(height: 540)
      }
    }.onDisappear { m.shortcutsTab = false }.frame(width: 530).background(bg).preferredColorScheme(
      .dark)
  }
}

struct DockSettings: View {
  @ObservedObject var prefs: DockPreferences
  var filterHint: String {
    switch prefs.config.filter {
    case .all: return "Live sessions and jobs finished in the last 30 minutes."
    case .active: return "Running, waiting and failed sessions."
    case .alerts: return "Only sessions waiting for you or reporting a failure."
    }
  }
  @ViewBuilder func row<T: View>(
    _ title: String, _ detail: String = "", @ViewBuilder content: () -> T
  ) -> some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).fontWeight(.medium)
        if !detail.isEmpty {
          Text(detail).font(.callout).foregroundStyle(dim).fixedSize(
            horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 0)
      content()
    }.padding(.vertical, 9)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Floating dock").font(.system(size: 22, weight: .bold))
      row("Show floating dock", "Stay on top while the main window is closed.") {
        Toggle("Show floating dock", isOn: $prefs.config.enabled).labelsHidden()
      }
      Divider()
      Group {
        row("Auto-hide", "Move to the edge handle to reveal your sessions.") {
          Toggle("Auto-hide", isOn: $prefs.config.autoHide).labelsHidden()
        }
        Divider()
        row("Screen edge") {
          Picker("Screen edge", selection: $prefs.config.edge) {
            ForEach(DockEdge.allCases, id: \.self) { e in Text(e.rawValue).tag(e) }
          }.pickerStyle(.segmented).labelsHidden().frame(width: 184)
        }
        if prefs.displays.count > 1 || !prefs.config.display.isEmpty {
          row("Display") {
            Picker("Display", selection: $prefs.config.display) {
              Text("Main display").tag("")
              ForEach(prefs.displays, id: \.relayID) { screen in
                Text(screen.localizedName).tag(screen.relayID)
              }
              if !prefs.config.display.isEmpty
                && !prefs.displays.contains(where: { $0.relayID == prefs.config.display })
              {
                Text("Disconnected · using main").tag(prefs.config.display)
              }
            }.labelsHidden().frame(width: 210)
          }
        }
        row("Expansion") {
          Picker("Expansion", selection: $prefs.config.expansion) {
            ForEach(DockExpansion.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
          }.labelsHidden().frame(width: 195)
        }
        row("Hover delay", "Applies to expansion and previews.") {
          Slider(value: $prefs.config.hoverDelay, in: 0...1.5, step: 0.1).frame(width: 122)
          Text(String(format: "%.1f s", prefs.config.hoverDelay)).monospacedDigit().frame(width: 40)
        }
        row("Freeze order while hovering", "Rows stay put while their status updates.") {
          Toggle("Freeze order while hovering", isOn: $prefs.config.freezeOrder).labelsHidden()
        }
        row("Robot style") {
          Picker("Dock style", selection: $prefs.config.small) {
            Text("Compact").tag(true)
            Text("Labeled").tag(false)
          }.pickerStyle(.segmented).labelsHidden().frame(width: 184)
        }
        row("Sessions", filterHint) {
          Picker("Sessions", selection: $prefs.config.filter) {
            ForEach(DockFilter.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
          }.pickerStyle(.segmented).labelsHidden().frame(width: 212)
        }
        Divider()
        row("Animate robots", "Follows the Mac’s Reduce Motion setting.") {
          Toggle("Animate robots", isOn: $prefs.config.animate).labelsHidden()
        }
      }.disabled(!prefs.config.enabled)
      HStack(spacing: 12) {
        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").foregroundStyle(mint)
        Text(
          "Drag the six dots to move the dock. Cross the screen to switch sides. Double-click the dots to center it."
        ).fixedSize(horizontal: false, vertical: true)
      }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
        mint.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
      HStack {
        Button("Reset to defaults") { prefs.config = DockConfig() }.buttonStyle(.plain)
          .foregroundStyle(dim)
        Spacer()
        Text("Toggle dock  ⇧⌘D").font(.callout).foregroundStyle(dim)
      }.padding(.top, 12)
    }.toggleStyle(.switch).tint(mint).padding(23).frame(width: 530)
  }
}
