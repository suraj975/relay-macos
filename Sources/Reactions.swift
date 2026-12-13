import AppKit

extension Phase {
  var signal: Int {
    switch self {
    case .running: return 0x5df1bd
    case .waiting: return 0xffbc49
    case .idle: return 0x99bffc
    case .done: return 0xc5acff
    case .failed: return 0xff687a
    default: return 0xb1b7c6
    }
  }
  var symbol: String {
    switch self {
    case .running: return "waveform"
    case .waiting: return "exclamationmark.circle.fill"
    case .idle: return "moon.fill"
    case .done: return "checkmark.circle.fill"
    case .failed: return "xmark.circle.fill"
    case .saved: return "archivebox.fill"
    case .offline: return "minus.circle.fill"
    }
  }
}

extension Session {
  var robotColor: Int {
    switch provider {
    case "Claude Code": return 0
    case "Codex": return 1
    case "Terminal": return 2
    default: return 3
    }
  }
}

extension Paint {
  // Draw in a 16 pt coordinate system. All five silhouettes stay legible at rest.
  func statusBadge(
    phase: Phase, center: CGPoint, size: CGFloat, time: Double, question: Bool = false
  ) {
    g.saveGState()
    defer { g.restoreGState() }
    g.translateBy(x: center.x, y: center.y)
    g.scaleBy(x: size / 16, y: size / 16)
    let dark = 0x0b1223
    func disk(_ r: Double, _ c: Int, _ x: Double = 0, _ y: Double = 0) {
      g.setFillColor(color(c))
      g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    disk(9.5, dark)
    disk(8, phase.signal)
    switch phase {
    case .running:
      for i in -1...1 {
        let x = Double(i) * 3.45
        let h = (i == 0 ? 3.85 : 2.1) + sin(time * 8 + Double(i) * 2.2) * 1.1
        line(x, -h, x, h, dark, 2.05)
      }
    case .waiting:
      if question {
        g.beginPath()
        g.move(to: CGPoint(x: -2.6, y: -2.9))
        g.addCurve(
          to: CGPoint(x: 2.6, y: -2.9), control1: CGPoint(x: -2.3, y: -6.1),
          control2: CGPoint(x: 2.6, y: -6.1))
        g.addCurve(
          to: CGPoint(x: 0, y: 1), control1: CGPoint(x: 2.6, y: -0.6),
          control2: CGPoint(x: 0, y: -1))
        g.setStrokeColor(color(dark))
        g.setLineWidth(2.1)
        g.setLineCap(.round)
        g.strokePath()
      } else {
        box(-1.28, -5, 2.56, 6.4, 1.25, dark)
      }
      disk(1.35, dark, 0, 4)
    case .idle:
      disk(4.95, dark)
      disk(4.44, phase.signal, 2.8, -2.7)
    case .done:
      line(-4.1, 0, -1, 3.2, dark, 2.25)
      line(-1, 3.2, 4.5, -3.2, dark, 2.25)
    case .failed:
      line(-3.2, -3.2, 3.2, 3.2, dark, 2.35)
      line(3.2, -3.2, -3.2, 3.2, dark, 2.35)
    default: line(-3, 0, 3, 0, dark, 2.3)
    }
  }

  func dockTile(
    size: CGFloat, slot: Int, phase: Phase, time: Double, age: Double, over: Bool, question: Bool
  ) {
    let small = size < 50
    let hot = phase == .waiting || phase == .failed
    let live = phase == .running
    let pulse = (sin(time * 3.8) + 1) * 0.5
    let signal = phase.signal
    let cx = size / 2
    let cy: CGFloat = small ? 22 : 28
    let r: CGFloat = small ? 18.5 : 23.5
    let rect = CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
    if over || hot {
      box(1, 1, size - 2, size - 2, small ? 12 : 17, signal, 0, over ? 0.18 : 0.075 + 0.038 * pulse)
    }
    let ring = hot ? 0.7 + 0.3 * pulse : live ? 0.34 : phase == .idle ? 0.16 : 0.56
    g.setFillColor(color(signal, live || hot ? 0.11 : 0.05))
    g.fillEllipse(in: rect)
    g.setStrokeColor(color(signal, over ? 0.9 : ring))
    g.setLineWidth(hot ? 1.8 : 1)
    g.strokeEllipse(in: rect)
    if live {
      let a = time * 1.6
      g.beginPath()
      g.addArc(
        center: CGPoint(x: cx, y: cy), radius: r, startAngle: a, endAngle: a + 1.85,
        clockwise: false)
      g.setLineCap(.round)
      g.setLineWidth(2)
      g.setStrokeColor(color(signal))
      g.strokePath()
      g.setFillColor(color(0xc2ffea))
      g.fillEllipse(
        in: CGRect(
          x: cx + r * cos(a + 1.85) - 1.75, y: cy + r * sin(a + 1.85) - 1.75, width: 3.5,
          height: 3.5))
    }
    let actor = Actor(slot: slot, phase: phase, age: age)
    let pose = actor.pose(time)
    let enter = min(1, max(0, age) / 0.40)
    let scale = (r * 2 / (over ? 230 : 250)) * (1 - 0.30 * pow(1 - enter, 2))
    g.saveGState()
    g.translateBy(x: cx - 1, y: cy + r * 0.80)
    g.scaleBy(x: scale * pose.1, y: scale)
    g.translateBy(x: -pose.0.x, y: -pose.0.y)
    robot(actor, time, compact: true)
    g.restoreGState()
    let diameter: CGFloat = small ? 14 : hot ? 19 : 16
    let center = CGPoint(x: cx + r * 0.8, y: cy + (question ? -1 : 1) * r * 0.67)
    statusBadge(phase: phase, center: center, size: diameter, time: time, question: question)
  }
}
