import SwiftUI

extension StudioWorkspace {
  func roomView(_ rooms: [ProjectRoom], _ rows: [Session], _ width: CGFloat, _ height: CGFloat)
    -> some View
  {
    let current = rooms.first(where: { $0.id == project })
    let members = current?.members ?? rows
    let pages = place == .classic ? max(1, (members.count + 3) / 4) : LoftGroup(members).pages
    let index = min(max(0, page), pages - 1)
    let desks = Array(members.dropFirst(index * 4).prefix(4))
    let short = height < 735
    let side = width < 1100 ? 239.0 : 285.0
    return VStack(spacing: 10) {
      HStack(spacing: 11) {
        if focused {
          Button {
            enlarged = false
          } label: {
            Label("Exit focus", systemImage: "arrow.down.right.and.arrow.up.left").foregroundStyle(
              mint)
          }
          Divider().frame(height: 20)
        }
        ScrollViewReader { reader in
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
              roomButton("", "All projects", current == nil, mint)
              ForEach(rooms) { r in
                roomButton(r.id, r.name, current?.id == r.id, hue(r.members[0]))
              }
            }
          }.onAppear { reader.scrollTo(project, anchor: .center) }.onChange(of: project) { _, id in
            reader.scrollTo(id, anchor: .center)
          }
        }
        Menu {
          Button("All projects") { visit("") }
          ForEach(rooms) { r in Button(r.name) { visit(r.id) } }
        } label: {
          Image(systemName: "chevron.down.circle")
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Choose a project")
        locationMenu
        if place != .classic { environmentMenus }
        if pages > 1 {
          Button {
            page = index - 1
          } label: {
            Image(systemName: "chevron.left").frame(width: 22, height: 30)
          }.disabled(index == 0).help("Previous desks")
          Text("\(index+1) / \(pages)").foregroundStyle(dim).monospacedDigit().fixedSize()
          Button {
            page = index + 1
          } label: {
            Image(systemName: "chevron.right").frame(width: 22, height: 30)
          }.disabled(index == pages - 1).help("Next desks")
        }
        Button {
          names.toggle()
        } label: {
          Image(systemName: names ? "tag.fill" : "tag").foregroundStyle(names ? mint : dim).frame(
            width: 26, height: 31)
        }.help(names ? "Hide desk labels" : "Show desk labels")
        if !focused {
          Button {
            enlarged = true
          } label: {
            Label("Focus", systemImage: "arrow.up.left.and.arrow.down.right").padding(
              .horizontal, 11
            ).frame(height: 32).studioBox(surface, radius: 9)
          }.fixedSize().help("Expand the room")
        }
      }.font(.system(size: 13, weight: .medium)).frame(height: 36)
      if place != .classic {
        sharedLoft(members, width)
      } else {
        HStack(spacing: 18) {
          RoomScene(m: m, desks: desks, names: names, open: open, preview: { inspect = $0.id })
          if !focused {
            VStack(spacing: 0) {
              HStack {
                Text(current?.name ?? "All projects").lineLimit(1).truncationMode(.middle).font(
                  .system(size: 16, weight: .semibold))
                Spacer()
                Text("\(members.count) total").foregroundStyle(dim).font(.caption)
              }.padding(short ? 9 : 15)
              Divider()
              ForEach(desks) { s in
                HStack(spacing: 5) {
                  Button {
                    inspect = s.id
                  } label: {
                    HStack(spacing: 8) {
                      BadgeBot(s: s, size: 37)
                      VStack(alignment: .leading, spacing: 3) {
                        Text(s.station).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        if !short {
                          Text(s.provider + (current == nil ? " · " + s.project : "")).font(
                            .system(size: 11)
                          ).foregroundStyle(dim).lineLimit(1)
                        }
                        Text(s.phase.rawValue + " · " + elapsed(now - since(s))).font(
                          .system(size: 11, weight: .medium)
                        ).foregroundStyle(s.phase.ink)
                      }
                      Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                  }.help(s.station)
                  Button {
                    open(s)
                  } label: {
                    Image(systemName: "arrow.up.right").foregroundStyle(dim).frame(
                      width: 22, height: 36)
                  }.help(s.action)
                }.padding(.horizontal, 10).frame(height: short ? 48 : 64)
              }
              activityPanel(members)
            }.frame(width: side).studioBox()
          }
        }
      }
    }
  }
  func roomButton(_ id: String, _ title: String, _ selected: Bool, _ color: Color) -> some View {
    Button {
      visit(id)
    } label: {
      HStack(spacing: 7) {
        Image(systemName: id.isEmpty ? "square.grid.2x2" : "folder").foregroundStyle(color)
        Text(title).lineLimit(1).truncationMode(.middle).frame(maxWidth: 196, alignment: .leading)
      }.fixedSize(horizontal: true, vertical: false).padding(.horizontal, 10).frame(height: 33)
        .foregroundStyle(selected ? .white : dim).studioBox(
          selected ? .white.opacity(0.095) : .clear, radius: 9, border: selected ? edgeLine : .clear
        )
    }.id(id).help(title)
  }
}

