import SwiftUI

enum FirstLaunch {
  static let key = "didFinishSetup"
  static func needed(_ preferences: UserDefaults) -> Bool {
    if preferences.bool(forKey: key) { return false }
    // Existing installations already have a configured workspace.
    return ["mode", "studioTab", DockConfig.key, "extra"].allSatisfy {
      preferences.object(forKey: $0) == nil
    }
  }
  static func finish(_ preferences: UserDefaults) {
    preferences.set(true, forKey: key)
  }
}

struct Welcome: View {
  @ObservedObject var m: Model
  var connectors = [Connector.claude, .codex]
  var executable = Bundle.main.executableURL!.path
  @State private var message = ""
  @State private var failed = false
  @State private var revision = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Mark()
        Text("Relay").font(.system(size: 18, weight: .bold))
        Spacer()
        Button { m.refresh(force: true); revision += 1 } label: {
          Label("Scan again", systemImage: "arrow.clockwise")
        }.buttonStyle(.plain).foregroundStyle(mint).disabled(m.loading)
      }
      Text("Welcome to Relay").font(.system(size: 29, weight: .bold))
      Text("Relay finds sessions on this Mac. Sign in through each tool as usual. No Relay account is needed.")
        .foregroundStyle(dim).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("On this Mac").font(.headline)
          VStack(spacing: 0) {
            ForEach(connectors, id: \.provider) { c in
              source(c.provider, c)
              Divider()
            }
            source("Terminal", nil)
            ForEach(m.providers.filter { name in
              name != "Terminal" && !connectors.contains { $0.provider == name }
            }, id: \.self) { name in
              Divider()
              source(name, nil)
            }
          }.id(revision).padding(.horizontal, 14)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
          if !message.isEmpty {
            Text(message).foregroundStyle(failed ? amber : mint)
          }
          if !Connector.stable(executable) {
            Text("Drag Relay to Applications and open it there to connect approvals.").foregroundStyle(amber)
          }
          Label("Approvals are optional", systemImage: "hand.raised").font(.headline)
          Text("Connect backs up and updates the tool’s settings to show new permission requests here for up to 90 seconds. You decide each time. Disconnect in Settings → Connections.")
            .foregroundStyle(dim)
          ForEach(m.warnings, id: \.self) { Text($0).foregroundStyle(amber) }
        }.frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      Divider()
      HStack {
        Text(m.hotkeys.switcher.display + "   Open the switcher").foregroundStyle(dim).opacity(m.shortcut ? 1 : 0)
        Spacer()
        Button("Open Overview") {
          m.mode = .studio
          m.studioTab = .overview
          m.roomFocus = false
          m.finishWelcome()
        }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
          .controlSize(.large).keyboardShortcut(.defaultAction)
      }
    }.padding(26).frame(width: 568, height: min(560, (NSScreen.main?.visibleFrame.height ?? 800) - 100))
      .background(bg).foregroundStyle(.white).preferredColorScheme(.dark)
      .onExitCommand { m.finishWelcome() }
  }

  func source(_ name: String, _ c: Connector?) -> some View {
    let sessions = m.sessions.filter { $0.provider == name }
    let live = sessions.filter(\.live).count
    let active = sessions.first ?? Session(provider: name, key: "", title: "", cwd: "",
      source: "", phase: .idle, time: 0)
    return HStack(spacing: 11) {
      Image(systemName: active.glyph).font(.system(size: 17)).foregroundStyle(active.tint)
        .frame(width: 34, height: 34).background(active.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
      VStack(alignment: .leading, spacing: 3) {
        Text(name).fontWeight(.semibold)
        Text(m.loading ? "Scanning…" : sessions.isEmpty ? "No sessions found" :
          "\(live) live   ·   \(sessions.count) indexed")
          .font(.callout).foregroundStyle(dim)
      }
      Spacer()
      if let c {
        if c.connected(to: executable) {
          Label("Hook saved", systemImage: "checkmark.circle.fill").foregroundStyle(mint)
        } else if !c.configured {
          Text("Set up \(name) first").foregroundStyle(dim)
        } else {
          Button(c.enabled ? "Reconnect" : "Connect approvals") {
            do {
              try c.change(enable: true, executable: executable)
              message = "Reload \(name) and review any hook trust prompt."
              failed = false
              revision += 1
            } catch {
              message = "\(name) · \(error.localizedDescription)"
              failed = true
            }
          }.disabled(!Connector.stable(executable))
            .help("Back up and update \(c.file.path)")
        }
      } else {
        Text("Automatic").foregroundStyle(dim)
      }
    }.padding(.vertical, 11)
  }
}
