import SwiftUI

struct OverviewSelection {
  var room = ""
  var detail = ""
  var expanded = false
  var attention = ""
  mutating func choose(_ project: ProjectRoom?) {
    room = project?.id ?? ""
    detail = project?.members.first(where: { $0.phase != .waiting })?.id ?? ""
    expanded = false
  }
}

// The sidebar and approval queue are global. Only the list and its counts are scoped.
struct OverviewList {
  let rooms: [ProjectRoom], items: [Session], rows: [Session], waiting: [Session]
  let current: ProjectRoom?, detail: Session?, alert: Session?
  let fold: Bool
  init(
    all: [Session], matches: [Session], phase: Phase?, selection: OverviewSelection,
    searching: Bool, routed: Set<String>, external: [Session] = []
  ) {
    let projects = ProjectRoom.group(all)
    rooms = projects
    let room = projects.first { $0.id == selection.room }
    current = room
    let filtered = matches.filter { room == nil || room?.id == $0.roomID }
    items = filtered
    let scoped = filtered.filter { phase == nil || $0.phase == phase }
    rows = scoped
    let pending =
      all.filter { $0.phase == .waiting }
      + external.filter { s in
        s.phase == .waiting && !all.contains(where: { $0.id == s.id })
      }
    let queue =
      pending.filter { routed.contains($0.id) } + pending.filter { !routed.contains($0.id) }
    waiting = queue
    alert = queue.first { $0.id == selection.attention } ?? queue.first
    let shouldFold =
      room == nil && !searching && phase == nil && !selection.expanded
      && scoped.contains { $0.phase != .idle }
    fold = shouldFold
    detail = scoped.first {
      $0.id == selection.detail && $0.phase != .waiting && !(shouldFold && $0.phase == .idle)
    }
  }
}

struct OverviewSizing {
  let width: CGFloat
  var small: Bool { width < 860 }
  var provider: CGFloat { small ? 0 : 115 }
  var history: CGFloat { min(265, max(112, width * 0.21)) }
  var duration: CGFloat { small ? 44 : 58 }
  var status: CGFloat { small ? 88 : 100 }
  var gap: CGFloat { small ? 8 : 13 }
  var margin: CGFloat { small ? 10 : 17 }
}

