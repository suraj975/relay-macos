import Foundation

enum StudioTab: String, CaseIterable {
  case overview = "Overview"
  case rooms = "Rooms"
  case timeline = "Timeline"
  var icon: String {
    switch self {
    case .overview: return "square.grid.2x2"
    case .rooms: return "cube"
    case .timeline: return "chart.bar.xaxis"
    }
  }
}

extension Session {
  var roomID: String { cwd.isEmpty ? "host|" + source : "dir|" + cwd }
  var station: String { provider == "Terminal" && !tty.isEmpty ? title + " · " + tty : title }
}

struct ProjectRoom: Identifiable {
  let id: String, name: String, members: [Session]
  static func group(_ rows: [Session]) -> [ProjectRoom] {
    let grouped = Dictionary(grouping: rows, by: \.roomID)
    var seen = Set<String>()
    let groups = rows.filter { seen.insert($0.roomID).inserted }
    let names = Dictionary(grouping: groups, by: \.project)
    return groups.map { s in
      let name = names[s.project]!.count > 1 && !s.cwd.isEmpty ? s.cwd : s.project
      return ProjectRoom(id: s.roomID, name: name, members: grouped[s.roomID]!)
    }
  }
}

struct ActivitySpan: Equatable {
  var phase: Phase, start: Double, end: Double
}
struct ActivityTrack {
  var session: Session
  var spans: [ActivitySpan] = []
  var present = false
  func visible(since: Double, now: Double) -> [ActivitySpan] {
    spans.compactMap { span in
      guard span.end >= since, span.start <= now else { return nil }
      return ActivitySpan(phase: span.phase, start: max(since, span.start), end: min(now, span.end))
    }
  }
}
struct ActivityEvent: Identifiable {
  let id = UUID()
  let key: String, label: String, state: Phase, date: Double
}

// Keep at most 30 minutes in memory. Never infer activity before the first scan,
// after a session disappears or across a sleep / long gap between samples.
struct ActivityLog {
  var tracks = [String: ActivityTrack]()
  var events = [ActivityEvent]()
  var firstSample: Double?
  var lastSample: Double = 0
  mutating func sample(_ sessions: [Session], at now: Double) {
    if now < lastSample { self = ActivityLog() }
    let cutoff = now - 1800
    let gap = now - lastSample > 12
    let visible = sessions.filter { $0.live || ($0.phase == .done && $0.time > cutoff) }
    let ids = Set(visible.map(\.id))
    var updates = [ActivityEvent]()
    for s in visible {
      var t = tracks[s.id] ?? ActivityTrack(session: s)
      let previous = t.spans.last?.phase
      if !t.present || gap || previous != s.phase {
        if t.present && !gap && !t.spans.isEmpty { t.spans[t.spans.count - 1].end = now }
        t.spans.append(ActivitySpan(phase: s.phase, start: now, end: now))
        let label =
          firstSample == nil
          ? "First seen" : !t.present ? "Detected" : gap ? "Resumed tracking" : "Changed to"
        updates.append(ActivityEvent(key: s.id, label: label, state: s.phase, date: now))
      } else {
        t.spans[t.spans.count - 1].end = now
      }
      t.session = s
      t.present = true
      t.spans.removeAll { $0.end < cutoff }
      tracks[s.id] = t
    }
    for id in Array(tracks.keys) where !ids.contains(id) {
      guard var t = tracks[id] else { continue }
      if t.present {
        updates.append(ActivityEvent(key: id, label: "Left Studio", state: .offline, date: now))
      }
      t.present = false
      t.spans.removeAll { $0.end < cutoff }
      tracks[id] = t.spans.isEmpty ? nil : t
    }
    events = Array(
      (updates + events).filter { $0.date >= cutoff && tracks[$0.key] != nil }.prefix(400))
    lastSample = now
    if firstSample == nil { firstSample = now }
  }
  func list(includePast: Bool, since: Double) -> [Session] {
    tracks.values.filter { $0.present || (includePast && ($0.spans.last?.end ?? 0) >= since) }
      .sorted { a, b in
        if a.present != b.present { return a.present }
        if a.session.phase != b.session.phase {
          return a.session.phase.order < b.session.phase.order
        }
        if a.session.time != b.session.time { return a.session.time > b.session.time }
        return a.session.id < b.session.id
      }.map(\.session)
  }
}
