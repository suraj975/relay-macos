import SwiftUI

struct BadgeBot: View {
  let s: Session
  var size: CGFloat = 45
  static var cache = [String: NSImage]()
  var icon: NSImage {
    let slot = s.robotColor
    let key = String(slot) + s.phase.rawValue
    if let img = Self.cache[key] { return img }
    let a = Actor(slot: slot, phase: s.phase, age: 5)
    let img = NSImage(size: CGSize(width: 244, height: 244), flipped: true) { _ in
      guard let g = NSGraphicsContext.current?.cgContext else { return false }
      let pose = a.pose(0)
      g.saveGState()
      g.translateBy(x: 120, y: 224)
      g.scaleBy(x: pose.1, y: 1)
      g.translateBy(x: -pose.0.x, y: -pose.0.y)
      Paint(g: g).robot(a, 0, compact: true)
      g.restoreGState()
      return true
    }
    Self.cache[key] = img
    return img
  }
  var body: some View { Image(nsImage: icon).resizable().frame(width: size, height: size) }
}
extension StudioWorkspace {
  func activityPanel(_ rows: [Session]) -> some View {
    let ids = Set(rows.map(\.id))
    let changes = m.activity.events.filter { ids.contains($0.key) }
    return VStack(spacing: 0) {
      Divider()
      HStack {
        Text("Recent activity").font(.system(size: 15, weight: .semibold))
        Spacer()
        Button {
          m.studioTab = .timeline
        } label: {
          Image(systemName: "chart.bar.xaxis").foregroundStyle(mint)
        }.help("Activity timeline")
      }.padding(16)
      Divider()
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(changes.prefix(40)) { e in
            if let t = m.activity.tracks[e.key] {
              Button {
                inspect = e.key
              } label: {
                HStack(alignment: .top, spacing: 9) {
                  Circle().fill(e.state.ink).frame(width: 7, height: 7).padding(.top, 5)
                  VStack(alignment: .leading, spacing: 5) {
                    Text(t.session.station).fontWeight(.semibold).lineLimit(1)
                    Text(e.label == "Left Studio" ? e.label : e.label + " · " + e.state.rawValue)
                      .font(.system(size: 12)).foregroundStyle(dim)
                  }
                  Spacer(minLength: 0)
                  Text(elapsed(now - e.date)).font(.caption).foregroundStyle(dim)
                }.padding(.horizontal, 15).padding(.vertical, 11).contentShape(Rectangle())
              }.help(t.session.station)
            }
          }
          if changes.isEmpty { Text("Listening for changes").foregroundStyle(dim).padding() }
        }.padding(.vertical, 5)
      }
    }
  }
}
