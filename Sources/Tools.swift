import SwiftUI
import ApplicationServices

struct Mini: View {
  @ObservedObject var m: Model
  var close: () -> Void
  var panel: Bool
  @State var query = ""
  @State var cursor = 0
  @FocusState var focused: Bool
  var matches: [Session] {
    query.isEmpty ? m.live : m.sessions.filter { $0.search.localizedCaseInsensitiveContains(query) }
  }
  func pick(_ s: Session) {
    close()
    if m.request(s) != nil || s.action.hasPrefix("Copy") {
      m.review(s)
      App.shared.show()
    } else {
      m.jump(s)
    }
  }
  var body: some View {
    let list = matches
    let i = min(cursor, max(0, list.count - 1))
    VStack(spacing: 8) {
      HStack(spacing: 12) {
        Mark()
        TextField("Search sessions and history", text: $query).font(.system(size: 18))
          .textFieldStyle(.plain).focused($focused).onSubmit {
            if list.indices.contains(i) { pick(list[i]) }
          }
          .onKeyPress(.downArrow) {
            cursor = min(i + 1, max(0, list.count - 1))
            return .handled
          }
          .onKeyPress(.upArrow) {
            cursor = max(0, i - 1)
            return .handled
          }
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain)
        }
        Button {
          close()
          m.mode = .pro
          m.scope = .inbox
          m.query = ""
          m.provider = ""
          App.shared.show()
        } label: {
          Label("\(m.waiting.count)", systemImage: "tray.fill").foregroundStyle(amber)
        }.buttonStyle(.plain)
        RefreshButton(m: m)
      }.frame(height: 44).padding(.horizontal, 8)
      Divider()
      if list.isEmpty {
        Text(m.loading ? "Connecting…" : "No matching sessions").foregroundStyle(dim).frame(
          maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 3) {
              ForEach(Array(list.enumerated()), id: \.element.id) { index, s in
                Button {
                  pick(s)
                } label: {
                  Row(s: s, chosen: index == i)
                }.buttonStyle(.plain).id(index)
              }
            }
          }.onChange(of: i) { _, n in proxy.scrollTo(n) }
        }
      }
      Divider()
      HStack {
        Button("All sessions") {
          close()
          m.mode = .pro
          m.query = query
          m.scope = .all
          m.provider = ""
          App.shared.show()
        }
        Spacer()
        Text("↑ ↓  Select      ↵  Open").foregroundStyle(dim)
        if panel { Button("Quit") { NSApp.terminate(nil) } }
      }.padding(6).buttonStyle(.plain)
    }.onChange(of: query) { _, _ in cursor = 0 }.padding(14).frame(
      maxWidth: panel ? 510 : 635, maxHeight: panel ? 542 : 690
    )
    .background(bg, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.white)
    .preferredColorScheme(.dark)
    .onAppear { focused = true }.onExitCommand { close() }
  }
}
struct Connections: View {
  @ObservedObject var m: Model
  @State private var info = ""
  @State private var pending = ""
  @State private var confirm = false
  @State private var enable = false
  @State private var roots = UserDefaults.standard.stringArray(forKey: "extra") ?? []
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("On this Mac").foregroundStyle(mint).font(.headline)
      ForEach(m.providers, id: \.self) { name in
        let s = m.sessions.filter { $0.provider == name }
        HStack {
          Text(name)
          Spacer()
          Text("\(s.filter(\.live).count) live   ·   \(s.count) indexed").foregroundStyle(dim)
        }
      }
      ForEach(m.warnings, id: \.self) { Text($0).foregroundStyle(amber) }
      Toggle(isOn: $m.showSubagents) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Show Codex sub-agents")
          Text("Helper agents a Codex thread starts. Guardian safety checks stay hidden.")
            .font(.callout).foregroundStyle(dim).fixedSize(horizontal: false, vertical: true)
        }
      }.toggleStyle(.switch).tint(mint)
      Divider()
      HStack {
        Text("Restore minimized windows").font(.headline)
        Spacer()
        if AXIsProcessTrusted() {
          Text("Accessibility enabled").foregroundStyle(mint)
        } else {
          Button("Enable Accessibility…") {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
          }.help("Optional. Let Relay raise the selected window on its existing display.")
        }
      }
      Text("Permission requests").font(.headline)
      Text(
        "Relay handles manual approvals for up to 90 seconds. Codex handles “Approve for me” itself. Use ↗ to return a request to the original app."
      ).foregroundStyle(dim).fixedSize(horizontal: false, vertical: true)
      ForEach([Connector.claude, Connector.codex], id: \.provider) { c in
        HStack {
          Text(c.provider)
          Spacer()
          let path = Bundle.main.executableURL!.path
          if c.enabled {
            Button("Remove hook") {
              pending = c.provider
              enable = false
              confirm = true
            }
          }
          if !c.connected(to: path) {
            Button(c.enabled ? "Reconnect" : "Connect approvals") {
              pending = c.provider
              enable = true
              confirm = true
            }.disabled(!c.configured || !Connector.stable(path))
              .help(c.configured ? "Open Relay from Applications to connect" : "Set up the tool first")
          }
        }
      }
      Text(info).foregroundStyle(amber).fixedSize(horizontal: false, vertical: true)
      Divider()
      Text("Additional sources").font(.headline)
      ForEach(roots, id: \.self) { path in
        HStack {
          Text(path).lineLimit(1).truncationMode(.middle)
          Spacer()
          Button("Remove") {
            roots.removeAll { $0 == path }
            save()
          }
        }
      }
      HStack {
        Button("Add Claude config folder…") {
          let p = NSOpenPanel()
          p.canChooseDirectories = true
          p.canChooseFiles = false
          p.allowsMultipleSelection = false
          if p.runModal() == .OK, let u = p.url {
            if !fm.fileExists(atPath: u.appendingPathComponent("sessions").path)
              && !fm.fileExists(atPath: u.appendingPathComponent("projects").path)
            {
              info = "Choose a Claude folder containing sessions or projects."
              return
            }
            if !roots.contains(u.path) {
              roots.append(u.path)
              save()
            }
          }
        }
        Button("Open providers folder") { NSWorkspace.shared.open(agents) }
      }
      Text(
        "Other agents can publish session JSON files in Providers. The included guide has a working example."
      ).font(.callout).foregroundStyle(dim)
    }.padding(26).frame(width: 530).background(bg)
      .alert("Change \(pending) permission routing?", isPresented: $confirm) {
        Button("Cancel", role: .cancel) {}
        Button("Continue") {
          let c = pending == "Codex" ? Connector.codex : Connector.claude
          do {
            try c.change(enable: enable, executable: Bundle.main.executableURL!.path)
            info =
              "Saved. Reload \(pending) and review any hook trust prompt. Keep Relay in its current location."
          } catch { info = error.localizedDescription }
        }
      } message: {
        Text(
          "Relay will update "
            + (pending == "Codex" ? "~/.codex/hooks.json" : "~/.claude/settings.json")
            + " and back up the existing file. While connected, supported commands and file changes are shown locally for your decision."
        )
      }
  }
  func save() {
    UserDefaults.standard.set(roots, forKey: "extra")
    m.refresh(force: true)
  }
}
