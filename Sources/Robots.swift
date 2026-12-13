import AppKit

// Stage coordinates are in the original 1536 x 1024 artwork, positive y down.
struct Actor {
  var slot: Int, phase: Phase, age: Double
  var palette: Int? = nil
  var anchor: CGPoint {
    [
      CGPoint(x: 360, y: 493), CGPoint(x: 916, y: 484), CGPoint(x: 402, y: 792),
      CGPoint(x: 1120, y: 802),
    ][slot]
  }
  static let paints: [Int] = [0xff873a, 0xe6e7f7, 0x808da9, 0x45aaff]
  func pose(_ t: Double) -> (CGPoint, Double, Double) {
    let clock = t + Double(slot) * 3.22
    let u = clock.truncatingRemainder(dividingBy: 14.0)
    let out = min(1, max(0, (u - 1) / 3))
    let back = min(1, max(0, (u - 7) / 3))
    let progress = (1 - cos((out - back) * Double.pi)) / 2
    let resting = [Phase.idle, .done, .saved, .offline].contains(phase)
    let walk = resting && ((u > 1 && u < 4) || (u > 7 && u < 10))
    let side: Double = slot == 3 ? 1 : -1
    let distance = [122.0, 179, 87, 98][slot]
    let offset = resting ? progress : 0
    let sign: Double =
      resting && u > 1 && u < 7
      ? side : (resting && u >= 7 && u < 10 ? -side : (slot == 3 ? -1 : 1))
    let step = walk ? sin(clock * 10) : 0
    let yMove = [36.0, -18, 5, -32][slot] * offset
    let entry = max(0, 1 - age / 0.8)
    let x = anchor.x + side * distance * offset + side * 130 * entry * entry
    let y = anchor.y + yMove - abs(step) * 6 - 55 * entry * entry
    return (CGPoint(x: x, y: y), sign, step)
  }
}
struct Paint {
  let g: CGContext
  let ink = 0x11172c
  func color(_ n: Int, _ a: Double = 1) -> CGColor {
    CGColor(
      red: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
      blue: CGFloat(n & 255) / 255, alpha: a)
  }
  func box(
    _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: Int, _ border: Double = 0,
    _ alpha: Double = 1
  ) {
    g.addPath(
      CGPath(
        roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
        transform: nil))
    g.setFillColor(color(c, alpha))
    g.setStrokeColor(color(ink))
    g.setLineWidth(border)
    g.drawPath(using: border > 0 ? .fillStroke : .fill)
  }
  func line(
    _ x: Double, _ y: Double, _ xx: Double, _ yy: Double, _ c: Int, _ width: Double,
    _ alpha: Double = 1
  ) {
    g.beginPath()
    g.move(to: CGPoint(x: x, y: y))
    g.addLine(to: CGPoint(x: xx, y: yy))
    g.setStrokeColor(color(c, alpha))
    g.setLineWidth(width)
    g.setLineCap(.round)
    g.strokePath()
  }
  func glow(_ x: Double, _ y: Double, _ radius: Double, _ c: Int, _ a: Double) {
    let colors = [color(c, a), color(c, 0)] as CFArray
    if let gradient = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
    {
      let p = CGPoint(x: x, y: y)
      g.drawRadialGradient(
        gradient, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
    }
  }
  func room(_ t: Double) {
    for (x, y) in [(198.0, 379.0), (1233, 362), (846, 296), (1304, 621), (614, 352)] {
      glow(x, y, 100 + sin(t * 2 + x) * 6, 0xffb83a, 0.18 + 0.06 * sin(x + t * 2.4))
    }
    for (x, y) in [(475.0, 446.0), (1113, 423), (759, 505), (542, 710), (968, 713)] {
      for i in 0..<3 {
        let a = (t * 0.42 + Double(i) / 3 + x).truncatingRemainder(dividingBy: 1)
        let px = x + sin(a * 8 + x) * 7
        let py = y - a * 55
        line(px, py, px + sin(a * 9) * 4, py - 10, 0xfff6dc, 4, (1 - a) * 0.6)
      }
    }
    for n in 0..<55 {
      let i = Double(n)
      let x = 135 + Double(n * 281 % 1280) + sin(t * 0.8 + i) * 17
      let y = 720 - ((t * 16 + Double(n * 79)).truncatingRemainder(dividingBy: 475))
      box(x, y, 3, 3, 1, 0xffecad, 0, 0.32 + sin(i + t * 1.7) * 0.3)
    }
  }
  func robot(_ a: Actor, _ time: Double, compact: Bool = false) {
    let (p, dir, gait) = a.pose(time)
    let step = compact ? 0 : gait
    let t = time + Double(a.slot) * 3.22
    let c = Actor.paints[a.palette ?? a.slot]
    let run = a.phase == .running
    let wait = a.phase == .waiting
    let idle = a.phase == .idle
    let failed = a.phase == .failed
    let done = a.phase == .done
    let light = a.phase.signal
    let beat = sin(t * (run ? 7.5 : idle ? 1.75 : 3.5))
    let bounce = beat * (run ? 5 : idle ? 3 : 2)
    let hop = done ? 13 * max(0, sin(t * 4)) : 0
    g.saveGState()
    defer { g.restoreGState() }
    g.translateBy(x: p.x, y: p.y)
    g.scaleBy(x: dir, y: 1)
    box(-64, -17, 135, 29, 16, 0x1e122a, 0, 0.46)
    g.translateBy(x: 0, y: -hop)
    if a.age < 1.8 {
      let k = max(0, a.age / 1.8)
      g.setStrokeColor(color(0x69ffcb, 1 - k))
      g.setLineWidth(6 * (1 - k))
      g.strokeEllipse(in: CGRect(x: -140 * k, y: -40 * k, width: 280 * k, height: 80 * k))
      for i in 0..<18 {
        let theta = Double(i) * Double.pi / 9
        box(
          cos(theta) * k * 144, -90 + sin(theta) * k * 138 + 40 * k * k, 9, 9, 2,
          i % 2 == 0 ? 0xffcf67 : 0x69ffcb, 0, 1 - k)
      }
    }
    for side in [-1.0, 1.0] {
      let u = side * step
      let x = side * 21 + u * 22
      let y = -15 - 14 * max(0, u)
      line(15 * side, -57, x, y, ink, 23)
      line(15 * side, -53, x, y, 0x45516c, 12)
      box(x - 16, y - 5, 38, 20, 9, c, 4)
      box(x - 14, y + 5, 35, 8, 4, ink, 0, 0.4)
    }
    g.translateBy(x: 0, y: bounce)
    box(-38, -97, 78, 65, 20, c, 5)
    box(-36, -63, 73, 29, 14, ink, 0, 0.32)
    box(-11, -81, 42, 30, 9, ink, 2)
    for i in 0..<3 {
      let h = idle || failed ? 5 : 8 + 7 * abs(sin(t * 4 + Double(i)))
      box(-4 + Double(i) * 10, -59 - h, 6, h, 3, light)
    }
    for side in [-1.0, 1.0] {
      let x: Double
      let y: Double
      let elbowX: Double
      let elbowY: Double
      if wait && side < 0 {
        x = -84 + sin(t * 8) * 15
        y = -145 + cos(t * 8) * 10
        elbowX = -70
        elbowY = -89
      } else if run {
        x = 59 + side * 21
        y = -65 + side * sin(t * 12) * 14
        elbowX = 40 + side * 29
        elbowY = -83
      } else if done {
        x = side * (88 + beat * 6)
        y = -126 + beat * 10
        elbowX = side * 70
        elbowY = -91
      } else if idle {
        x = side * 14
        y = -44 + beat * 2
        elbowX = side * 45
        elbowY = -52
      } else if failed {
        x = side * 55
        y = -27 + beat * 2
        elbowX = side * 48
        elbowY = -57
      } else {
        x = side * 50
        y = -44 + beat * 3
        elbowX = side * 49
        elbowY = -56
      }
      line(side * 30, -82, elbowX, elbowY, ink, 23)
      line(side * 30, -82, elbowX, elbowY, c, 14)
      line(elbowX, elbowY, x, y, ink, 21)
      line(elbowX, elbowY, x, y, 0x657295, 12)
      box(x - 13, y - 12, 28, 27, 10, c, 4)
      box(x - 8, y - 8, 16, 5, 2, 0xffffff, 0, 0.45)
    }
    if run {
      box(11, -47, 99, 14, 6, 0x344460, 4)
      for j in 0..<5 { box(18 + Double(j) * 18, -46, 11, 5, 2, light) }
    }
    let tilt: Double
    if failed {
      tilt = -0.16 + 0.04 * beat
    } else if idle {
      tilt = 0.17 + 0.05 * beat
    } else if wait {
      tilt = -0.12 + 0.10 * beat
    } else {
      tilt = 0.055 * sin(t * 2) + (run ? 0.10 : 0)
    }
    g.translateBy(x: sin(t * 1.6) * 4, y: -129 + bounce * 0.5 + (idle || failed ? 12 : 0))
    g.rotate(by: tilt)
    line(-17, -36, -24, -62, ink, 5)
    box(-31, -69, 14, 14, 7, light, 3)
    glow(-24, -62, 23, light, 0.6)
    box(-59, -46, 120, 91, 33, c, 5)
    box(-56, 4, 110, 38, 20, ink, 0, 0.24)
    box(-41, -40, 77, 9, 5, 0xffffff, 0, 0.48)
    box(-66, -12, 21, 38, 10, c, 4)
    box(-60, -5, 9, 22, 5, ink, 0, 0.4)
    box(-34, -26, 94, 59, 21, 0x091427, 4)
    box(-26, -21, 75, 8, 5, 0xa5dbff, 0, 0.15)
    let blink = t.truncatingRemainder(dividingBy: 3.7) > 3.52
    for i in [-1.0, 1.0] {
      let x = 14 + i * 19 + sin(t * 1.5) * 4
      glow(x, 6, 21, light, 0.4)
      if idle {
        line(x - 9, 5, x, 9, light, 6.5)
        line(x, 9, x + 9, 5, light, 6.5)
      } else if failed {
        line(x - 8, -3, x + 8, 13, light, 6)
        line(x + 8, -3, x - 8, 13, light, 6)
      } else if a.phase == .done {
        line(x - 7, 7, x, -1, light, 5)
        line(x, -1, x + 7, 7, light, 5)
      } else {
        let eyeWidth: Double = wait ? 16 : 12
        box(x - eyeWidth / 2, blink ? 6 : -6, eyeWidth, blink ? 4 : 24, 6, light)
      }
    }
    if idle {
      g.saveGState()
      g.translateBy(x: 70, y: -68 - 7 * beat)
      g.rotate(by: -0.3)
      line(-12, -13, 12, -13, light, 6)
      line(12, -13, -12, 13, light, 6)
      line(-12, 13, 12, 13, light, 6)
      g.restoreGState()
    }
    if wait && compact {
      let v = sin(t * 6) * 3
      line(73, -31, 85 + v, -41, light, 7)
      line(78, -9, 94 + v, -10, light, 7)
    } else if wait {
      let y = -72 + sin(t * 5) * 8
      glow(67, y, 44, light, 0.65)
      box(58, y - 20, 15, 30, 6, light, 3)
      box(58, y + 15, 15, 15, 7, light, 3)
    }
  }
  func animate(_ actors: [Actor], time: Double) {
    room(time)
    for a in actors { robot(a, time) }
  }
}