extension StudioWorkspace {
  func liveOverview(_ width: CGFloat, _ height: CGFloat) -> some View {
    let all = m.activity.list(includePast: false, since: now - 1800)
    let routed = Set(m.waiting.filter { m.request($0) != nil }.map(\.id))
    let list = OverviewList(
      all: all, matches: matches, phase: phase, selection: overviewState,
      searching: !search.isEmpty || !source.isEmpty, routed: routed,
      external: m.waiting.filter { $0.question != nil || m.request($0) != nil })
    let side: CGFloat = overviewCollapsed ? 59 : width < 1100 ? 204 : 258
    let pad: CGFloat = width < 1100 ? 14 : 26
    let size = OverviewSizing(width: width - side - pad * 2 - 1)
    return HStack(spacing: 0) {
      projectRail(list, all.count).frame(width: side)
      Divider()
      VStack(spacing: 0) {
        overviewHeader(list, size)
        if let alert = list.alert {
          attentionCard(alert, list, size).padding(.bottom, 10)
        }
        liveRows(list, size, height)
      }.padding(.horizontal, pad).padding(.bottom, 10)
    }
    .onChange(of: list.current?.id) { _, id in
      if id == nil && !overviewState.room.isEmpty { overviewState.choose(nil) }
    }
  }
  func projectRail(_ list: OverviewList, _ total: Int) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        if !overviewCollapsed {
          Text("WORKSPACE").font(.system(size: 11, weight: .semibold)).tracking(1).foregroundStyle(
            dim)
        }
        Spacer(minLength: 0)
        Button {
          overviewCollapsed.toggle()
        } label: {
          Image(systemName: "sidebar.left").frame(width: 26, height: 26).foregroundStyle(dim)
        }
        .help(overviewCollapsed ? "Expand projects" : "Collapse projects")
      }.padding(.horizontal, overviewCollapsed ? 2 : 9)
      projectLink(nil, total, list.current == nil)
      Divider().padding(.horizontal, 7)
      if !overviewCollapsed {
        HStack {
          Text("PROJECTS").tracking(1)
          Spacer()
          Text("\(list.rooms.count)")
        }.font(.system(size: 11, weight: .semibold)).foregroundStyle(dim).padding(.horizontal, 11)
          .padding(.top, 4)
      }
      ScrollView {
        LazyVStack(spacing: 1) {
          ForEach(list.rooms) { room in
            projectLink(room, room.members.count, room.id == list.current?.id)
          }
        }
      }
    }.padding(.top, 16).padding(.horizontal, overviewCollapsed ? 9 : 11)
      .background(surface.opacity(0.6))
  }
  func projectLink(_ room: ProjectRoom?, _ count: Int, _ active: Bool) -> some View {
    let name = room?.name ?? "All projects"
    let first = room?.members.first
    let tint = first.map(hue) ?? mint
    let waiting = room?.members.contains { $0.phase == .waiting } == true
    let running = room?.members.contains { $0.phase == .running } == true
    return Button {
      overviewState.choose(room)
      phase = nil
      search = ""
      source = ""
    } label: {
      HStack(spacing: overviewCollapsed ? 3 : 8) {
        if overviewCollapsed, let first {
          Text(String(first.project.prefix(2)).uppercased()).font(.system(size: 11, weight: .bold))
            .foregroundStyle(tint)
        } else {
          Image(systemName: room == nil ? "square.grid.2x2" : "folder").foregroundStyle(tint).frame(
            width: 18)
        }
        if !overviewCollapsed {
          Text(name).lineLimit(1).truncationMode(.middle).foregroundStyle(
            active ? mint : .white.opacity(0.90))
          Spacer(minLength: 0)
        }
        if waiting {
          Image(
            systemName: room?.members.contains { $0.question != nil } == true
              ? "questionmark.circle.fill" : "exclamationmark.square.fill"
          ).foregroundStyle(amber).font(.caption)
        } else if running {
          Circle().fill(mint).frame(width: 6, height: 6)
        }
        if !overviewCollapsed {
          Text("\(count)").monospacedDigit().font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? mint : dim).frame(minWidth: 16, alignment: .trailing)
        }
      }.font(.system(size: 13.5, weight: active ? .semibold : .medium)).padding(
        .horizontal, overviewCollapsed ? 0 : 8
      ).frame(maxWidth: .infinity).frame(height: 38)
        .background(active ? mint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }.help(first?.cwd ?? name).accessibilityLabel(name + ", \(count) sessions")
      .contextMenu { Button("Show in Rooms") { visit(room?.id ?? "") } }
  }
  func overviewHeader(_ list: OverviewList, _ size: OverviewSizing) -> some View {
    let counts = Dictionary(grouping: list.items, by: \.phase)
    let n = list.rows.count
    let projects = Set(list.rows.map(\.roomID)).count
    let projectCount =
      list.current != nil ? "" : "  ·  \(projects) project" + (projects == 1 ? "" : "s")
    let title = VStack(alignment: .leading, spacing: 4) {
      Text(list.current?.name ?? "All projects").font(.system(size: 24, weight: .semibold))
        .lineLimit(1).truncationMode(.middle)
      Text(
        (source.isEmpty ? "" : source + "  ·  ") + "\(n) session" + (n == 1 ? "" : "s")
          + projectCount
      ).font(.system(size: 13)).foregroundStyle(dim).lineLimit(1)
    }
    let chips = HStack(spacing: 1) {
      filterButton(nil, list.items.count, size.width)
      ForEach([Phase.waiting, .running, .failed, .idle, .done], id: \.self) { p in
        filterButton(p, counts[p]?.count ?? 0, size.width)
      }
    }.padding(4).studioBox(.black.opacity(0.2), radius: 12)
    return ViewThatFits(in: .horizontal) {
      HStack {
        title.frame(minWidth: 175, alignment: .leading)
        Spacer()
        chips
      }.frame(height: 86)
      VStack(alignment: .leading, spacing: 9) {
        title
        chips
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 11)
    }
  }
  func liveRows(_ list: OverviewList, _ size: OverviewSizing, _ height: CGFloat) -> some View {
    let visible = list.rows.filter { $0.id != list.alert?.id }
    let groups = Dictionary(grouping: visible, by: \.phase)
    let dense = list.detail != nil || height < 760 || list.alert != nil
    return ScrollViewReader { reader in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: dense ? 10 : 16) {
          Color.clear.frame(height: 0).id("overview-top")
          if visible.isEmpty {
            if list.rows.isEmpty { noResults }
          } else {
            columnLabels(size)
            ForEach([Phase.waiting, .failed, .running, .done, .idle], id: \.self) { p in
              if let members = groups[p] {
                if p == .idle && list.fold {
                  idleFold(members, size)
                } else {
                  sessionGroup(p, members, size, dense, list.detail?.id)
                }
              }
            }
            if let s = list.detail { sessionDetail(s, size).id("detail") } else { overviewLegend }
          }
        }.padding(.bottom, 8)
      }
      .onChange(of: overviewState.detail) { _, v in
        if !v.isEmpty && list.detail != nil {
          DispatchQueue.main.async { reader.scrollTo("detail", anchor: .bottom) }
        }
      }
      .onChange(of: overviewState.room) { _, _ in reader.scrollTo("overview-top", anchor: .top) }
      .onChange(of: phase) { _, _ in reader.scrollTo("overview-top", anchor: .top) }
    }
  }
  var noResults: some View {
    VStack(spacing: 12) {
      Image(systemName: "rectangle.stack").font(.title2).foregroundStyle(dim)
      Text(m.studioFolders.isEmpty ? "No active projects" : "No matching sessions").font(.headline)
      Button("Show all projects") { reset() }.foregroundStyle(mint)
      Button("Open session history") {
        m.scope = .past
        m.provider = ""
        m.query = ""
        m.mode = .pro
      }.foregroundStyle(dim)
    }.frame(maxWidth: .infinity).padding(.top, 50)
  }
  func columnLabels(_ size: OverviewSizing) -> some View {
    HStack(spacing: size.gap) {
      Text("Session / Project").frame(maxWidth: .infinity, alignment: .leading)
      if !size.small { Text("Source").frame(width: size.provider, alignment: .leading) }
      Text("Status").frame(width: size.status, alignment: .leading)
      Text("Last 30 minutes").frame(width: size.history, alignment: .leading)
      Text("In state").frame(width: size.duration)
      Color.clear.frame(width: 32, height: 1)
    }.font(.system(size: 12)).foregroundStyle(dim).padding(.horizontal, size.margin).padding(
      .bottom, 10
    )
    .overlay(alignment: .bottom) { Divider() }
  }
  func idleFold(_ rows: [Session], _ size: OverviewSizing) -> some View {
    let n = Set(rows.map(\.roomID)).count
    return Button {
      overviewState.expanded = true
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "chevron.right")
        StateLabel(phase: .idle)
        counter(rows.count)
        if !size.small { Text("Across \(n) project" + (n == 1 ? "" : "s")).foregroundStyle(dim) }
        Spacer()
        HStack(spacing: 0) { ForEach(rows.prefix(4)) { s in BadgeBot(s: s, size: 32) } }
        Text("Show idle sessions").foregroundStyle(dim)
      }.padding(.horizontal, size.margin).frame(height: 62).studioBox().contentShape(Rectangle())
    }
  }
  func counter(_ n: Int) -> some View {
    Text("\(n)").font(.system(size: 12, weight: .semibold)).foregroundStyle(dim).padding(
      .horizontal, 7
    ).frame(height: 21).background(.white.opacity(0.085), in: RoundedRectangle(cornerRadius: 6))
  }
  func sessionGroup(
    _ p: Phase, _ members: [Session], _ size: OverviewSizing, _ dense: Bool, _ selected: String?
  ) -> some View {
    let title = p == .done ? "Recently finished" : p == .running ? "Running now" : p.rawValue
    let live = p == .running
    return VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 9) {
        Image(systemName: p.symbol).foregroundStyle(p.ink)
        Text(title).font(.system(size: dense ? 14 : 16, weight: .semibold))
        counter(members.count)
        Spacer()
        if p == .idle && overviewState.expanded && overviewState.room.isEmpty && phase == nil
          && source.isEmpty && search.isEmpty
        {
          Button("Collapse") {
            overviewState.expanded = false
            overviewState.detail = ""
          }.foregroundStyle(dim)
        }
      }
      LazyVStack(spacing: 0) {
        ForEach(members) { s in
          if s.id != members.first?.id { Divider() }
          overviewRow(s, size, dense, selected == s.id)
        }
      }.studioBox(
        live ? Color(red: 0.085, green: 0.153, blue: 0.145) : surface, radius: 13,
        border: live ? mint.opacity(0.27) : edgeLine)
    }
  }
  func overviewRow(_ s: Session, _ size: OverviewSizing, _ dense: Bool, _ chosen: Bool) -> some View
  {
    let live = s.phase == .running
    let request = m.request(s)
    return HStack(spacing: size.gap) {
      Button {
        if s.phase == .waiting { inspect = s.id } else { overviewState.detail = chosen ? "" : s.id }
      } label: {
        HStack(spacing: size.gap) {
          HStack(spacing: size.small ? 5 : 11) {
            OverviewBot(s: s, size: dense ? 38 : 44, paused: freeze)
            VStack(alignment: .leading, spacing: 4) {
              Text(s.station).lineLimit(1).font(
                .system(size: size.small ? 13 : 14, weight: .semibold))
              Text(size.small ? s.provider + " · " + s.project : s.project).lineLimit(1)
                .truncationMode(.middle).font(.system(size: 12)).foregroundStyle(dim)
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
          if !size.small { providerBadge(s).frame(width: size.provider, alignment: .leading) }
          StateLabel(phase: s.phase).frame(width: size.status, alignment: .leading)
          historyStrip(s).frame(width: size.history, height: 27)
          Text(elapsed(now - since(s))).monospacedDigit().foregroundStyle(dim).frame(
            width: size.duration)
        }.contentShape(Rectangle())
      }.help([s.station, s.provider, s.cwd].joined(separator: " · "))
      originalButton(s, request, color: request != nil ? amber : live ? mint : dim)
    }.padding(.horizontal, size.margin).frame(height: dense ? 62 : live ? 88 : 75)
      .background(chosen ? mint.opacity(0.035) : .clear)
      .overlay(alignment: .leading) {
        if chosen { Capsule().fill(mint).frame(width: 3, height: 35) }
      }
  }
  func providerBadge(_ s: Session) -> some View {
    HStack(spacing: 6) {
      Image(systemName: s.glyph).foregroundStyle(s.tint)
      Text(s.provider).lineLimit(1).foregroundStyle(dim)
    }.font(.system(size: 12.5))
  }
  func historyStrip(_ s: Session) -> some View {
    ActivityStrip(
      spans: m.activity.tracks[s.id]?.visible(since: now - 1800, now: now) ?? [], now: now,
      duration: 1800)
  }
  var overviewLegend: some View {
    HStack(spacing: 15) {
      Label("Activity", systemImage: "chart.bar.xaxis")
      ForEach([Phase.running, .waiting, .idle, .done, .failed], id: \.self) { p in
        HStack(spacing: 6) {
          RoundedRectangle(cornerRadius: 2).fill(p.ink.opacity(p == .idle ? 0.32 : 0.78)).frame(
            width: 15, height: 9)
          Text(p.rawValue)
        }
      }
    }.font(.system(size: 12)).foregroundStyle(dim).padding(.top, 4).help(
      "Blank space means no observation. Stripes mark waiting.")
  }
}
struct OverviewBot: View {
  let s: Session, size: CGFloat, paused: Bool
  @Environment(\.accessibilityReduceMotion) var reduce
  var body: some View {
    if reduce || paused || (s.phase != .running && s.phase != .waiting) {
      BadgeBot(s: s, size: size)
    } else {
      TimelineView(.animation(minimumInterval: 1.0 / 15)) { clock in
        Canvas { ctx, bounds in
          ctx.withCGContext { g in
            let t = clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 140)
            let actor = Actor(slot: s.robotColor, phase: s.phase, age: 6)
            let pose = actor.pose(t)
            g.scaleBy(x: bounds.width / 244, y: bounds.height / 244)
            g.translateBy(x: 120, y: 224)
            g.scaleBy(x: pose.1, y: 1)
            g.translateBy(x: -pose.0.x, y: -pose.0.y)
            Paint(g: g).robot(actor, t, compact: true)
          }
        }
      }.frame(width: size, height: size).allowsHitTesting(false)
    }
  }
}

