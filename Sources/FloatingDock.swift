import AppKit
import SwiftUI

extension NSScreen {
  var relayID: String {
    guard let n = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
      return localizedName
    }
    if let uuid = CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue() {
      return CFUUIDCreateString(nil, uuid) as String
    }
    return n.stringValue
  }
}

final class DockPreferences: ObservableObject {
  let defaults: UserDefaults
  var changed: (() -> Void)?
  @Published var config: DockConfig {
    didSet {
      if config != oldValue {
        config.save(defaults)
        changed?()
      }
    }
  }
  init(_ defaults: UserDefaults = .standard) {
    self.defaults = defaults
    config = DockConfig.read(defaults)
  }
  @Published var displays = NSScreen.screens
}

final class RailPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  init(name: String) {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    title = name
    isReleasedWhenClosed = false
    becomesKeyOnlyIfNeeded = true
    hidesOnDeactivate = false
    isFloatingPanel = true
    backgroundColor = .clear
    isOpaque = false
    isMovable = false
    hasShadow = true
    level = .floating
    animationBehavior = .none
    collectionBehavior = [
      .canJoinAllApplications, .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
  }
}

class FlippedView: NSView {
  override var isFlipped: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
final class DockSurface: FlippedView {
  var accent = NSColor(mint)
  override func draw(_ dirtyRect: NSRect) {
    let base = NSColor(red: 0.064, green: 0.077, blue: 0.119, alpha: 1)
    let top = base.blended(withFraction: 0.13, of: accent) ?? base
    let bottom = NSColor(red: 0.124, green: 0.13, blue: 0.205, alpha: 1)
    NSGradient(colors: [top, base, base, base, bottom])?.draw(in: bounds, angle: 90)
  }
}
final class DockGrip: FlippedView {
  weak var rail: FloatingDock?
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
  override func mouseDown(with e: NSEvent) {
    if e.clickCount == 2 {
      rail?.center()
      return
    }
    guard let win = window else { return }
    rail?.beginDrag(win.convertPoint(toScreen: e.locationInWindow))
    NSCursor.closedHand.push()
  }
  override func mouseDragged(with e: NSEvent) {
    if let win = window { rail?.drag(win.convertPoint(toScreen: e.locationInWindow)) }
  }
  override func mouseUp(with event: NSEvent) {
    if rail?.dragOffset != nil {
      rail?.endDrag()
      NSCursor.pop()
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    if let g = NSGraphicsContext.current?.cgContext {
      let paint = Paint(g: g)
      for (i, h) in [7.0, 14.0, 10.0].enumerated() {
        let x = (bounds.width > 150 ? 19 : bounds.midX - 16) + Double(i) * 4.7
        paint.line(x - 1, bounds.midY + h / 2, x + 1, bounds.midY - h / 2, 0x5df1bd, 3.3)
      }
    }
    if bounds.width > 150 {
      ("Relay" as NSString).draw(
        at: NSPoint(x: 41, y: bounds.midY - 11),
        withAttributes: [
          .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 17, weight: .bold),
        ])
    }
    NSColor(white: 0.94, alpha: 0.58).setFill()
    for x in [5, 10, 15] {
      for y in [-2.5, 2.5] {
        NSBezierPath(
          ovalIn: NSRect(
            x: bounds.midX + CGFloat(x) - 1.25, y: bounds.midY + CGFloat(y) - 1.25, width: 2.5,
            height: 2.5)
        ).fill()
      }
    }
  }
}
class RailButton: NSButton {
  override var acceptsFirstResponder: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  init(_ label: String) {
    super.init(frame: .zero)
    title = label
    isBordered = false
    setButtonType(.momentaryChange)
    font = .systemFont(ofSize: 12, weight: .semibold)
    contentTintColor = NSColor(white: 0.9, alpha: 1)
    setAccessibilityLabel(label)
  }
  required init?(coder: NSCoder) { fatalError() }
}

// AppKit's imageLeading layout pins the icon to the left edge on borderless
// buttons. Center the grid and count as a single unit inside the pill.
final class DockCounter: RailButton {
  var showsGrid = false
  override func draw(_ dirtyRect: NSRect) {
    let ink = (contentTintColor ?? .white).withAlphaComponent(isHighlighted ? 0.6 : 1)
    var attributes: [NSAttributedString.Key: Any] = [
      .foregroundColor: ink, .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
    ]
    let label = title as NSString
    var size = label.size(withAttributes: attributes)
    let available = bounds.width - 10
    if size.width > available {
      attributes[.font] = NSFont.monospacedDigitSystemFont(
        ofSize: 12 * available / size.width, weight: .semibold)
      size = label.size(withAttributes: attributes)
    }
    let grid: CGFloat = showsGrid && size.width + 18 <= available ? 18 : 0
    let start = (bounds.midX - (grid + size.width) / 2).rounded()
    if grid > 0 {
      ink.setFill()
      for x in [CGFloat(0), 7] {
        for y in [CGFloat(0), 7] {
          let tile = CGRect(x: start + x, y: (bounds.midY - 6).rounded() + y, width: 5, height: 5)
          NSBezierPath(roundedRect: tile, xRadius: 1.25, yRadius: 1.25).fill()
        }
      }
    }
    label.draw(
      at: CGPoint(x: start + grid, y: (bounds.midY - size.height / 2).rounded()),
      withAttributes: attributes)
  }
}

final class DockRobot: RailButton {
  var session: Session
  var caption = ""
  override var isFlipped: Bool { true }
  var clockTime = 0.0
  var arrival = -10.0
  var over = false, unread = false
  let seed: Double
  init(_ s: Session) {
    session = s
    seed = Double(abs(s.id.hashValue % 47)) / 7
    super.init("")
    setAccessibilityLabel("\(s.provider), \(s.title), \(s.phase.rawValue)")
    setAccessibilityIdentifier("session-" + s.id)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) {
    guard let g = NSGraphicsContext.current?.cgContext else { return }
    g.saveGState()
    defer { g.restoreGState() }
    if !isFlipped {
      g.translateBy(x: 0, y: bounds.height)
      g.scaleBy(x: 1, y: -1)
    }
    if bounds.width > 150 {
      drawExpanded(g)
      return
    }
    Paint(g: g).dockTile(
      size: bounds.width, slot: session.robotColor, phase: session.phase, time: clockTime + seed,
      age: max(0, clockTime - arrival), over: over || isHighlighted,
      question: session.question != nil)
    if unread { dot(x: bounds.width - 7, y: 7) }
    if bounds.width > 50 {
      let style = NSMutableParagraphStyle()
      style.alignment = .center
      style.lineBreakMode = .byTruncatingTail
      let active = session.phase == .waiting || session.phase == .running
      let ink =
        active
        ? NSColor(cgColor: Paint(g: g).color(session.phase.signal))!
        : NSColor(white: 0.93, alpha: over ? 1 : 0.8)
      (caption as NSString).draw(
        in: CGRect(x: 3, y: 55, width: bounds.width - 6, height: 15),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: ink,
          .paragraphStyle: style,
        ])
    }
  }
}