struct RoomScene: View {
  @ObservedObject var m: Model
  let desks: [Session], names: Bool
  let open: (Session) -> Void, preview: (Session) -> Void
  @Environment(\.accessibilityReduceMotion) var reduce
  @State var start = Date.timeIntervalSinceReferenceDate
  @State var hover = ""
  static let image = NSImage(
    contentsOf: Bundle.main.url(forResource: "Studio", withExtension: "png")!)!
  var body: some View {
    GeometryReader { geo in
      let scale = min(geo.size.width / 1536, geo.size.height / 1024)
      let w = scale * 1536
      let h = scale * 1024
      ZStack(alignment: .topLeading) {
        Image(nsImage: Self.image).resizable().interpolation(.high).frame(width: w, height: h)
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduce)) { clock in
          let now = clock.date.timeIntervalSinceReferenceDate
          let time = reduce ? 0 : now - start
          let actors = desks.enumerated().map { i, s in
            Actor(
              slot: i, phase: s.phase,
              age: reduce ? 8 : max(0, now - (m.arrived[s.id] ?? (start + Double(i) * 0.1))),
              palette: s.robotColor)
          }
          ZStack(alignment: .topLeading) {
            RobotLayer(actors: actors, t: time).frame(width: w, height: h).allowsHitTesting(false)
            ForEach(Array(desks.enumerated()), id: \.element.id) { i, s in
              let p = actors[i].pose(time).0
              Button {
                open(s)
              } label: {
                Color.clear.frame(width: 176 * scale, height: 210 * scale).contentShape(Rectangle())
              }.position(x: p.x * scale, y: (p.y - 94) * scale).help(s.station + " · " + s.action)
                .accessibilityLabel("Open " + s.station).onHover { hover = $0 ? s.id : "" }
            }
          }
        }.frame(width: w, height: h)
        ForEach(Array(desks.enumerated()), id: \.element.id) { i, s in
          if names || hover == s.id {
            Button {
              preview(s)
            } label: {
              VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                  Text(s.station).font(.system(size: scale < 0.43 ? 11 : 14, weight: .semibold))
                    .lineLimit(1)
                  Spacer(minLength: 0)
                  Image(systemName: "info.circle").font(.caption).foregroundStyle(dim)
                }
                HStack(spacing: 5) {
                  Circle().fill(s.phase.ink).frame(width: 6, height: 6)
                  Text(s.phase.rawValue).fontWeight(.semibold).foregroundStyle(s.phase.ink)
                  if scale > 0.38 { Text("· " + s.provider).foregroundStyle(dim).lineLimit(1) }
                }.font(.system(size: scale < 0.43 ? 10 : 12))
              }.padding(.horizontal, 10).padding(.vertical, scale < 0.46 ? 3 : 6)
                .frame(width: min(235, scale * 412)).studioBox(
                  .black.opacity(0.84), radius: 11,
                  border: hover == s.id ? s.phase.ink : Color.white.opacity(0.26))
            }.position(
              x: [356.0, 943, 356, 1152][i] * scale, y: [194.0, 185, 548, 548][i] * scale
            ).help("Inspect " + s.station)
          }
        }
      }.buttonStyle(.plain).frame(width: w, height: h).clipped().studioBox(.clear, radius: 16)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .frame(width: geo.size.width, height: geo.size.height)
    }
  }
}