extension StudioWorkspace {
  func sessionDetail(_ s: Session, _ size: OverviewSizing) -> some View {
    let changes = m.activity.events.lazy.filter { $0.key == s.id }.prefix(3)
    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        BadgeBot(s: s, size: 48)
        VStack(alignment: .leading, spacing: 6) {
          Text(s.station).font(.system(size: 16, weight: .semibold)).lineLimit(1).help(s.station)
          HStack(spacing: 12) {
            providerBadge(s)
            StateLabel(phase: s.phase)
            Text(elapsed(now - since(s))).foregroundStyle(dim)
          }
        }
        Spacer(minLength: 0)
        Button {
          inspect = s.id
        } label: {
          Image(systemName: "info.circle").frame(width: 25, height: 30)
        }.help("Session details and Show in room")
        Button {
          open(s)
        } label: {
          Label(s.action, systemImage: s.action.hasPrefix("Copy") ? "doc.on.doc" : "arrow.up.right")
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
            .padding(.horizontal, 11).frame(height: 32).background(
              mint, in: RoundedRectangle(cornerRadius: 8))
        }.fixedSize()
        Button {
          overviewState.detail = ""
        } label: {
          Image(systemName: "xmark").frame(width: 23, height: 30).foregroundStyle(dim)
        }.help("Close details")
      }
      Divider()
      HStack(alignment: .top, spacing: 20) {
        VStack(alignment: .leading, spacing: 9) {
          Text("ACTIVITY  ·  LAST 30 MINUTES").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(dim)
          historyStrip(s).frame(height: 36)
          HStack {
            Text("−30m")
            Spacer()
            Text("−20m")
            Spacer()
            Text("−10m")
            Spacer()
            Text("Now")
          }.font(.caption).foregroundStyle(dim)
        }.frame(maxWidth: .infinity)
        Divider()
        VStack(alignment: .leading, spacing: 7) {
          Text("RECENT CHANGES").font(.system(size: 11, weight: .semibold)).foregroundStyle(dim)
          ForEach(Array(changes)) { e in
            HStack {
              Circle().fill(e.state.ink).frame(width: 7, height: 7)
              Text(e.label + " · " + e.state.rawValue).lineLimit(1)
              Spacer()
              Text(elapsed(now - e.date)).foregroundStyle(dim)
            }.font(.system(size: 12))
          }
          if changes.isEmpty { Text("Listening for changes").foregroundStyle(dim) }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
    }.padding(16).studioBox()
  }
  func originalButton(_ s: Session, _ request: Request?, color: Color) -> some View {
    let hint = request == nil ? s.action : "Handle in " + s.provider + " without deciding in Relay"
    return Button {
      m.openOriginal(s, request: request)
    } label: {
      Image(
        systemName: request == nil && s.action.hasPrefix("Copy") ? "doc.on.doc" : "arrow.up.right"
      )
      .foregroundStyle(color).frame(width: 32, height: 32)
      .studioBox(color.opacity(0.09), radius: 8, border: color.opacity(0.18))
    }.help(hint).accessibilityLabel(hint + " · " + s.station)
  }
  func attentionCard(_ s: Session, _ list: OverviewList, _ size: OverviewSizing) -> some View {
    let request = m.request(s)
    let n = list.waiting.count
    let i = list.waiting.firstIndex(where: { $0.id == s.id }) ?? 0
    return HStack(spacing: size.small ? 8 : 14) {
      if !size.small {
        OverviewBot(s: s, size: 51, paused: freeze).overlay(alignment: .topTrailing) {
          if s.question != nil {
            Image(systemName: "questionmark.circle.fill").font(.system(size: 17))
              .symbolRenderingMode(.palette).foregroundStyle(.black, amber)
          }
        }
      }
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 7) {
          Label(
            request != nil ? "Approval" : s.question != nil ? "Question" : "Needs you",
            systemImage: s.question != nil ? "questionmark.bubble.fill" : "bell.fill"
          ).fixedSize()
          Text(s.project + " · " + s.provider).lineLimit(1).truncationMode(.middle)
        }.font(.system(size: 12, weight: .semibold)).foregroundStyle(amber)
        Text(verbatim: s.question?.summary ?? s.station).font(.system(size: 14, weight: .semibold))
          .lineLimit(s.question == nil ? 1 : 3).help(s.station)
        if let q = s.question {
          Text(verbatim: q.choices.isEmpty ? "Free-text response in Codex" : q.choices)
            .font(.system(size: 12)).foregroundStyle(dim).lineLimit(2)
        } else if let r = request {
          Text(r.tool + " · " + r.folder).lineLimit(1).truncationMode(.middle).help(r.folder)
            .font(.system(size: 12)).foregroundStyle(dim)
        } else {
          Text("Waiting in the original session").font(.system(size: 12)).foregroundStyle(dim)
            .lineLimit(1)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      if n > 1 {
        Menu {
          ForEach(list.waiting) { item in
            Button(item.project + " · " + item.station) { overviewState.attention = item.id }
          }
        } label: {
          Text("\(i+1) / \(n)").monospacedDigit()
        }.menuStyle(.borderlessButton).fixedSize().help("Other waiting sessions")
      }
      if let r = request {
        requestActions(s, r)
        originalButton(s, r, color: amber)
      } else {
        Button("Details") { inspect = s.id }.foregroundStyle(dim)
        Button {
          open(s)
        } label: {
          Label(s.question == nil ? s.action : "Answer in Codex", systemImage: "arrow.up.right")
            .padding(.horizontal, 12).frame(
              height: 32
            ).background(
              amber, in: RoundedRectangle(cornerRadius: 8)
            ).foregroundStyle(.black)
        }.fixedSize()
      }
    }.padding(.horizontal, 14).padding(.vertical, 12).font(.system(size: 13, weight: .medium))
      .studioBox(
        Color(red: 0.166, green: 0.137, blue: 0.112), radius: 13, border: amber.opacity(0.42)
      )
      .id(request?.id ?? s.id)
  }
  // Keep one-click decisions together with their entire input. Larger inputs
  // use SessionInfo, which provides scrolling and selectable text.
  @ViewBuilder func requestActions(_ s: Session, _ r: Request) -> some View {
    ViewThatFits(in: .horizontal) {
      if let command = r.inlineCommand {
        HStack(spacing: 9) {
          Text(verbatim: command).font(.system(size: 12, design: .monospaced)).fixedSize().padding(
            7
          ).studioBox(.black.opacity(0.35), radius: 6)
          Button("Details") { inspect = s.id }.foregroundStyle(dim)
          Button {
            m.respond(r, false)
          } label: {
            Text("Deny").padding(.horizontal, 12).frame(height: 32).studioBox(
              .white.opacity(0.045), radius: 8)
          }
          Button {
            m.respond(r, true)
          } label: {
            Text("Allow once").fontWeight(.semibold).padding(.horizontal, 12).frame(height: 32)
              .background(amber, in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(.black)
          }
        }.fixedSize()
      }
      Button {
        inspect = s.id
      } label: {
        Label("Review request", systemImage: "chevron.right").padding(.horizontal, 13).frame(
          height: 32
        ).background(amber, in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(.black)
      }.fixedSize()
    }
  }
}
extension Request {
  var inlineCommand: String? {
    guard tool == "Bash", let payload = json(Data(input.utf8)), payload.count == 1,
      let command = payload["command"] as? String,
      !command.isEmpty, command.count <= 42, command.utf8.allSatisfy({ $0 >= 32 && $0 <= 126 })
    else { return nil }
    return command
  }
}
