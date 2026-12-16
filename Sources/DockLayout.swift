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

/// A request temporarily pins its session above the work list. Finishing or
/// becoming idle must not replace the position earned by the last work event.
struct DockOrder {
  private struct Entry {
    let phase: Phase
    let progress: Double
    let workAt: Double
    let runningSince: Double?
    let request: [String]
    let requestedAt: Double
  }
  private var uses: [String: Entry] = [:]

  mutating func update(_ sessions: [Session], now: Double = Date().timeIntervalSince1970) {
    var next = [String: Entry]()
    for s in sessions where s.live || s.phase == .done {
      let old = uses[s.id]
      let progress = s.workTime ?? s.time
      let initial = s.time > 0 || uses.isEmpty ? s.time : now
      var workAt = old?.workAt ?? initial
      if let old, s.phase == .running {
        if old.phase != .running {
          workAt = now
        } else if progress > old.progress {
          workAt = max(workAt, progress)
        }
      }
      let request = s.requestID.map { [$0] } ?? s.questions.map(\.call)
      let sameRequest = old?.phase == .waiting && old?.request == request
      let requestedAt = sameRequest ? old?.requestedAt ?? initial : (old == nil ? initial : now)
      next[s.id] = Entry(
        phase: s.phase, progress: progress, workAt: workAt,
        runningSince: s.phase == .running ? (old?.runningSince ?? now) : nil,
        request: request,
        requestedAt: requestedAt)
    }
    uses = next
  }

  // Keep the target under the pointer fixed. New rows append until pointer exit.
  static func frozen(_ rows: [Session], previous: [Session]) -> [Session] {
    let current = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
    let ids = Set(previous.map(\.id))
    return previous.map { current[$0.id] ?? $0 } + rows.filter { !ids.contains($0.id) }
  }
  func runningSince(_ s: Session) -> Double? { uses[s.id]?.runningSince }
  private func rank(_ s: Session) -> Double {
    guard let entry = uses[s.id] else { return s.time }
    return s.phase == .waiting ? entry.requestedAt : entry.workAt
  }

  func rows(
    _ sessions: [Session], filter: DockFilter = .all, query: String = "",
    now: Double = Date().timeIntervalSince1970
  ) -> [Session] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return sessions.filter {
      term.isEmpty
        ? filter.includes($0, now: now) : $0.search.localizedCaseInsensitiveContains(term)
    }.sorted { a, b in
      if (a.phase == .waiting) != (b.phase == .waiting) { return a.phase == .waiting }
      let left = rank(a)
      let right = rank(b)
      return left == right ? a.id < b.id : left > right
    }
  }
}

enum DockExpansion: String, CaseIterable, Codable {
  case hover = "Expand on hover"
  case always = "Always expanded"
  case never = "Compact only"
}

struct DockConfig: Codable, Equatable {
  // Optional storage lets the existing dock preferences migrate in place.
  private var expansionMode: DockExpansion?
  private var delay: Double?
  private var freeze: Bool?
  var expansion: DockExpansion {
    get { expansionMode ?? .hover }
    set { expansionMode = newValue }
  }
  var hoverDelay: Double {
    get { min(1.5, max(0, delay ?? 0.3)) }
    set { delay = newValue }
  }
  var freezeOrder: Bool {
    get { freeze ?? true }
    set { freeze = newValue }
  }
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
  var wide = false
  var width: CGFloat { wide ? min(332, screen.width - 12) : row + 10 }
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
    return CGRect(
      x: max(screen.minX + 6, min(x, screen.maxX - size.width - 6)),
      y: y.rounded(), width: size.width, height: size.height)
  }
}
