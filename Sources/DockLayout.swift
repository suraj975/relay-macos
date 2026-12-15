import Foundation

enum DockEdge: String, Codable, CaseIterable {
  case left = "Left"
  case right = "Right"
}
enum DockFilter: String, Codable, CaseIterable {
  case all = "All"
  case active = "Active"
  case alerts = "Alerts"
  func includes(_ s: Session, now: Double) -> Bool {
    switch self {
    case .all: return s.live || (s.phase == .done && s.time > now - 1800)
    case .active: return s.phase == .running || s.phase == .waiting || s.phase == .failed
    case .alerts: return s.phase == .waiting || s.phase == .failed
    }
  }
}

/// Keep a turn in one slot through streaming, requests and completion.
/// Provider timestamps seed the initial order. A fresh run renews the slot.
struct DockOrder {
  private var uses: [String: (phase: Phase, time: Double)] = [:]

  mutating func update(_ sessions: [Session], now: Double = Date().timeIntervalSince1970) {
    var next: [String: (phase: Phase, time: Double)] = [:]
    for s in sessions where s.live || s.phase == .done {
      let old = uses[s.id]
      let resumed = s.phase == .running && old != nil && old?.phase != .running
        && old?.phase != .waiting
      let initial = s.time > 0 || uses.isEmpty ? s.time : now
      next[s.id] = (s.phase, resumed ? now : old?.time ?? initial)
    }
    uses = next
  }

  func rows(
    _ sessions: [Session], filter: DockFilter = .all, query: String = "",
    now: Double = Date().timeIntervalSince1970
  ) -> [Session] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return sessions.filter {
      term.isEmpty ? filter.includes($0, now: now) : $0.search.localizedCaseInsensitiveContains(term)
    }.sorted { a, b in
      let left = uses[a.id]?.time ?? a.time
      let right = uses[b.id]?.time ?? b.time
      return left == right ? a.id < b.id : left > right
    }
  }
}

struct DockConfig: Codable, Equatable {
  var enabled = true, autoHide = false, small = false, animate = true
  var edge = DockEdge.right
  var filter = DockFilter.all
  var display = ""
  // Relative vertical position along the usable portion of this display.
  var fraction = 0.5

  static let key = "floatingDock.v1"
  static func read(_ defaults: UserDefaults) -> DockConfig {
    guard let d = defaults.data(forKey: key),
      let value = try? JSONDecoder().decode(Self.self, from: d)
    else { return Self() }
    return value
  }
  func save(_ defaults: UserDefaults) {
    if let d = try? JSONEncoder().encode(self) { defaults.set(d, forKey: Self.key) }
  }
}

struct DockLayout {
  let screen: CGRect
  let prefs: DockConfig
  let count: Int
  var row: CGFloat { prefs.small ? 44 : 72 }
  var width: CGFloat { row + 10 }
  /// Height of the search button between the grip and the session list.
  static let searchBar: CGFloat = 32
  var slots: Int { min(count, 6, max(1, Int((screen.height - 132 - Self.searchBar) / row))) }
  var height: CGFloat { CGFloat(slots) * row + 103 + Self.searchBar }
  var travel: CGFloat { max(0, screen.height - height - 16) }
  var expanded: CGRect {
    let x = prefs.edge == .left ? screen.minX + 6 : screen.maxX - width - 6
    return CGRect(
      x: x.rounded(), y: (screen.minY + 8 + travel * min(1, max(0, prefs.fraction))).rounded(),
      width: width, height: height)
  }
  var tab: CGRect {
    let x = prefs.edge == .left ? screen.minX : screen.maxX - 16
    return CGRect(x: x, y: (expanded.midY - 39).rounded(), width: 16, height: 78)
  }
  func moved(pointer: CGPoint, fromTop: CGFloat) -> DockConfig {
    var updated = prefs
    updated.edge = pointer.x < screen.midX ? .left : .right
    let bottom = pointer.y + fromTop - height
    updated.fraction = travel > 0 ? min(1, max(0, (bottom - screen.minY - 8) / travel)) : 0.5
    return updated
  }
  func beside(size: CGSize, centerY: CGFloat) -> CGRect {
    let x = prefs.edge == .right ? expanded.minX - size.width - 9 : expanded.maxX + 9
    let y = min(screen.maxY - size.height - 6, max(screen.minY + 6, centerY - size.height / 2))
    return CGRect(x: x, y: y.rounded(), width: size.width, height: size.height)
  }
}
