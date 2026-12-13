import SwiftUI

// The two panoramic sheets each have four strips in daylight order.
// Clip in stage coordinates so the moving scenery stays behind the glass.
struct LoftArt {
  static let seats: [(Double, Double)] = [
    (307, 492), (1655, 492), (540, 674), (1422, 674), (564, 453), (1398, 453), (166, 715),
    (1796, 715),
  ]
  static func seat(_ i: Int) -> CGPoint {
    let (x, y) = seats[i]
    return CGPoint(x: x, y: y)
  }
  static let panes: CGPath = {
    let p = CGMutablePath()
    let cols: [(Int, Int)] = [
      (248, 355), (362, 480), (497, 612), (619, 731), (747, 855), (863, 980), (998, 1103),
      (1111, 1229), (1246, 1352), (1361, 1478), (1496, 1609), (1619, 1731),
    ]
    for (l, r) in cols {
      for (a, b) in [(7, 39), (47, 149), (156, 237)] {
        p.addRect(CGRect(x: l, y: a, width: r - l, height: b - a))
      }
    }
    return p
  }()
  static let sill: CGPath = {
    let p = CGMutablePath()
    let points: [(Double, Double)] = [
      (243, 3), (1734, 3), (1734, 183), (1716, 178), (1692, 172), (1674, 182), (1657, 198),
      (1630, 218), (1574, 223), (1572, 242), (678, 242), (677, 230), (666, 211), (645, 206),
      (630, 196), (596, 204), (567, 215), (562, 241), (243, 241),
    ]
    p.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    p.closeSubpath()
    return p
  }()
  static func clip(_ g: CGContext) {
    g.addPath(panes)
    g.clip()
    g.addPath(sill)
    g.clip()
  }
  static let pictures: [String: NSImage] = {
    var all = [String: NSImage]()
    for name in ["morning", "afternoon", "sunset", "night", "coast", "city"] {
      if let url = Bundle.main.url(forResource: name, withExtension: "png") {
        all[name] = NSImage(contentsOf: url)
      }
    }
    return all
  }()
}
struct LoftBackground: NSViewRepresentable {
  let scene: LoftScene
  func makeNSView(context: Context) -> BackdropView { BackdropView() }
  func updateNSView(_ v: BackdropView, context: Context) {
    if v.scene != scene {
      v.scene = scene
      v.needsDisplay = true
    }
  }
}
final class BackdropView: NSView {
  var scene: LoftScene?
  override var isFlipped: Bool { true }
  override func hitTest(_ p: NSPoint) -> NSView? { nil }
  override func draw(_ rect: NSRect) {
    guard let scene, let g = NSGraphicsContext.current?.cgContext else { return }
    let paint = Paint(g: g)
    g.saveGState()
    defer { g.restoreGState() }
    g.scaleBy(x: bounds.width / 1962, y: bounds.height / 802)
    let frame = CGRect(x: 0, y: 0, width: 1962, height: 802)
    let n = scene.light == .night
    let base = LoftArt.pictures[scene.light.rawValue.lowercased()]
    base?.draw(
      in: frame, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
    g.saveGState()
    LoftArt.clip(g)
    let coast = scene.place == .harbor
    if scene.place != .pine, let sheet = LoftArt.pictures[coast ? "coast" : "city"] {
      let top: [LoftLight: CGFloat] = [.morning: 2, .afternoon: 224, .sunset: 446, .night: 668]
      let source = CGRect(
        x: 0, y: sheet.size.height - (top[scene.light] ?? 2) - 216, width: sheet.size.width,
        height: 216)
      let dest =
        coast
        ? CGRect(x: 184, y: -10, width: 1610, height: 252)
        : CGRect(x: 246, y: 4, width: 1510, height: 236)
      sheet.draw(
        in: dest, from: source, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
    }
    if scene.weather != .clear {
      g.setFillColor(
        paint.color(n ? 0x0c182d : scene.weather == .rain ? 0x42556d : 0xaabfd7, n ? 0.22 : 0.34))
      g.fill(frame)
    }
    g.restoreGState()
    if scene.weather != .clear {
      g.setFillColor(
        paint.color(
          scene.weather == .rain ? 0x1a2e44 : 0x97a9c4, scene.weather == .rain ? 0.12 : 0.05))
      g.fill(frame)
    }
  }
}

struct LoftLayer: NSViewRepresentable {
  let scene: LoftScene, agents: [Session], time: Double, arrivals: [String: Double], now: Double
  func makeNSView(context: Context) -> LoftMotionView { LoftMotionView() }
  func updateNSView(_ v: LoftMotionView, context: Context) {
    v.frameData = self
    v.needsDisplay = true
  }
}
final class LoftMotionView: NSView {
  var frameData: LoftLayer?
  override var isFlipped: Bool { true }
  override func hitTest(_ p: NSPoint) -> NSView? { nil }
  override func draw(_ rect: NSRect) {
    guard let f = frameData, let g = NSGraphicsContext.current?.cgContext else { return }
    g.saveGState()
    defer { g.restoreGState() }
    g.scaleBy(x: bounds.width / 1962, y: bounds.height / 802)
    let paint = Paint(g: g)
    paint.outside(f.scene, f.time)
    paint.radio(f.time, f.scene.light == .night, f.agents.filter { $0.phase == .running }.count)
    for (i, s) in f.agents.enumerated() {
      let age = f.now - (f.arrivals[s.id] ?? 0)
      let bounce = age >= 0 && age < 0.65 ? sin(age * .pi / 0.65) * 22 : 0
      let p = LoftArt.seat(i)
      g.saveGState()
      g.translateBy(x: p.x - 80, y: p.y - 147 - bounce)
      g.scaleBy(x: 4, y: 4)
      paint.pixelAgent(s, f.time + Double(i) * 1.167, p.x > 980)
      g.restoreGState()
    }
  }
}
extension Paint {
  func pixel(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ rgb: Int, _ alpha: Double = 1) {
    g.setFillColor(color(rgb, alpha))
    g.fill(CGRect(x: x.rounded(), y: y.rounded(), width: w, height: h))
  }
  func outside(_ scene: LoftScene, _ t: Double) {
    g.saveGState()
    defer { g.restoreGState() }
    LoftArt.clip(g)
    let night = scene.light == .night
    switch scene.place {
    case .pine, .classic:
      if t.truncatingRemainder(dividingBy: 2) < 0.6 { pixel(1315, 53, 4, 5, 0xfc6850) }
    case .harbor:
      if t.truncatingRemainder(dividingBy: 3) < 0.78 { pixel(444, 49, 8, 5, 0xfff3b1) }
      for i in 0..<33 where sin(t * 2.5 + Double(i * 8)) > 0.25 {
        let x = Double(590 + (i * 167) % 1015)
        let y = Double(151 + i * 31 % 40)
        pixel(x + 7 * sin(t + Double(i)), y, 5 + 4 * cos(t + Double(i)), 2, 0xfff5d4, 0.53)
      }
    case .city:
      g.saveGState()
      g.clip(to: CGRect(x: 555, y: 168, width: 1053, height: 45))
      let head = 506 + (t * 138 + 255).truncatingRemainder(dividingBy: 1830)
      for j in 0..<5 {
        let x = head - Double(85 * j)
        pixel(x, 188, 82, 16, 0x273443)
        pixel(x + 2, 189, 78, 12, night ? 0x919394 : 0xe4dec7)
        pixel(x + 1, 198, 80, 3, 0xcf603e)
        for k in 0..<7 { pixel(x + Double(6 + k * 10), 191, 7, 5, night ? 0xffda8e : 0x355268) }
        if j == 0 { pixel(x + 80, 196, 3, 3, 0xfffac4) }
      }
      g.restoreGState()
    }
    switch scene.weather {
    case .clear:
      if night {
        for i in 0..<22 where sin(Double(i * 2) + t * 2) > 0.62 {
          pixel(Double(394 + (103 * i) % 1194), Double(12 + (27 * i) % 68), 2, 2, 0xf7d8a6)
        }
      } else {
        for i in 0..<5 {
          let x = 264 + (t * 63 + 45 * Double(i)).truncatingRemainder(dividingBy: 1420)
          let y = 67 + sin(t + Double(i)) * 7 + Double(i * 6)
          for k in -3...3 {
            pixel(
              x + Double(k * 3), y + round(Double(abs(k)) * sin(5 * t + Double(i))) * 2, 3, 3,
              0x343839)
          }
        }
      }
    case .rain:
      for i in 0..<221 {
        let y =
          (t * Double(310 + i % 7 * 43) + Double(i * 113)).truncatingRemainder(dividingBy: 274) - 20
        let x = Double(262 + (i * 227) % 1530) - y * 0.24
        line(x, y, x - 4, y + 16, 0xdaf1ff, 1.6, 0.44)
      }
    case .snow:
      for i in 0..<139 {
        let y =
          (t * Double(23 + i % 6 * 11) + Double(i * 103)).truncatingRemainder(dividingBy: 260) - 10
        let drift = 27 * sin(t + Double(i)) + t * 12
        let x = 245 + (Double(i * 299) + drift).truncatingRemainder(dividingBy: 1510)
        pixel(x, y, Double(2 + i % 4), Double(2 + i % 4), 0xf7fafb, 0.8)
      }
    }
  }
  func radio(_ t: Double, _ night: Bool, _ active: Int) {
    for x in [463.0, 524, 1478, 1538] {
      g.setFillColor(color(night ? 0x996e49 : 0xd6ad80))
      g.fillEllipse(in: CGRect(x: x - 24, y: 264, width: 48, height: 48))
      g.setFillColor(color(night ? 0x111720 : 0x21282c))
      for i in 0..<3 {
        let a = (active > 0 ? t * 1.8 : 0) + Double(i) * 2.094 + x
        let p = CGPoint(x: x, y: 288)
        g.beginPath()
        g.addArc(center: p, radius: 22, startAngle: a, endAngle: a + 0.75, clockwise: false)
        g.addArc(center: p, radius: 11, startAngle: a + 0.75, endAngle: a, clockwise: true)
        g.fillPath()
      }
      g.fillEllipse(in: CGRect(x: x - 8, y: 280, width: 16, height: 16))
    }
    pixel(911, 399, 94, 47, night ? 0x232a22 : 0x343d34)
    var prev = 421.0
    for i in stride(from: 0.0, to: 94, by: 2) {
      let v = t * 5 + i / 6
      let amplitude = 3 * sin(v * 2) + 13 * sin(v * 4) * pow(cos(v * 0.64), 6)
      let y = round(422 + min(1, Double(active) / 3) * amplitude)
      pixel(911 + i, min(y, prev), 2, abs(y - prev) + 2, 0xbed979)
      prev = y
    }
    for x in [770, 870] {
      for i in 0..<5 {
        let n = (i * 5 + x + Int(t * 2)) % 9
        pixel(Double(x), Double(292 + 4 * i), active > 0 ? Double(7 + n * 3) : 3, 2, 0x95b682)
      }
    }
    for i in 0..<6 {
      pixel(
        Double(301 + i % 3 * 14), Double(254 + i / 3 * 26), 5, 3,
        active > 0 && sin(Double(i) + 5 * t) > 0.4 ? 0xffbe61 : 0x483931)
    }
  }
}
