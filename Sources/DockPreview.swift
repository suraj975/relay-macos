import AppKit
import SwiftUI

let unreadBlue = NSColor(red: 0.18, green: 0.75, blue: 1, alpha: 1)

func shortAge(_ time: Double) -> String {
  guard time > 0 else { return "" }
  let seconds = max(0, Date().timeIntervalSince1970 - time)
  if seconds < 60 { return "Now" }
  if seconds < 3600 { return "\(Int(seconds / 60))m" }
  return "\(Int(seconds / 3600))h"
}

extension DockRobot {
  func dot(x: CGFloat, y: CGFloat) {
    unreadBlue.setFill()
    let circle = NSBezierPath(ovalIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
    circle.fill()
    NSColor(white: 0.08, alpha: 1).setStroke()
    circle.lineWidth = 1
    circle.stroke()
  }

  func drawExpanded(_ g: CGContext) {
    let tone = NSColor(cgColor: Paint(g: g).color(session.phase.signal))!
    let h = bounds.height
    let w = bounds.width
    let cy = h / 2
    if over || isHighlighted {
      tone.withAlphaComponent(0.12).setFill()
      NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 12, yRadius: 12).fill()
    }
    NSColor(white: 1, alpha: 0.09).setFill()
    NSRect(x: 10, y: h - 1, width: w - 20, height: 0.5).fill()
    g.saveGState()
    g.translateBy(x: 7, y: cy - 22)
    Paint(g: g).dockTile(
      size: 44, slot: session.robotColor, phase: session.phase, time: clockTime + seed,
      age: max(0, clockTime - arrival), over: false, question: session.question != nil)
    g.restoreGState()
    func label(
      _ string: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat,
      _ size: CGFloat, _ weight: NSFont.Weight, _ ink: NSColor
    ) {
      let style = NSMutableParagraphStyle()
      style.lineBreakMode = .byTruncatingTail
      (string as NSString).draw(
        in: CGRect(x: x, y: y, width: max(0, width), height: size + 5),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: size, weight: weight),
          .foregroundColor: ink, .paragraphStyle: style,
        ])
    }
    let nameWidth = w - 132 - (unread ? 16 : 0)
    label(caption, 61, cy - 18, nameWidth, 14, .semibold, .white)
    if unread {
      let measured = (caption as NSString).size(withAttributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .semibold)
      ]).width
      dot(x: 71 + min(measured, nameWidth), y: cy - 9)
    }
    label(session.dockLabel, 61, cy + 2, w - 100, 12, .medium, tone)
    label(shortAge(session.time), w - 64, cy - 9, 36, 12, .regular, .lightGray)
    label("↗", w - 24, cy - 11, 20, 15, .medium, .white)
  }
}

struct PeekCard: View {
  let session: Session
  let runningSince: Double?
  let review: Bool
  let unread: Bool
  let open: () -> Void
  let mark: () -> Void
  var info: DockActivity { session.preview }
  var actionTitle: String {
    if review { return "Review request" }
    if session.question != nil { return "Answer in Codex" }
    if session.action.hasPrefix("Copy") { return "Session details" }
    return session.phase == .done ? "Open result" : session.action
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Image(systemName: session.glyph).foregroundStyle(session.tint)
        Text(verbatim: session.provider).fontWeight(.medium).lineLimit(1)
        Spacer()
        if unread {
          HStack(spacing: 6) {
            Circle().fill(Color(nsColor: unreadBlue)).frame(width: 8, height: 8)
            Text("Unread")
          }
        } else if session.phase == .waiting {
          Text(review ? "Approval" : session.question != nil ? "Question" : "Needs you")
            .foregroundStyle(amber)
        } else {
          StateLabel(phase: session.phase).fixedSize()
        }
      }.foregroundStyle(dim)
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: session.title).font(.system(size: 18, weight: .semibold)).lineLimit(2)
        Text(
          verbatim: [
            session.project, session.source, session.pane.isEmpty ? session.tty : session.pane,
          ]
          .filter { !$0.isEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
          .joined(separator: "  ·  ")
        ).foregroundStyle(dim).lineLimit(1).truncationMode(.middle)
      }
      Divider()
      if let q = session.question {
        Text(verbatim: q.summary).fontWeight(.medium).lineLimit(4)
        if !q.choices.isEmpty { Text(verbatim: q.choices).foregroundStyle(dim).lineLimit(3) }
      } else if session.phase == .running {
        ForEach(Array(info.steps.enumerated()), id: \.offset) { _, step in
          HStack {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(mint)
            Text(verbatim: step).lineLimit(1)
          }
        }
        HStack {
          Image(systemName: "waveform").foregroundStyle(mint)
          Text(verbatim: session.dockLabel).fontWeight(.semibold).lineLimit(2)
          Spacer()
          if let n = info.completed, let total = info.total {
            Text("\(n) / \(total)").monospacedDigit().foregroundStyle(dim)
          }
        }
        if let n = info.completed, let total = info.total {
          GeometryReader { track in
            Capsule().fill(.white.opacity(0.14)).overlay(alignment: .leading) {
              Capsule().fill(mint).frame(width: track.size.width * CGFloat(n) / CGFloat(total))
            }
          }.frame(height: 6)
        }
      } else if session.phase == .done {
        Label("Finished", systemImage: "checkmark.circle.fill").foregroundStyle(
          Color(red: 0.78, green: 0.69, blue: 1))
        if !info.result.isEmpty { Text(verbatim: info.result).lineLimit(4) }
        HStack(spacing: 16) {
          if let files = info.filesChanged { Label("\(files) files changed", systemImage: "doc") }
          if let tests = info.testsPassed {
            Label("\(tests) tests passed", systemImage: "checkmark.circle")
          }
        }.foregroundStyle(dim).font(.callout)
      }
      HStack {
        Button(action: open) {
          Label(actionTitle, systemImage: review ? "tray.fill" : "arrow.up.right")
            .fontWeight(.semibold).padding(.horizontal, 12).padding(.vertical, 8)
            .background(mint, in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(.black)
        }.buttonStyle(.plain)
        Spacer()
        if unread {
          Button("Mark as read", action: mark).buttonStyle(.plain).foregroundStyle(.white)
        } else if let runningSince {
          Text(Date(timeIntervalSince1970: runningSince), style: .timer).fixedSize()
            .monospacedDigit().foregroundStyle(dim).help("Time observed running in Relay")
        } else if session.time > 0 {
          Text(Date(timeIntervalSince1970: session.time), style: .relative).font(.caption)
            .foregroundStyle(dim)
        }
      }.padding(.top, 3)
    }.padding(17).frame(width: 340, alignment: .leading).fixedSize(
      horizontal: false, vertical: true
    )
    .background(
      LinearGradient(
        colors: [Color(red: 0.13, green: 0.17, blue: 0.22), bg],
        startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 17)
    )
    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.22)))
    .foregroundStyle(.white).preferredColorScheme(.dark)
  }
}
