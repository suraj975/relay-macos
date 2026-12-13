import SwiftUI

extension Paint {
  // One 40-by-40 sprite per session. Mirroring points the laptops toward the terminal.
  func pixelAgent(_ s: Session, _ u: Double, _ flip: Bool) {
    let idle = s.phase == .idle
    let run = s.phase == .running
    let waiting = s.phase == .waiting
    let done = s.phase == .done
    let err = s.phase == .failed
    let (shell, shade) = [
      (0xec9057, 0xb55c37), (0xefe8d1, 0xaaa994), (0xa2c0cb, 0x688598), (0xb7bea0, 0x778b75),
    ][s.robotColor]
    let dark = 0x151c24
    let signal = s.phase.signal
    let blink = u.truncatingRemainder(dividingBy: 3.5) < 0.13
    let bob = round(sin(u * (idle ? 2 : 3.6)) * 0.8)
    let jump = done ? round(3 * max(0, sin(4 * u))) : 0
    let h = (idle ? 14.0 : 8.0) + bob + (err ? 2 : 0) - jump
    func panel(_ x: Double, _ y: Double, _ w: Double, _ height: Double, _ col: Int, _ k: Double = 1)
    {
      pixel(x + k, y, w - 2 * k, height, col)
      pixel(x, y + k, w, height - 2 * k, col)
    }
    func shape(_ x: Double, _ y: Double, _ w: Double, _ height: Double, _ col: Int, _ k: Double = 1)
    {
      panel(x - 1, y - 1, w + 2, height + 2, dark, k + 1)
      panel(x, y, w, height, col, k)
    }
    g.setShouldAntialias(false)
    pixel(7, 35, 26, 3, 0x11161c, 0.46)
    g.saveGState()
    if flip {
      g.translateBy(x: 40, y: 0)
      g.scaleBy(x: -1, y: 1)
    }
    if run { g.translateBy(x: round(1.5 * sin(u * 1.4)), y: 0) }
    if !idle {
      for x in [12.0, 21] {
        pixel(x + 1, h + 20, 4, 6, dark)
        shape(x, 33, 7, 3, shade)
        pixel(x + 1, 33, 5, 1, shell)
      }
    }
    shape(13, h + 14, 13, 9, shade, 2)
    pixel(14, h + 16, 11, 4, shell)
    pixel(18, h + 17, 6, 2, dark)
    pixel(19, h + 17, 2, 1, signal)
    if !idle {
      pixel(15, h - 4, 1, 5, dark)
      shape(14, h - 5, 3, 3, signal)
    }
    shape(8, h, 23, 15, shade, 3)
    panel(8, h, 23, 12, shell, 3)
    shape(6, h + 5, 3, 7, shade)
    pixel(7, h + 6, 1, 3, shell)
    panel(12, h + 3, 18, 10, dark, 2)
    for x in [16.0, 24] {
      let y = h + 6
      if blink || idle {
        pixel(x - 1, y + 3, 4, 1, signal)
      } else if done {
        pixel(x, y, 2, 1, signal)
        pixel(x - 1, y + 1, 1, 2, signal)
        pixel(x + 2, y + 1, 1, 2, signal)
      } else if err {
        for a in [0.0, 1, 2, 3] {
          pixel(x + a - 1, y + a, 1, 1, signal)
          pixel(x + a - 1, y + 3 - a, 1, 1, signal)
        }
      } else {
        pixel(x, y, 2, waiting ? 5 : 4, signal)
      }
    }
    if run {
      let tap = round(sin(13 * u))
      shape(10, h + 16, 4, 5, shade)
      shape(13, h + 18 + tap, 5, 3, shell)
      shape(26, h + 17 - tap, 4, 4, shell)
      shape(17, 32, 17, 2, 0x7b8684, 0)
      for i in 0..<8 { pixel(22 + Double(i) * 0.52, 24 + Double(i), 12, 1, dark) }
      for i in 0..<7 { pixel(23 + Double(i) * 0.56, 25 + Double(i), 10, 1, 0x98a19d) }
      pixel(29, 27, 2, 2, 0xffeece)
    } else if idle {
      shape(10, 32, 7, 4, shell)
      shape(24, 32, 7, 4, shell)
    } else {
      for left in [true, false] {
        if done || ((waiting || err) && left) {
          let x = left ? 2.0 : 34
          pixel(left ? 4 : 25, h + 16, 11, 3, dark)
          pixel(left ? 5 : 26, h + 17, 9, 1, shade)
          pixel(x + 1, h + 12, 3, 5, dark)
          shape(x, h + 9 + round(2 * sin(7 * u)), 5, 5, shell)
        } else {
          shape(left ? 9 : 26, h + 16, 4, 6, shell)
        }
      }
    }
    g.restoreGState()
    if waiting || err {
      let x = flip ? 1.0 : 29
      let y = 2 + round(sin(u * 4))
      shape(x, y, 10, 10, signal, 2)
      pixel(x + 3, y + 9, 3, 3, signal)
      pixel(x + 4, y + 2, 2, 4, dark)
      pixel(x + 4, y + 7, 2, 1, dark)
    }
    if idle {
      for i in [0.0, 1] {
        let x = 25 + 6 * i
        let y = 8 - 6 * i + round(1.4 * sin(u * 2 + i))
        pixel(x, y, 5, 1, signal)
        pixel(x, y + 4, 5, 1, signal)
        for k in [1.0, 2, 3] { pixel(x + 4 - k, y + k, 1, 1, signal) }
      }
    }
    if done {
      for i in 0..<5 {
        let f = (0.6 * u + Double(i) * 0.43).truncatingRemainder(dividingBy: 1)
        let x = Double(3 + 8 * i)
        let y = 18 - 15 * f
        pixel(x, y, 1, 3, signal)
        pixel(x - 1, y + 1, 3, 1, signal)
      }
    }
  }
}
