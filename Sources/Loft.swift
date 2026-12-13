import SwiftUI

enum LoftLight: String, CaseIterable {
  case auto = "Auto"
  case morning = "Morning"
  case afternoon = "Afternoon"
  case sunset = "Sunset"
  case night = "Night"
  func at(_ hour: Int) -> Self {
    guard self == .auto else { return self }
    switch hour {
    case 6..<12: return .morning
    case 12..<17: return .afternoon
    case 17..<20: return .sunset
    default: return .night
    }
  }
  var icon: String {
    switch self {
    case .auto: return "clock"
    case .morning: return "sunrise"
    case .afternoon: return "sun.max"
    case .sunset: return "sunset"
    case .night: return "moon.stars"
    }
  }
  var schedule: String {
    switch self {
    case .auto: return "Mac clock"
    case .morning: return "06–12"
    case .afternoon: return "12–17"
    case .sunset: return "17–20"
    case .night: return "20–06"
    }
  }
}
enum LoftPlace: String, CaseIterable {
  case pine = "Pine Ridge"
  case harbor = "Harbor"
  case city = "Skyline"
  case classic = "Classic"
  var icon: String {
    switch self {
    case .pine: return "mountain.2"
    case .harbor: return "sailboat"
    case .city: return "building.2"
    case .classic: return "square.grid.2x2"
    }
  }
}
enum LoftWeather: String, CaseIterable {
  case clear = "Clear"
  case rain = "Rain"
  case snow = "Snow"
  var icon: String {
    switch self {
    case .clear: return "sun.max"
    case .rain: return "cloud.rain"
    case .snow: return "snowflake"
    }
  }
}
struct LoftScene: Hashable {
  let place: LoftPlace, light: LoftLight, weather: LoftWeather
}
struct LoftGroup {
  let active: [Session], idle: [Session]
  init(_ rows: [Session]) {
    active = rows.filter { $0.phase != .idle }
    idle = rows.filter { $0.phase == .idle }
  }
  // A quiet workspace still shows sleeping agents on the floor.
  var floor: [Session] { active.isEmpty ? idle : active }
  static let capacity = 8
  var pages: Int { max(1, (floor.count + Self.capacity - 1) / Self.capacity) }
  func index(_ page: Int) -> Int { min(max(0, page), pages - 1) }
  func visible(_ page: Int) -> [Session] {
    Array(floor.dropFirst(index(page) * Self.capacity).prefix(Self.capacity))
  }
}
extension StudioWorkspace {
  var localLight: LoftLight {
    lighting.at(Calendar.autoupdatingCurrent.component(.hour, from: localNow))
  }
  var scenery: LoftScene { LoftScene(place: place, light: localLight, weather: weather) }
  var locationMenu: some View {
    Menu {
      Picker("Room", selection: $place) {
        ForEach(LoftPlace.allCases, id: \.self) { p in Label(p.rawValue, systemImage: p.icon).tag(p)
        }
      }.pickerStyle(.inline)
    } label: {
      Label(place.rawValue, systemImage: place.icon).foregroundStyle(peach)
    }
    .menuStyle(.borderlessButton).fixedSize().help("Signal House backgrounds or Classic room")
  }
  var environmentMenus: some View {
    HStack(spacing: 15) {
      Menu {
        Picker("Time of day", selection: $lighting) {
          ForEach(LoftLight.allCases, id: \.self) { p in
            Label(p.rawValue + " · " + p.schedule, systemImage: p.icon).tag(p)
          }
        }.pickerStyle(.inline)
      } label: {
        Label(
          (lighting == .auto ? "Auto · " : "") + localLight.rawValue, systemImage: localLight.icon)
      }
      .menuStyle(.borderlessButton).fixedSize().help("Lighting follows your Mac’s clock in Auto")
      Menu {
        Picker("Weather", selection: $weather) {
          ForEach(LoftWeather.allCases, id: \.self) { p in
            Label(p.rawValue, systemImage: p.icon).tag(p)
          }
        }.pickerStyle(.inline)
      } label: {
        Label(weather.rawValue, systemImage: weather.icon)
      }
      .menuStyle(.borderlessButton).fixedSize().help("Choose weather")
      Button {
        freeze.toggle()
      } label: {
        Image(systemName: freeze ? "play.fill" : "pause.fill").frame(width: 20, height: 28)
      }
      .help(freeze ? "Resume animations" : "Pause animations")
    }
  }
  func sharedLoft(_ members: [Session], _ width: CGFloat) -> some View {
    let group = LoftGroup(members)
    let agents = group.visible(page)
    let sleep = group.idle
    return VStack(spacing: 10) {
      LoftStage(
        scene: scenery, desks: agents, names: names, paused: freeze || !inspect.isEmpty,
        arrived: m.arrived, open: open, preview: { inspect = $0.id }
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      if !sleep.isEmpty && !group.active.isEmpty {
        idleLounge(sleep, width)
      }
    }.onChange(of: group.pages) { _, _ in page = group.index(page) }
  }
  func idleLounge(_ idle: [Session], _ width: CGFloat) -> some View {
    let count = width < 1080 ? 3 : 4
    let last = (idle.count - 1) / count
    let ix = min(last, max(0, loungePage))
    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 5) {
        Label("Idle lounge  \(idle.count)", systemImage: "moon.fill").font(
          .system(size: 13, weight: .semibold)
        ).foregroundStyle(sky)
        if last > 0 {
          HStack {
            Button {
              loungePage = ix - 1
            } label: {
              Image(systemName: "chevron.left").frame(width: 22, height: 18)
            }.disabled(ix == 0).help("Previous idle sessions")
            Text("\(ix+1) / \(last+1)").monospacedDigit().foregroundStyle(dim)
            Button {
              loungePage = ix + 1
            } label: {
              Image(systemName: "chevron.right").frame(width: 22, height: 18)
            }.disabled(ix == last).help("Next idle sessions")
          }
        } else {
          Text("Ready to resume").font(.caption).foregroundStyle(dim)
        }
      }.frame(width: 133, alignment: .leading)
      ForEach(Array(idle.dropFirst(ix * count).prefix(count))) { s in
        HStack(spacing: 4) {
          Button {
            inspect = s.id
          } label: {
            HStack(spacing: 6) {
              BadgeBot(s: s, size: 36)
              VStack(alignment: .leading, spacing: 3) {
                Text(s.station).font(.system(size: 12, weight: .semibold))
                Text(s.project + " · " + elapsed(now - since(s))).font(.system(size: 11))
                  .foregroundStyle(dim)
              }.lineLimit(1)
              Spacer(minLength: 0)
            }.contentShape(Rectangle())
          }.help(s.station + " · " + s.provider)
          Button {
            open(s)
          } label: {
            Image(systemName: "arrow.up.right").foregroundStyle(dim).frame(width: 22, height: 30)
          }.help(s.action)
        }.padding(7).frame(maxWidth: .infinity).studioBox(.white.opacity(0.035), radius: 9)
      }
    }.padding(9).frame(maxWidth: .infinity, alignment: .leading).studioBox()
  }
}