final class FloatingDock: NSObject {
  let window = RailPanel(name: "Relay Dock"), preview = RailPanel(name: "Relay session preview")
  let container = DockSurface(), grip = DockGrip(), scroll = NSScrollView(),
    document = FlippedView()
  let gear = RailButton("Dock settings"), more = DockCounter("Show all sessions"),
    tab = RailButton("Show dock"), searchButton = RailButton("Search sessions"),
    refreshButton = RailButton("Refresh sessions")
  let model: Model, prefs: DockPreferences
  var list = [Session](), buttons = [DockRobot]()
  var config: DockConfig
  private var timer: Timer?
  var dragOffset: CGFloat?
  var collapsed = false
  private var lastInside = 0.0, lastUpdate = 0.0
  private var hovered: DockRobot?
  private var pendingRefresh = false
  private var entryTime: Double?, candidateTime = 0.0, lastHover = 0.0, ageUpdate = 0.0
  private var pendingButton: DockRobot?
  private var orderHeld = false, releasePending = false
  private var hoverWide = false
  private var resizing: Timer?
  private var shownUnread = Set<String>()
  private var lastWaitingCount = 0
  var wide: Bool { config.expansion == .always || (config.expansion == .hover && hoverWide) }
  var showMore: ((CGRect) -> Void)?, openSettings: (() -> Void)?, select: ((Session) -> Void)?
  var activeScreen: NSScreen {
    NSScreen.screens.first { $0.relayID == config.display } ?? NSScreen.screens.first ?? NSScreen
      .main!
  }
  var layout: DockLayout {
    DockLayout(screen: activeScreen.visibleFrame, prefs: config, count: list.count, wide: wide)
  }
  init(_ model: Model, _ prefs: DockPreferences) {
    self.model = model
    self.prefs = prefs
    config = prefs.config
    super.init()
    window.contentView = container
    container.wantsLayer = true
    container.layer?.masksToBounds = true
    container.layer?.cornerCurve = .continuous
    container.layer?.borderWidth = 1
    container.layer?.borderColor = CGColor(gray: 0.62, alpha: 0.45)
    container.layer?.backgroundColor =
      NSColor(red: 0.105, green: 0.119, blue: 0.164, alpha: 0.97).cgColor
    preview.ignoresMouseEvents = false
    grip.rail = self
    grip.toolTip = "Drag vertically or move across the screen. Double-click to center."
    grip.setAccessibilityElement(true)
    grip.setAccessibilityLabel("Move dock")
    gear.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Dock settings")
    gear.imagePosition = .imageOnly
    gear.target = self
    gear.action = #selector(settings)
    gear.toolTip = "Dock settings"
    more.wantsLayer = true
    more.layer?.cornerRadius = 11
    more.target = self
    more.action = #selector(all)
    more.toolTip = "Find a session"
    searchButton.title = ""
    searchButton.image = NSImage(
      systemSymbolName: "magnifyingglass", accessibilityDescription: "Search sessions")
    searchButton.imagePosition = .imageOnly
    searchButton.wantsLayer = true
    searchButton.layer?.cornerRadius = 9
    searchButton.layer?.backgroundColor = NSColor(white: 1, alpha: 0.07).cgColor
    searchButton.target = self
    searchButton.action = #selector(searchClicked)
    refreshButton.title = ""
    refreshButton.image = NSImage(
      systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh sessions")
    refreshButton.imagePosition = .imageOnly
    refreshButton.wantsLayer = true
    refreshButton.layer?.cornerRadius = 9
    refreshButton.layer?.backgroundColor = NSColor(white: 1, alpha: 0.07).cgColor
    refreshButton.target = self
    refreshButton.action = #selector(refreshClicked)
    refreshButton.toolTip = "Refresh sessions"
    tab.title = ""
    tab.target = self
    tab.action = #selector(reveal)
    tab.wantsLayer = true
    tab.layer?.cornerRadius = 2.5
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = false
    scroll.hasHorizontalScroller = false
    scroll.verticalScrollElasticity = .none
    scroll.horizontalScrollElasticity = .none
    scroll.documentView = document
    for v in [grip, searchButton, refreshButton, scroll, gear, more, tab] as [NSView] {
      container.addSubview(v)
    }
    prefs.changed = { [weak self] in self?.applySettings() }
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    applySettings()
  }
  func timing() {
    if !config.enabled {
      timer?.invalidate()
      timer = nil
      return
    }
    guard timer == nil else { return }
    timer = Timer.scheduledTimer(withTimeInterval: 1 / 16, repeats: true) { [weak self] _ in
      self?.pulse()
    }
    timer?.tolerance = 0.012
  }
  func stop() {
    resizing?.invalidate()
    timer?.invalidate()
    timer = nil
    NotificationCenter.default.removeObserver(self)
    preview.orderOut(nil)
    window.orderOut(nil)
  }
  @objc func displaysChanged() {
    prefs.displays = NSScreen.screens
    hidePreview()
    place()
  }
  func applySettings() {
    resizing?.invalidate()
    hoverWide = false
    orderHeld = false
    entryTime = nil
    hidePreview()
    config = prefs.config
    timing()
    collapsed = false
    lastInside = ProcessInfo.processInfo.systemUptime
    refresh(force: true)
  }
  func refresh(force: Bool = false) {
    if dragOffset != nil {
      pendingRefresh = true
      return
    }
    if !config.enabled {
      hidePreview()
      window.orderOut(nil)
      return
    }
    let sorted = model.dockOrder.rows(model.sessions, filter: config.filter)
    let freeze = orderHeld && config.freezeOrder && !force
    // Keep the panel height fixed too, otherwise a newly appended row moves
    // the window vertically when its position is anchored to the bottom.
    let rows = freeze ? Array(DockOrder.frozen(sorted, previous: list).prefix(list.count)) : sorted
    if freeze && rows != sorted { releasePending = true }
    if !freeze { releasePending = false }
    let unread = Set(sorted.filter(model.receipts.unread).map(\.id))
    let available = Set(sorted.map(\.id))
    if !force && rows == list && unread == shownUnread && lastWaitingCount == model.waiting.count
      && buttons.allSatisfy({ $0.isEnabled == available.contains($0.session.id) })
    {
      return
    }
    shownUnread = unread
    lastWaitingCount = model.waiting.count
    let oldWaiting = Dictionary(
      uniqueKeysWithValues: list.filter { $0.phase == .waiting }.map {
        ($0.id, $0.questions.map(\.call))
      })
    let added = Set(
      rows.filter {
        $0.phase == .waiting && oldWaiting[$0.id] != $0.questions.map(\.call)
      }.map(\.id))
    let inserted = Set(rows.map(\.id)).subtracting(list.map(\.id))
    let oldPhases = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0.phase) })
    let changed = Set(rows.filter { oldPhases[$0.id] != $0.phase }.map(\.id)).union(added)
    let sameOrder = rows.map(\.id) == list.map(\.id)
    let firstNew = rows.firstIndex { added.contains($0.id) }
    let resetScroll = !freeze && (!added.isEmpty || (force && !sameOrder))
    if !added.isEmpty || (!inserted.isEmpty && !force && !model.loading) {
      collapsed = false
      lastInside = ProcessInfo.processInfo.systemUptime + 3
    }
    let oldOffset = scroll.contentView.bounds.origin.y
    list = rows
    let existing = Dictionary(uniqueKeysWithValues: buttons.map { ($0.session.id, $0) })
    let ids = available
    if let hovered, !ids.contains(hovered.session.id) { hidePreview() }
    if !sameOrder {
      let keep = Set(rows.map(\.id))
      for b in buttons where !keep.contains(b.session.id) { b.removeFromSuperview() }
      buttons = rows.map { row in
        if let b = existing[row.id] { return b }
        let b = DockRobot(row)
        b.target = self
        b.action = #selector(openSession(_:))
        document.addSubview(b)
        return b
      }
    }
    var redrawPreview = false
    for (b, s) in zip(buttons, rows) {
      let fresh = unread.contains(s.id)
      if hovered === b && (s != b.session || fresh != b.unread || !sameOrder) {
        redrawPreview = true
      }
      b.isEnabled = ids.contains(s.id)
      b.alphaValue = b.isEnabled ? 1 : 0.35
      b.session = s
      b.unread = fresh
      b.needsDisplay = true
    }
    let counts = Dictionary(grouping: rows, by: \.project)
    for b in buttons {
      let s = b.session
      let sameProject = (counts[s.project]?.count ?? 0) > 1
      let generated = s.project.range(of: "-[0-9a-f]{6,}$", options: .regularExpression) != nil
      b.caption = (sameProject || generated || s.project.isEmpty) ? s.station : s.project
      b.setAccessibilityLabel(
        [
          s.provider, s.project, s.title, s.dockLabel, b.unread ? "Unread" : "",
          s.question?.summary ?? "",
        ].joined(
          separator: ", "))
    }
    if motion && !force && !model.loading {
      let t = ProcessInfo.processInfo.systemUptime
      for b in buttons where changed.contains(b.session.id) {
        b.arrival = t
        b.clockTime = t
      }
    }
    if !motion {
      for b in buttons {
        b.arrival = -10
        b.clockTime = 0
      }
    }
    place()
    let focusOffset = CGFloat(max(0, (firstNew ?? 0) - layout.slots + 1)) * layout.row
    scroll.contentView.scroll(
      to: NSPoint(
        x: 0,
        y: resetScroll
          ? focusOffset : min(max(0, document.frame.height - scroll.frame.height), oldOffset)))
    scroll.reflectScrolledClipView(scroll.contentView)
    if redrawPreview, let hovered { showPreview(hovered) }
  }
  func place(width: CGFloat? = nil) {
    guard config.enabled, !NSScreen.screens.isEmpty else { return }
    let l = layout
    var target = collapsed ? l.tab : l.expanded
    if let width, !collapsed {
      if config.edge == .right { target.origin.x = target.maxX - width }
      target.size.width = width
    }
    window.setFrame(target, display: true)
    container.layer?.cornerRadius = collapsed ? 8 : (config.small ? 17 : 21)
    for v in [grip, searchButton, refreshButton, scroll, more, gear] as [NSView] {
      v.isHidden = collapsed
    }
    tab.isHidden = !collapsed
    tab.frame = CGRect(x: 5.5, y: 15, width: 5, height: 48)
    tab.layer?.backgroundColor = NSColor(model.waiting.isEmpty ? mint : amber).cgColor
    grip.frame = CGRect(x: 0, y: 0, width: l.width, height: wide ? 56 : 30)
    // Search and refresh share the row under the grip.
    let half = ((l.width - 15) / 2).rounded(.down)
    searchButton.frame = CGRect(x: 6, y: 30, width: half, height: DockLayout.searchBar - 6)
    refreshButton.frame = CGRect(
      x: l.width - 6 - half, y: 30, width: half, height: DockLayout.searchBar - 6)
    if wide {
      searchButton.frame = CGRect(x: l.width - 82, y: 13, width: 32, height: 30)
      refreshButton.frame = CGRect(x: l.width - 44, y: 13, width: 32, height: 30)
    }
    refreshButton.isEnabled = !model.refreshing
    searchButton.toolTip = "Search sessions  " + model.hotkeys.dockSearch.display
    let top = 30 + DockLayout.searchBar
    scroll.frame = CGRect(x: 5, y: top, width: l.width - 10, height: l.row * CGFloat(l.slots))
    document.frame = CGRect(x: 0, y: 0, width: l.width - 10, height: l.row * CGFloat(buttons.count))
    for (i, b) in buttons.enumerated() {
      b.frame = CGRect(x: 0, y: CGFloat(i) * l.row, width: l.width - 10, height: l.row)
    }
    more.frame = CGRect(x: 6, y: l.height - 68, width: l.width - 12, height: 25)
    let waiting = model.waiting.count
    let tint = NSColor(waiting > 0 ? amber : mint)
    container.accent = tint
    container.layer?.borderColor = tint.withAlphaComponent(waiting > 0 ? 0.7 : 0.32).cgColor
    container.needsDisplay = true
    more.layer?.backgroundColor = tint.withAlphaComponent(0.12).cgColor
    more.showsGrid = !wide && !config.small && waiting == 0
    let symbol = model.waiting.first?.question != nil ? "?" : "!"
    more.title =
      waiting > 0
      ? "\(symbol)  \(waiting)" : list.count > l.slots ? "+\(list.count-l.slots)" : "All"
    more.contentTintColor = tint
    more.needsDisplay = true
    more.toolTip = waiting > 0 ? "\(waiting) waiting · Find a session" : "Find a session"
    more.setAccessibilityLabel(more.toolTip!)
    gear.frame = CGRect(x: 5, y: l.height - 40, width: l.width - 10, height: 34)
    if wide {
      gear.frame = CGRect(x: l.width - 49, y: l.height - 53, width: 38, height: 34)
      more.frame = CGRect(x: 12, y: l.height - 52, width: l.width - 72, height: 32)
      let count = shownUnread.count
      more.title = [
        count > 0 ? "●  \(count) unread" : "", waiting > 0 ? "\(waiting) waiting" : "",
        "\(list.count) sessions",
      ].filter { !$0.isEmpty }.joined(separator: "   ·   ")
      if count > 0 { more.contentTintColor = unreadBlue }
      more.setAccessibilityLabel(more.title)
    }
    if !window.isVisible && !NSApp.isHidden { window.orderFrontRegardless() }
    window.invalidateShadow()
  }
  func setExpanded(_ value: Bool) {
    guard config.expansion == .hover, hoverWide != value else { return }
    hoverWide = value
    resizing?.invalidate()
    let start = window.frame.width
    let end = layout.width
    guard motion, !collapsed else {
      place()
      return
    }
    let began = ProcessInfo.processInfo.systemUptime
    resizing = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] timer in
      guard let self, self.dragOffset == nil, !self.collapsed else {
        timer.invalidate()
        return
      }
      let progress = min(1, (ProcessInfo.processInfo.systemUptime - began) / 0.18)
      self.place(width: (end + (start - end) * pow(1 - progress, 3)).rounded())
      if progress >= 1 { timer.invalidate() }
    }
  }
  func beginDrag(_ p: CGPoint) {
    resizing?.invalidate()
    hidePreview()
    dragOffset = window.frame.maxY - p.y
  }
  func drag(_ p: CGPoint) {
    guard let offset = dragOffset else { return }
    let screen = NSScreen.screens.first { $0.frame.contains(p) } ?? activeScreen
    config.display = screen.relayID
    config = layout.moved(pointer: p, fromTop: offset)
    window.setFrame(layout.expanded, display: true)
  }
  func endDrag() {
    dragOffset = nil
    lastInside = ProcessInfo.processInfo.systemUptime
    prefs.config = config
    if pendingRefresh {
      pendingRefresh = false
      refresh(force: true)
    }
  }
  func center() {
    var v = config
    v.fraction = 0.5
    prefs.config = v
  }
  @objc func reveal() {
    lastInside = ProcessInfo.processInfo.systemUptime
    if collapsed {
      collapsed = false
      place()
    }
  }
  func tuck() {
    leaveDock()
    hidePreview()
    collapsed = true
    place()
  }
  var motion: Bool { config.animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  func leaveDock() {
    entryTime = nil
    orderHeld = false
    pendingButton = nil
    hidePreview()
    setExpanded(false)
    if releasePending {
      releasePending = false
      refresh(force: true)
    }
  }
  func pulse() {
    guard window.isVisible, config.enabled, dragOffset == nil else { return }
    let t = ProcessInfo.processInfo.systemUptime
    let pt = NSEvent.mouseLocation
    let inside = window.frame.contains(pt)
    let onCard = preview.isVisible && preview.frame.insetBy(dx: -10, dy: -3).contains(pt)
    if inside || onCard {
      if collapsed {
        reveal()
        return
      }
      lastInside = t
      if entryTime == nil { entryTime = t }
      orderHeld = true
      if t - (entryTime ?? t) >= config.hoverDelay { setExpanded(true) }
    } else if orderHeld && t - lastInside > 0.22 {
      leaveDock()
    } else if config.autoHide && !collapsed && t - lastInside > 1.25 {
      tuck()
      return
    }
    if collapsed { return }
    let local = document.convert(window.convertPoint(fromScreen: pt), from: nil)
    let candidate =
      inside && document.visibleRect.contains(local)
      ? buttons.first { $0.isEnabled && $0.frame.contains(local) } : nil
    if let b = candidate {
      lastHover = t
      if pendingButton !== b {
        pendingButton = b
        candidateTime = t
        if hovered !== b { hidePreview() }
      }
      if hovered !== b && t - candidateTime >= config.hoverDelay && resizing?.isValid != true {
        showPreview(b)
      }
    } else if onCard {
      lastHover = t
    } else if t - lastHover > 0.2 {
      pendingButton = nil
      hidePreview()
    }
    if wide && t - ageUpdate >= 10 {
      ageUpdate = t
      for b in buttons { b.needsDisplay = true }
    }
    if motion && t - lastUpdate > 0.05 {
      lastUpdate = t
      for b in buttons where b.frame.intersects(document.visibleRect) {
        if b.session.phase == .idle && t - b.arrival > 2 && t - b.clockTime < 0.20 { continue }
        b.clockTime = t
        b.needsDisplay = true
      }
    }
  }
  func hidePreview() {
    hovered?.over = false
    hovered?.needsDisplay = true
    hovered = nil
    if preview.isVisible { preview.orderOut(nil) }
  }
  func showPreview(_ b: DockRobot) {
    if hovered !== b { hidePreview() }
    hovered = b
    b.over = true
    b.needsDisplay = true
    let view = NSHostingView(
      rootView: PeekCard(
        session: b.session, runningSince: model.dockOrder.runningSince(b.session),
        review: model.request(b.session) != nil,
        unread: b.unread,
        open: { [weak self, weak b] in
          guard let self, let b, self.hovered === b else { return }
          self.openSession(b)
        },
        mark: { [weak self, weak b] in
          guard let self, let b, self.hovered === b else { return }
          self.model.markRead(b.session)
        }))
    let box = window.convertToScreen(b.convert(b.bounds, to: nil))
    preview.contentView = view
    preview.setFrame(layout.beside(size: view.fittingSize, centerY: box.midY), display: true)
    preview.orderFrontRegardless()
  }
  @objc func openSession(_ b: DockRobot) {
    hidePreview()
    guard let target = model.sessions.first(where: { $0.id == b.session.id }) else { return }
    model.markRead(target)
    select?(target)
  }
  @objc func settings() {
    hidePreview()
    openSettings?()
  }
  @objc func searchClicked() { search() }
  @objc func refreshClicked() {
    hidePreview()
    model.refreshNow()
  }
  /// Opens the session search beside the dock, revealing a tucked dock first.
  func search() {
    if collapsed { reveal() }
    all()
  }
  @objc func all() {
    hidePreview()
    showMore?(layout.beside(size: CGSize(width: 510, height: 542), centerY: window.frame.midY))
  }
}
