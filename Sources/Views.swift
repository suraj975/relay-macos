import SwiftUI

struct Mark: View {
  var body: some View {
    HStack(spacing: 3) {
      ForEach([13, 23, 17], id: \.self) { h in
        Capsule().fill(mint).frame(width: 5, height: CGFloat(h))
      }
    }.rotationEffect(.degrees(16))
  }
}
struct StateLabel: View {
  var phase: Phase
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: phase.symbol).font(.system(size: 12, weight: .semibold))
        .accessibilityHidden(true)
      Text(phase.rawValue).font(.system(size: 12, weight: .medium))
    }.foregroundStyle(phase.ink)
  }
}
struct Row: View {
  var s: Session
  var chosen = false
  var unread = false
  @State var hover = false
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: s.glyph).font(.system(size: 18)).foregroundStyle(s.tint).frame(
        width: 34, height: 34
      ).background(s.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 5) {
          if !s.parent.isEmpty {
            Image(systemName: "arrow.turn.down.right").foregroundStyle(dim).help("Codex sub-agent")
          }
          Text(s.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
          if unread {
            Circle().fill(Color(nsColor: unreadBlue)).frame(width: 8, height: 8)
              .accessibilityLabel("Unread result")
          }
        }
        Text(s.provider + "  ·  " + s.project).foregroundStyle(dim).lineLimit(1)
      }
      Spacer(minLength: 6)
      if s.archived {
        Image(systemName: "archivebox").foregroundStyle(dim).help(s.source)
          .accessibilityLabel("Archived")
      }
      StateLabel(phase: s.phase).fixedSize()
    }.padding(.horizontal, 11).frame(height: 62).background(
      chosen ? mint.opacity(0.13) : Color.white.opacity(hover ? 0.07 : 0),
      in: RoundedRectangle(cornerRadius: 12)
    ).overlay(RoundedRectangle(cornerRadius: 12).stroke(chosen ? mint.opacity(0.4) : .clear))
      .contentShape(Rectangle()).onHover { hover = $0 }
  }
}
struct SessionInfo: View {
  @ObservedObject var m: Model
  let s: Session
  func entry(_ name: String, _ value: String) -> some View {
    HStack(alignment: .top) {
      Text(name).foregroundStyle(dim).frame(width: 74, alignment: .leading)
      Text(value).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }.padding(.vertical, 5)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            StateLabel(phase: s.phase)
            Spacer()
            Text(s.provider).foregroundStyle(dim)
          }
          Text(s.title).font(.system(size: 24, weight: .bold)).textSelection(.enabled).fixedSize(
            horizontal: false, vertical: true)
          Divider()
          VStack(alignment: .leading, spacing: 1) {
            entry("Source", s.source)
            if !s.cwd.isEmpty { entry("Folder", s.cwd) }
            if !s.tty.isEmpty {
              entry("Terminal", [s.tty, s.pane].filter { !$0.isEmpty }.joined(separator: "  ·  "))
            }
            if s.pid > 0 { entry("Process", String(s.pid)) }
            if s.time > 0 { entry("Updated", Date(timeIntervalSince1970: s.time).formatted()) }
            entry("Session", s.key)
            if !s.parent.isEmpty {
              HStack(alignment: .top) {
                Text("Started by").foregroundStyle(dim).frame(width: 74, alignment: .leading)
                if let p = m.sessions.first(where: { $0.provider == "Codex" && $0.key == s.parent }) {
                  Button(p.title) {
                    // Clear any search or filter that would hide the parent.
                    if !m.shown.contains(where: { $0.id == p.id }) {
                      m.query = ""
                      m.provider = ""
                      m.scope = .all
                    }
                    m.selection = p.id
                  }.buttonStyle(.link).lineLimit(1)
                } else {
                  Text(s.parent).textSelection(.enabled)
                }
              }.padding(.vertical, 5)
            }
          }
          if let r = m.request(s) {
            Divider()
            Label("Review " + r.tool, systemImage: "hand.raised.fill").foregroundStyle(amber)
            Text(r.folder).textSelection(.enabled)
            Text(r.input).font(.system(.body, design: .monospaced)).textSelection(.enabled).padding(
              14
            ).frame(maxWidth: .infinity, alignment: .leading).background(
              .black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            Text(
              "If unanswered, returns to the original app at "
                + Date(timeIntervalSince1970: r.expires).formatted(date: .omitted, time: .standard)
                + "."
            ).foregroundStyle(dim)
          } else if !s.questions.isEmpty {
            ForEach(s.questions, id: \.call) { q in
              Divider()
              HStack {
                Label("Answer in Codex", systemImage: "questionmark.bubble.fill").foregroundStyle(
                  amber)
                Spacer()
                Button("Hide alert") { m.hideQuestion(q) }
                  .help("Dismiss this alert in Relay only. The question stays in Codex.")
              }
              ForEach(q.fields.indices, id: \.self) { i in
                let field = q.fields[i]
                Text(verbatim: field.title).font(.headline).textSelection(.enabled)
                  .fixedSize(horizontal: false, vertical: true)
                ForEach(field.options.indices, id: \.self) { j in
                  HStack(alignment: .top, spacing: 9) {
                    Text("\(j + 1)").monospacedDigit().foregroundStyle(amber)
                    Text(verbatim: field.options[j]).textSelection(.enabled)
                      .fixedSize(horizontal: false, vertical: true)
                  }
                }
              }
            }
          } else if s.phase == .waiting {
            Label("Waiting in the original session", systemImage: "hand.raised.fill")
              .foregroundStyle(amber)
            Text("Open this session to see the dialog and respond there.").foregroundStyle(dim)
          } else if !s.detail.isEmpty && s.phase != .saved {
            Text(s.detail).foregroundStyle(dim)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      HStack(spacing: 14) {
        Button {
          m.copy(s.key)
        } label: {
          Image(systemName: "doc.on.doc")
        }.help("Copy session ID")
        if s.cwd.hasPrefix("/") {
          Button {
            if !NSWorkspace.shared.open(URL(fileURLWithPath: s.cwd)) {
              m.notify("Folder unavailable")
            }
          } label: {
            Image(systemName: "folder")
          }.help("Open folder")
        }
        if s.resumeCommand != nil {
          Button {
            m.resumeInTerminal(s)
          } label: {
            Image(systemName: "terminal")
          }.help("Resume in Terminal")
        }
        if s.archived && s.provider == "Codex" {
          Button {
            m.restore(s)
          } label: {
            Image(systemName: "tray.and.arrow.up")
          }.help("Restore from Codex archive")
        }
        Spacer()
        if let r = m.request(s) {
          Button {
            m.openOriginal(s, request: r)
          } label: {
            Image(systemName: "arrow.up.right")
          }.help("Handle in " + s.provider + " without deciding in Relay")
            .accessibilityLabel("Handle in " + s.provider)
          Button("Deny") { m.respond(r, false) }.foregroundStyle(.red).id(r.id + "deny")
          Button("Allow once") { m.respond(r, true) }.buttonStyle(.borderedProminent).tint(mint)
            .foregroundStyle(.black).id(r.id)
        } else {
          Button {
            m.jump(s)
          } label: {
            Label(
              s.action, systemImage: s.action.hasPrefix("Copy") ? "doc.on.doc" : "arrow.up.right")
          }.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
        }
      }.controlSize(.large)
    }.padding(24).background(Color.white.opacity(0.026))
  }
}
extension Model {
  func respond(_ r: Request, _ allow: Bool) {
    let ok = Inbox.decide(r, allow: allow)
    notify(ok ? "Decision sent to " + r.provider : "Request expired or already handled")
    tick()
  }
}
final class Stage: NSView {
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  var actors = [Actor]()
  var t = 0.0
  override func draw(_ dirtyRect: NSRect) {
    guard let g = NSGraphicsContext.current?.cgContext else { return }
    g.saveGState()
    g.scaleBy(x: bounds.width / 1536, y: bounds.height / 1024)
    Paint(g: g).animate(actors, time: t)
    g.restoreGState()
  }
}
struct RobotLayer: NSViewRepresentable {
  var actors: [Actor]
  var t: Double
  func makeNSView(context: Context) -> Stage { Stage() }
  func updateNSView(_ view: Stage, context: Context) {
    view.actors = actors
    view.t = t
    view.needsDisplay = true
  }
}
struct Dashboard: View {
  @ObservedObject var m: Model
  @FocusState var search: Bool
  var body: some View {
    VStack(spacing: 0) {
      if m.mode == .studio {
        StudioWorkspace(m: m)
      } else {
        HStack(spacing: 13) {
          Mark()
          Text("Relay").font(.system(size: 22, weight: .bold))
          Spacer()
          Picker("", selection: $m.mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }.labelsHidden().pickerStyle(.segmented).frame(width: 312)
          Spacer()
          Button {
            m.refreshNow()
          } label: {
            Image(systemName: "arrow.clockwise")
          }.help("Refresh · ⌘R").keyboardShortcut("r")
          Button {
            m.skillsSheet = true
          } label: {
            Label("Skills", systemImage: "sparkles")
          }.help("Claude Code and Codex skills")
          Button {
            m.dockTab = true
            m.settings = true
          } label: {
            Label("Dock", systemImage: "sidebar.right")
          }.help("Floating dock settings").accessibilityLabel("Floating dock settings")
          Button {
            m.dockTab = false
            m.settings = true
          } label: {
            Image(systemName: "slider.horizontal.3")
          }.help("Settings").keyboardShortcut(",")
        }.buttonStyle(.plain).padding(.horizontal, 22).frame(height: 58)
        Divider()
        if m.mode == .minimal {
          Mini(m: m, close: {}, panel: false).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          HStack(spacing: 14) {
            HStack {
              Image(systemName: "magnifyingglass").foregroundStyle(dim)
              TextField("Find any session", text: $m.query).focused($search).textFieldStyle(.plain)
                .onSubmit { if let s = m.selected { m.open(s) } }
              if !m.query.isEmpty {
                Button {
                  m.query = ""
                } label: {
                  Image(systemName: "xmark.circle.fill")
                }.buttonStyle(.plain)
              }
            }.padding(9).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            RefreshButton(m: m)
            Picker("", selection: $m.provider) {
              Text("All providers").tag("")
              ForEach(m.providers, id: \.self) { Text($0).tag($0) }
            }.labelsHidden().frame(width: 143)
            Picker("", selection: $m.scope) {
              ForEach(Scope.allCases, id: \.self) { v in
                Text(v == .inbox ? "Inbox \(m.waiting.count)" : v.rawValue).tag(v)
              }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 380)
          }.padding(.horizontal, 20).frame(height: 56)
          Divider()
          if m.loading {
            ProgressView("Connecting local sessions…").frame(
              maxWidth: .infinity, maxHeight: .infinity)

          } else {
            professional
          }
        }
        Divider()
        HStack(spacing: 16) {
          if !m.message.isEmpty {
            Text(m.message).foregroundStyle(mint).lineLimit(1)
          } else {
            Text("\(m.waiting.count) waiting").foregroundStyle(amber)
            Text("\(m.live.filter{$0.phase == .running}.count) running").foregroundStyle(mint)
            Text("\(m.live.count) live").foregroundStyle(dim)
            if !m.warnings.isEmpty {
              Button("Check connections") {
                m.dockTab = false
                m.settings = true
              }.foregroundStyle(amber)
            }
          }
          Spacer()
          Text(m.shortcut ? "Switcher  " + m.hotkeys.switcher.display : "Use the menu bar").foregroundStyle(dim)
        }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 20).frame(height: 36)
      }
    }.background(bg).foregroundStyle(.white).preferredColorScheme(.dark).frame(
      minWidth: 870, minHeight: 610
    )
    .sheet(isPresented: $m.welcome, onDismiss: { FirstLaunch.finish(.standard) }) {
      Welcome(m: m)
    }
    .sheet(isPresented: $m.settings) { RelaySettings(m: m) }
    .sheet(isPresented: $m.skillsSheet) { SkillsView(m: m) }
    .onChange(of: m.scope) { _, _ in m.page = 0 }
    .onChange(of: m.query) { _, _ in m.page = 0 }
    .onChange(of: m.provider) { _, _ in m.page = 0 }
    .onChange(of: m.focus) { _, _ in search = true }
  }
  @ViewBuilder var professional: some View {
    let list = m.shown
    if list.isEmpty {
      ContentUnavailableView(
        m.scope == .inbox
          ? "Inbox clear" : (m.scope == .archived ? "No archived sessions" : "No matching sessions"),
        systemImage: m.scope == .inbox
          ? "checkmark.circle" : (m.scope == .archived ? "archivebox" : "magnifyingglass"),
        description: Text("Try another filter or open Connections.")
      ).frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      let current = list.first(where: { $0.id == m.selection }) ?? list[0]
      HStack(spacing: 0) {
        ScrollViewReader { reader in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
              Text("\(list.count) SESSIONS").font(.caption.bold()).foregroundStyle(dim).padding(8)
              ForEach(list) { s in
                Row(s: s, chosen: s.id == current.id).id(s.id).onTapGesture(count: 2) { m.open(s) }
                  .onTapGesture { m.selection = s.id }.help(s.title)
              }
            }.padding(12)
          }.onAppear { reader.scrollTo(current.id) }.onChange(of: m.selection) { _, id in
            reader.scrollTo(id)
          }
        }.frame(minWidth: 388, maxWidth: .infinity)
        Divider()
        SessionInfo(m: m, s: current).id(m.request(current)?.id ?? current.id).frame(
          minWidth: 405, maxWidth: .infinity)
      }
    }
  }
}

/// Re-reads all sessions and history now. Spins until the history pass ends.
struct RefreshButton: View {
  @ObservedObject var m: Model
  var body: some View {
    Button {
      m.refreshNow()
    } label: {
      Image(systemName: "arrow.clockwise").foregroundStyle(dim)
        .rotationEffect(.degrees(m.refreshing ? 360 : 0))
        .animation(
          m.refreshing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
          value: m.refreshing)
    }.buttonStyle(.plain).disabled(m.refreshing).help("Refresh sessions")
      .accessibilityLabel("Refresh sessions")
  }
}
