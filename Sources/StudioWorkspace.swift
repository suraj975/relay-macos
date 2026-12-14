import SwiftUI

let surface = Color(red: 0.098, green: 0.111, blue: 0.151)
let edgeLine = Color.white.opacity(0.12)
let sky = Color(red: 0.50, green: 0.83, blue: 1)
let lilac = Color(red: 0.72, green: 0.65, blue: 1)
let peach = Color(red: 1, green: 0.67, blue: 0.43)
let pink = Color(red: 1, green: 0.57, blue: 0.69)
extension Phase {
  var ink: Color {
    switch self {
    case .done: return lilac
    case .failed: return Color(red: 1, green: 0.46, blue: 0.5)
    case .idle: return Color(red: 0.69, green: 0.75, blue: 0.88)
    default: return color
    }
  }
}
extension View {
  func studioBox(_ color: Color = surface, radius: CGFloat = 14, border: Color = edgeLine)
    -> some View
  {
    background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(border)
          .allowsHitTesting(false))
  }
}
func elapsed(_ seconds: Double) -> String {
  if seconds < 5 { return "now" }
  if seconds < 60 { return "\(Int(seconds))s" }
  if seconds < 3600 { return "\(Int(seconds/60))m" }
  return "\(Int(seconds/3600))h"
}
struct StudioWorkspace: View {
  @ObservedObject var m: Model
  @State var phase: Phase?
  @State var project = ""
  @State var overviewState = OverviewSelection()
  @AppStorage("overview.collapsed") var overviewCollapsed = false
  @State var page = 0
  var enlarged: Bool {
    get { m.roomFocus }
    nonmutating set { m.roomFocus = newValue }
  }
  @AppStorage("loft.place") var place = LoftPlace.pine
  @AppStorage("loft.light") var lighting = LoftLight.auto
  @AppStorage("loft.weather") var weather = LoftWeather.clear
  @AppStorage("loft.paused") var freeze = false
  @State var loungePage = 0
  @State var localNow = Date()
  @AppStorage("studio.names") var names = true
  @State var search = ""
  @State var source = ""
  @State var inspect = ""
  @State var range = 0
  @FocusState var typing: Bool
  var now: Double { m.activity.lastSample }
  var duration: Double {
    if range > 0 { return Double(range) }
    let age = now - (m.activity.firstSample ?? now)
    return age < 60 ? 60 : age < 300 ? 300 : 1800
  }
  var focused: Bool { m.studioTab == .rooms && enlarged }
  var matches: [Session] {
    m.activity.list(includePast: m.studioTab == .timeline, since: now - duration).filter {
      (source.isEmpty || $0.provider == source)
        && (search.isEmpty || $0.search.localizedCaseInsensitiveContains(search))
    }
  }
  var filtered: [Session] { matches.filter { phase == nil || state($0) == phase } }
  func state(_ s: Session) -> Phase {
    m.activity.tracks[s.id]?.present == true ? s.phase : .offline
  }
  func since(_ s: Session) -> Double { m.activity.tracks[s.id]?.spans.last?.start ?? now }
  func hue(_ s: Session) -> Color {
    let i = s.roomID.utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 }
    return [peach, lilac, sky, pink, mint][i % 5]
  }
  func open(_ s: Session) {
    guard let current = m.sessions.first(where: { $0.id == s.id }),
      state(s) != .offline || current.phase == .waiting
    else {
      inspect = s.id
      return
    }
    if m.request(current) != nil || current.action.hasPrefix("Copy") {
      inspect = current.id
    } else {
      m.jump(current)
    }
  }
  func reset() {
    overviewState = OverviewSelection()
    phase = nil
    project = ""
    source = ""
    search = ""
    page = 0
    loungePage = 0
    enlarged = false
  }
  func visit(_ id: String) {
    project = id
    page = 0
    loungePage = 0
    m.studioTab = .rooms
  }
  func clearPreview() { inspect = "" }
  var body: some View {
    GeometryReader { g in
      let width = g.size.width
      let rows = filtered
      let rooms = ProjectRoom.group(rows)
      ZStack {
        VStack(spacing: 0) {
          if !focused {
            nav(width)
            Divider()
            if m.studioTab != .overview { summary(width, rooms, rows) }
          }
          Group {
            if m.loading {
              ProgressView("Connecting local sessions…").frame(
                maxWidth: .infinity, maxHeight: .infinity)
            } else if m.studioTab == .overview {
              liveOverview(width, g.size.height)
            } else if rows.isEmpty {
              VStack(spacing: 16) {
                Image(systemName: "rectangle.stack").font(.largeTitle).foregroundStyle(dim)
                Text(m.studioFolders.isEmpty ? "No active projects" : "No matching sessions").font(
                  .title2.bold())
                Button("Show all projects") { reset() }.foregroundStyle(mint)
                Button("Open session history") {
                  m.scope = .past
                  m.provider = ""
                  m.query = ""
                  m.mode = .pro
                }.foregroundStyle(dim)
              }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
              switch m.studioTab {
              case .overview: EmptyView()
              case .rooms: roomView(rooms, rows, width, g.size.height)
              case .timeline: timeline(rows, width)
              }
            }
          }.padding(.horizontal, m.studioTab == .overview ? 0 : focused ? 10 : 22).padding(
            .bottom, m.studioTab == .overview ? 0 : focused ? 6 : 14)
          if !focused {
            Divider()
            footer
          }
        }.disabled(!inspect.isEmpty)
        if !inspect.isEmpty {
          Color.black.opacity(0.58).contentShape(Rectangle()).onTapGesture { clearPreview() }
          inspector(width).frame(width: min(560, width - 60), height: min(625, g.size.height - 54))
            .studioBox(bg, radius: 19, border: .white.opacity(0.24)).shadow(
              color: .black.opacity(0.4), radius: 25, y: 10)
        }
      }.frame(width: width, height: g.size.height)
    }.buttonStyle(.plain).background(Color(red: 0.062, green: 0.07, blue: 0.102))
      .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { localNow = $0 }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
      ) { _ in localNow = Date() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in localNow = Date() }
      .onChange(of: place) { _, _ in
        page = 0
        loungePage = 0
      }
      .onChange(of: m.studioTab) { _, tab in
        enlarged = false
        inspect = ""
        typing = false
        if tab != .timeline && phase == .offline { phase = nil }
      }
      .onChange(of: search) { _, _ in
        page = 0
        loungePage = 0
        project = ""
      }
      .onChange(of: source) { _, _ in
        page = 0
        loungePage = 0
        project = ""
      }
      .onChange(of: phase) { _, _ in
        page = 0
        loungePage = 0
        project = ""
      }
      .onExitCommand {
        if !inspect.isEmpty {
          clearPreview()
        } else if m.studioTab == .overview && !overviewState.detail.isEmpty {
          overviewState.detail = ""
        } else if focused {
          enlarged = false
        } else {
          reset()
        }
      }
  }
  func inspector(_ mWidth: CGFloat) -> some View {
    VStack(spacing: 0) {
      HStack {
        Text("Session details").font(.headline)
        Spacer()
        if let s = filtered.first(where: { $0.id == inspect }), state(s) != .offline {
          Button {
            let room = filtered.filter { $0.roomID == s.roomID }
            clearPreview()
            visit(s.roomID)
            if place == .classic {
              page = (room.firstIndex(where: { $0.id == s.id }) ?? 0) / 4
            } else {
              let group = LoftGroup(room)
              page = (group.floor.firstIndex(where: { $0.id == s.id }) ?? 0) / LoftGroup.capacity
              loungePage =
                (group.idle.firstIndex(where: { $0.id == s.id }) ?? 0) / (mWidth < 1080 ? 3 : 4)
            }
          } label: {
            Label("Show in room", systemImage: "cube").foregroundStyle(mint)
          }
        }
        Button {
          clearPreview()
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(dim)
        }.help("Close preview")
      }.padding(18)
      Divider()
      if let s = m.sessions.first(where: { $0.id == inspect }),
        state(s) != .offline || s.phase == .waiting
      {
        SessionInfo(m: m, s: s).buttonStyle(.automatic).id(m.request(s)?.id ?? s.id)
      } else if let t = m.activity.tracks[inspect] {
        VStack(spacing: 14) {
          Text(t.session.station).font(.title2.bold())
          Text(t.session.project + " · " + t.session.provider).foregroundStyle(dim)
          if let last = t.spans.last {
            Text("Last observed · " + last.phase.rawValue + " · " + elapsed(now - last.end))
          }
          if m.sessions.contains(where: { $0.id == inspect }) {
            Button("Find in history") {
              if let s = m.sessions.first(where: { $0.id == inspect }) { m.review(s) }
            }.foregroundStyle(mint)
          }
        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Text("Session no longer available").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }
  func nav(_ width: CGFloat) -> some View {
    HStack(spacing: 13) {
      Mark()
      Text("Relay").font(.system(size: 20, weight: .bold))
      Menu {
        ForEach(Mode.allCases, id: \.self) { mode in Button(mode.rawValue) { m.mode = mode } }
      } label: {
        Text("Studio").font(.system(size: 17, weight: .medium))
      }
      .menuStyle(.borderlessButton).fixedSize().foregroundStyle(dim).help("Switch Relay mode")
      Spacer(minLength: 0)
      HStack(spacing: 3) {
        ForEach(StudioTab.allCases, id: \.self) { tab in
          Button {
            m.studioTab = tab
          } label: {
            HStack(spacing: 7) {
              Image(systemName: tab.icon)
              Text(tab.rawValue)
            }
            .font(.system(size: 13, weight: .semibold)).foregroundStyle(
              tab == m.studioTab ? .white : dim
            )
            .padding(.horizontal, width > 1060 ? 18 : 10).frame(height: 35)
            .studioBox(
              tab == m.studioTab ? .white.opacity(0.135) : .clear, radius: 8, border: .clear
            ).contentShape(Rectangle())
          }.accessibilityLabel(tab.rawValue)
        }
      }.padding(4).studioBox(.black.opacity(0.33), radius: 12)
      Spacer(minLength: 0)
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass").foregroundStyle(dim)
        TextField("Find a session", text: $search).textFieldStyle(.plain).focused($typing)
          .onSubmit {
            let first = filtered.first {
              m.studioTab != .overview || overviewState.room.isEmpty
                || $0.roomID == overviewState.room
            }
            if let s = first { inspect = s.id }
          }
        if !search.isEmpty {
          Button {
            search = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }
        }
      }.padding(.horizontal, 11).frame(width: width > 1100 ? 213 : 143, height: 35).studioBox(
        .black.opacity(0.22), radius: 10)
      RefreshButton(m: m)
      Menu {
        Button("All providers") { source = "" }
        ForEach(
          Array(Set(m.activity.tracks.values.map { $0.session.provider })).sorted(), id: \.self
        ) { p in Button(p) { source = p } }
        Divider()
        Button("Refresh") { m.refreshNow() }.keyboardShortcut("r")
      } label: {
        Image(
          systemName: source.isEmpty
            ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
        ).foregroundStyle(source.isEmpty ? dim : mint)
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Filter by provider")
      Button {
        App.shared.dockSettings()
      } label: {
        Image(systemName: "sidebar.right")
      }.help("Floating dock settings")
      Button {
        App.shared.connections()
      } label: {
        Image(systemName: "gearshape")
      }.help("Settings")
    }.padding(.horizontal, 22).frame(height: 66).background(surface.opacity(0.65))
  }
  func summary(_ width: CGFloat, _ rooms: [ProjectRoom], _ rows: [Session]) -> some View {
    let timeline = m.studioTab == .timeline
    let items = matches
    let counts = Dictionary(grouping: items, by: state)
    let title =
      timeline
      ? "Activity timeline"
      : m.studioTab == .rooms
        ? (place == .classic ? "Project rooms" : "Shared Loft") : "All projects"
    let sub = "\(rows.count) sessions  ·  \(rooms.count) projects"
    return HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.system(size: 23, weight: .semibold))
        Text(source.isEmpty ? sub : source + "  ·  " + sub).foregroundStyle(dim).lineLimit(1)
      }
      Spacer(minLength: 0)
      HStack(spacing: 1) {
        filterButton(nil, items.count, width)
        ForEach(
          [Phase.waiting, .running, .failed, .idle, .done]
            + (timeline && counts[.offline] != nil ? [.offline] : []), id: \.self
        ) { p in
          filterButton(p, counts[p]?.count ?? 0, width)
        }
      }.padding(4).studioBox(.black.opacity(0.2), radius: 12)
    }.padding(.horizontal, 22).frame(height: 78)
  }
  func filterButton(_ p: Phase?, _ n: Int, _ width: CGFloat) -> some View {
    Button {
      phase = phase == p ? nil : p
    } label: {
      HStack(spacing: 5) {
        if let p { Circle().fill(p.ink).frame(width: 7, height: 7) }
        Text(p?.rawValue ?? "All").fontWeight(.medium)
        Text("\(n)").monospacedDigit().foregroundStyle(dim)
      }.font(.system(size: width > 1050 ? 13 : 11)).lineLimit(1).fixedSize()
        .padding(.horizontal, width > 1050 ? 11 : 6).frame(height: 29)
        .studioBox(phase == p ? .white.opacity(0.13) : .clear, radius: 8, border: .clear)
        .contentShape(Rectangle())
    }
  }
  var footer: some View {
    HStack(spacing: 13) {
      if !m.message.isEmpty {
        Text(m.message).foregroundStyle(mint).lineLimit(1)
      } else if !m.warnings.isEmpty {
        Button("Check connections") { App.shared.connections() }.foregroundStyle(amber)
      } else {
        Circle().fill(mint).frame(width: 7, height: 7)
        Text(
          m.studioTab == .rooms
            ? "Click a robot to open  ·  Click its label for details"
            : m.studioTab == .overview
              ? "Select for details  ·  ↗ to open" : "Click to preview  ·  ↗ to open")
        let pending = m.waiting.filter { m.studioFolders.contains($0.cwd) }
        if let waiting = pending.first {
          Button("Review next  ·  \(pending.count) waiting") { inspect = waiting.id }
            .foregroundStyle(amber)
        }
      }
      Spacer()
      Text("⌥⌘1–3   Studio views").fixedSize()
      Text("⌃⌥Space   Switcher").fixedSize()
    }.font(.system(size: 12, weight: .medium)).foregroundStyle(dim).padding(.horizontal, 22).frame(
      height: 37)
  }
}
