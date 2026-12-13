import SwiftUI

struct ActivityStrip: View {
  var spans: [ActivitySpan], now: Double, duration: Double
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      for i in 0...6 {
        let x = CGFloat(i) * w / 6
        ctx.fill(
          Path(CGRect(x: x - 0.5, y: 0, width: 1, height: size.height)),
          with: .color(i == 6 ? mint.opacity(0.7) : edgeLine))
      }
      for span in spans {
        let x = max(0, w * (1 - (now - span.start) / duration))
        let end = min(w, w * (1 - (now - span.end) / duration))
        let length = max(3, end - x - 0.7)
        let rect = CGRect(x: min(x, w - length), y: size.height / 2 - 6, width: length, height: 12)
        let shape = Path(roundedRect: rect, cornerRadius: 3)
        ctx.fill(shape, with: .color(span.phase.ink.opacity(span.phase == .idle ? 0.32 : 0.78)))
        if span.phase == .waiting {
          ctx.drawLayer { layer in
            layer.clip(to: shape)
            for v in stride(from: rect.minX - 4, through: rect.maxX, by: 8) {
              var p = Path()
              p.move(to: CGPoint(x: v, y: rect.maxY))
              p.addLine(to: CGPoint(x: v + 7, y: rect.minY))
              layer.stroke(p, with: .color(.white.opacity(0.48)), lineWidth: 3)
            }
          }
        }
      }
    }.help(
      spans.suffix(10).map {
        let a = Date(timeIntervalSince1970: $0.start).formatted(date: .omitted, time: .standard)
        let b = Date(timeIntervalSince1970: $0.end).formatted(date: .omitted, time: .standard)
        return a + " – " + b + "   " + $0.phase.rawValue
      }.joined(separator: "\n"))
  }
}
extension StudioWorkspace {
  func timeline(_ rows: [Session], _ width: CGFloat) -> some View {
    let left = min(320, width * 0.28)
    let right: CGFloat = 155
    let start = Date(timeIntervalSince1970: m.activity.firstSample ?? now).formatted(
      date: .omitted, time: .shortened)
    return VStack(spacing: 0) {
      HStack {
        Label("Tracking since " + start, systemImage: "clock").foregroundStyle(mint)
        Text("·  Gaps indicate unobserved time").foregroundStyle(dim)
        Spacer()
        Picker("Window", selection: $range) {
          Text("Auto").tag(0)
          Text("1 min").tag(60)
          Text("5 min").tag(300)
          Text("30 min").tag(1800)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 265)
      }.padding(.horizontal, 14).frame(height: 45)
      Divider()
      HStack(spacing: 0) {
        Text("Session  /  Project").frame(width: left, alignment: .leading)
        GeometryReader { g in
          ForEach(0...6, id: \.self) { i in
            let seconds = Int(duration) * ((6 - i)) / 6
            Text(i == 6 ? "Now" : "−" + (duration < 300 ? "\(seconds)s" : "\(seconds/60)m"))
              .fixedSize()
              .position(x: CGFloat(i) * g.size.width / 6, y: 18)
          }
        }
        Text("Current state").padding(.leading, 22).frame(width: right, alignment: .leading)
      }.font(.system(size: 12)).foregroundStyle(dim).frame(height: 36).padding(.horizontal, 14)
      Divider()
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(rows) { s in
            HStack(spacing: 0) {
              Button {
                inspect = s.id
              } label: {
                HStack(spacing: 0) {
                  HStack(spacing: 10) {
                    Circle().fill(hue(s)).frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 3) {
                      Text(s.station).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                      Text(s.project + " · " + s.provider).font(.system(size: 11)).foregroundStyle(
                        dim
                      ).lineLimit(1).truncationMode(.middle)
                    }
                  }.padding(.trailing, 15).frame(width: left, alignment: .leading).help(s.station)
                  ActivityStrip(
                    spans: m.activity.tracks[s.id]?.visible(since: now - duration, now: now) ?? [],
                    now: now, duration: duration)
                  HStack(spacing: 5) {
                    Circle().fill(state(s).ink).frame(width: 7, height: 7)
                    Text(state(s).rawValue).fontWeight(.semibold)
                    if state(s) != .offline { Text("· " + elapsed(now - since(s))) }
                  }.foregroundStyle(state(s).ink).font(.system(size: 11.5)).padding(.leading, 12)
                    .frame(width: right - 24, alignment: .leading)
                }.frame(height: 52).contentShape(Rectangle())
              }
              Button {
                open(s)
              } label: {
                Image(systemName: state(s) == .offline ? "info.circle" : "arrow.up.right")
                  .foregroundStyle(dim).frame(width: 24, height: 37)
              }
            }.padding(.horizontal, 14)
            Divider()
          }
        }
      }
    }.studioBox(surface.opacity(0.52))
  }
}