struct LoftStage: View {
  let scene: LoftScene, desks: [Session], names: Bool, paused: Bool, arrived: [String: Double]
  let open: (Session) -> Void, preview: (Session) -> Void
  @Environment(\.accessibilityReduceMotion) var reduce
  @State private var hover = ""
  @State private var start = Date.timeIntervalSinceReferenceDate
  var body: some View {
    GeometryReader { geo in
      let k = min(geo.size.width / 1962, geo.size.height / 802)
      let w = 1962 * k
      let h = 802 * k
      ZStack(alignment: .topLeading) {
        LoftBackground(scene: scene).id(scene).transition(.opacity)
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduce || paused)) { clock in
          let now = clock.date.timeIntervalSinceReferenceDate
          let t = reduce || paused ? 0.75 : now - start
          LoftLayer(
            scene: scene, agents: desks, time: t, arrivals: reduce || paused ? [:] : arrived,
            now: now)
        }.allowsHitTesting(false)
        ForEach(Array(desks.enumerated()), id: \.element.id) { i, s in
          desk(s, i, k)
        }
      }.frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: 13))
        .animation(reduce || paused ? nil : .easeInOut(duration: 0.65), value: scene)
        .frame(width: geo.size.width, height: geo.size.height)
    }
  }
  @ViewBuilder func desk(_ s: Session, _ i: Int, _ k: CGFloat) -> some View {
    let pt = LoftArt.seat(i)
    let details = [s.station, s.provider, s.phase.rawValue, s.action].joined(separator: " · ")
    Button {
      open(s)
    } label: {
      Color.clear.frame(width: 160 * k, height: 151 * k).contentShape(Rectangle())
    }.position(x: pt.x * k, y: (pt.y - 67) * k).onHover { hover = $0 ? s.id : "" }
      .accessibilityLabel(Text(details)).help(details)
    if names || hover == s.id {
      nameTag(s, k).position(x: pt.x * k, y: (pt.y + 34) * k)
    }
  }
  func nameTag(_ s: Session, _ scale: CGFloat) -> some View {
    let wait = s.phase == .waiting
    return Button {
      preview(s)
    } label: {
      HStack(spacing: 4) {
        Image(systemName: s.phase.symbol).foregroundStyle(wait ? Color.black : s.phase.ink)
        Text(s.station).lineLimit(1).truncationMode(.tail).foregroundStyle(
          wait ? Color.black : .white)
      }.font(.system(size: min(14, max(10, scale * 19)), weight: .semibold)).padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: min(196, 241 * scale))
        .background(
          wait ? Color(red: 1, green: 0.76, blue: 0.43) : Color.black.opacity(0.81),
          in: RoundedRectangle(cornerRadius: 6))
    }.help("Inspect " + s.station + " · " + s.project + " · " + s.phase.rawValue)
  }
}
