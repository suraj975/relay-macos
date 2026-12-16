import AppKit
import SwiftUI

let mint = Color(red: 0.38, green: 0.95, blue: 0.77)
let amber = Color(red: 1, green: 0.73, blue: 0.32)
let bg = Color(red: 0.065, green: 0.083, blue: 0.117)
let dim = Color.white.opacity(0.62)
enum Mode: String, CaseIterable {
  case minimal = "Minimal"
  case pro = "Professional"
  case studio = "Studio"
}
enum Scope: String, CaseIterable {
  case live = "Live"
  case inbox = "Inbox"
  case past = "History"
  case all = "All"
  case archived = "Archived"
}
extension Phase {
  var color: Color {
    switch self {
    case .waiting: return amber
    case .running: return mint
    case .failed: return .red
    case .idle: return Color(red: 0.55, green: 0.75, blue: 1)
    case .done: return .green
    default: return dim
    }
  }
}
extension Session {
  var glyph: String {
    switch provider {
    case "Claude Code": return "sun.max.fill"
    case "Codex": return "hexagon.fill"
    case "Terminal": return "terminal.fill"
    case "Antigravity": return "triangle.fill"
    default: return "puzzlepiece.extension.fill"
    }
  }
  var tint: Color {
    switch provider {
    case "Claude Code": return Color(red: 1, green: 0.54, blue: 0.33)
    case "Codex": return mint
    case "Antigravity": return .blue
    default: return .white
    }
  }
  var action: String {
    if !pane.isEmpty { return "Jump to Herdr" }
    if !desktop.isEmpty { return "Open in Claude" }
    if provider == "Codex" { return "Open in Codex" }
    if !link.isEmpty { return "Open provider link" }
    if provider == "Claude Code" && pid == 0 { return "Copy resume command" }
    if !tty.isEmpty && ["Terminal", "iTerm", "iTerm2"].contains(host) { return "Jump to terminal" }
    return host.isEmpty && provider != "Antigravity" ? "Copy session ID" : "Show app"
  }
}
final class Model: ObservableObject {
  @Published var roomFocus = false
  @Published var studioTab =
    StudioTab(rawValue: UserDefaults.standard.string(forKey: "studioTab") ?? "") ?? .overview
  {
    didSet { UserDefaults.standard.set(studioTab.rawValue, forKey: "studioTab") }
  }
  @Published var activity = ActivityLog()
  private(set) var dockOrder = DockOrder()
  private(set) var receipts = DockReceipts(CommandLine.arguments.contains("--smoke") ? nil : .standard)
  func markRead(_ s: Session) {
    guard receipts.unread(s) else { return }
    objectWillChange.send()
    receipts.mark(s)
    onStatus?()
  }
  @Published var sessions = [Session]()
  @Published var requests = [Request]()
  @Published var warnings = [String]()
  @Published var mode = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .pro {
    didSet {
      if mode != .studio { roomFocus = false }
      UserDefaults.standard.set(mode.rawValue, forKey: "mode")
    }
  }
  @Published var query = ""
  @Published var provider = ""
  @Published var selection = ""
  @Published var message = ""
  @Published var scope = Scope.live
  let dockPrefs = DockPreferences()
  @Published var dockTab = false
  @Published var settings = false
  @Published var shortcutsTab = false
  @Published var skillsSheet = false
  @Published var welcome = false
  func finishWelcome() {
    FirstLaunch.finish(.standard)
    welcome = false
  }
  @Published var page = 0
  @Published var loading = true
  @Published var focus = 0
  @Published var arrived = [String: Double]()
  @Published var shortcut = true
  @Published var hotkeys = HotKeys.read(.standard) {
    didSet {
      guard hotkeys != oldValue else { return }
      hotkeys.save(.standard)
      onHotKeys?()
    }
  }
  var onHotKeys: (() -> Void)?
  /// True from a manual refresh until the full history has been re-read.
  @Published var refreshing = false
  /// Show helper agents that Codex threads spawn. Off by default.
  @Published var showSubagents = UserDefaults.standard.bool(forKey: "showCodexSubagents") {
    didSet {
      guard showSubagents != oldValue else { return }
      UserDefaults.standard.set(showSubagents, forKey: "showCodexSubagents")
      let on = showSubagents
      queue.async { [self] in catalog.showSubagents = on }
      refreshNow()
    }
  }
  /// Manual refresh: re-reads live sessions and the full history now instead
  /// of waiting for the next 60-second history pass.
  func refreshNow() {
    refreshing = true
    refresh(force: true)
  }
  var catalog = Catalog(), busy = false
  let liveQueue = DispatchQueue(label: "relay.live", qos: .userInitiated)
  let historyQueue = DispatchQueue(label: "relay.history", qos: .utility)
  let monitor = ClaudeMonitor()
  let codexMonitor = CodexQuestions()
  let questionQueue = DispatchQueue(label: "relay.questions", qos: .userInitiated)
  var codexSources = [CodexSource]()
  var pollingQuestions = false
  var pendingQuestions = [String: [CodexQuestion]]()
  private var hiddenCalls = UserDefaults.standard.stringArray(forKey: "hiddenQuestionIDs") ?? []
  func hideQuestion(_ q: CodexQuestion) {
    hiddenCalls = Array((hiddenCalls + [q.call]).suffix(100))
    UserDefaults.standard.set(hiddenCalls, forKey: "hiddenQuestionIDs")
    combine()
  }
  func pollQuestions() {
    guard !pollingQuestions else { return }
    pollingQuestions = true
    let sources = codexSources
    questionQueue.async { [self] in
      let pending = codexMonitor.scan(sources)
      DispatchQueue.main.async { [self] in
        pollingQuestions = false
        guard sources.map(\.url) == codexSources.map(\.url), pending != pendingQuestions else {
          return
        }
        pendingQuestions = pending
        combine()
      }
    }
  }
  var claude: [String: LiveClaude]?
  var polling = false, indexing = false
  var nextLive = 0.0, nextIndex = 0.0, nextScan = 0.0
  var timer: DispatchSourceTimer?
  #if SIGNAL_TEST
    var rootsForTesting: [URL]?
  #endif

  var onStatus: (() -> Void)?
  var lastBeat = 0.0
  let queue = DispatchQueue(label: "relay.scan", qos: .utility)
  var live: [Session] { sessions.filter(\.live) }
  func request(_ s: Session) -> Request? {
    requests.first { $0.provider == s.provider && $0.session == s.key }
  }
  var waiting: [Session] { sessions.filter { $0.phase == .waiting || request($0) != nil } }
  var shown: [Session] {
    var items = [Session]()
    switch scope {
    case .live: items = live
    case .inbox: items = waiting
    case .past: items = sessions.filter { !$0.live }
    case .all: items = sessions
    case .archived: items = sessions.filter(\.archived)
    }
    return items.filter {
      (provider.isEmpty || $0.provider == provider)
        && (query.isEmpty || $0.search.localizedCaseInsensitiveContains(query))
    }
  }
  var selected: Session? {
    let list = shown
    return list.first(where: { $0.id == selection }) ?? list.first
  }
  var providers: [String] { Array(Set(sessions.map(\.provider))).sorted() }
  var studioFolders = Set<String>()
  // A folder on a sleeping volume or awaiting macOS permission must not
  // block the dock, approval routing, or unrelated Studio projects.
  let folderQueue: OperationQueue = {
    let q = OperationQueue()
    q.name = "relay.project-folders"
    q.maxConcurrentOperationCount = 4
    q.qualityOfService = .utility
    return q
  }()
  var candidates = Set<String>(), checking = Set<String>()
  var folderChecked = [String: Double]()
  var foldersChanged = false
  func validateFolders(_ paths: Set<String>, force: Bool) {
    candidates = paths
    studioFolders.formIntersection(paths)
    folderChecked = folderChecked.filter { paths.contains($0.key) }
    let now = ProcessInfo.processInfo.systemUptime
    for folder in paths {
      if !force, let last = folderChecked[folder], now - last < 6 { continue }
      guard checking.insert(folder).inserted else { continue }
      folderQueue.addOperation { [weak self] in
        let visible = Catalog.populated(folder)
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          self.checking.remove(folder)
          guard self.candidates.contains(folder) else { return }
          self.folderChecked[folder] = ProcessInfo.processInfo.systemUptime
          if visible != self.studioFolders.contains(folder) {
            if visible {
              self.studioFolders.insert(folder)
            } else {
              self.studioFolders.remove(folder)
            }
            self.foldersChanged = true
          }
        }
      }
    }
  }
  var normal = [Session]()
  func start() {
    try? fm.createDirectory(
      at: agents, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    do { try Inbox.prepare() } catch { notify(error.localizedDescription) }
    beginUpdates()
  }
  func beginUpdates() {
    let on = showSubagents
    queue.async { [self] in catalog.showSubagents = on }
    let clock = DispatchSource.makeTimerSource(queue: .main)
    clock.schedule(deadline: .now(), repeating: .milliseconds(200), leeway: .milliseconds(20))
    clock.setEventHandler { [weak self] in self?.tick() }
    timer = clock
    clock.resume()
  }
  func pollClaude() {
    guard !polling else { return }
    polling = true
    #if SIGNAL_TEST
      let roots = rootsForTesting ?? catalog.roots
    #else
      let roots = catalog.roots
    #endif
    liveQueue.async { [self] in
      let fresh = monitor.scan(roots)
      DispatchQueue.main.async { [self] in
        polling = false
        guard fresh != claude else { return }
        claude = fresh
        combine()
      }
    }
  }
  func indexHistory() {
    guard !indexing else { return }
    indexing = true
    historyQueue.async { [self] in
      let index = Catalog()
      index.history()
      queue.async { [self] in
        catalog.saved = index.saved
        catalog.warnings = index.warnings
        DispatchQueue.main.async { [self] in
          indexing = false
          nextIndex = ProcessInfo.processInfo.systemUptime + 60
          nextScan = 0
          if refreshing {
            refreshing = false
            notify("Sessions refreshed")
          }
        }
      }
    }
  }
  func tick() {
    let now = Date().timeIntervalSince1970
    if now - lastBeat >= 1.8 {
      if !fm.fileExists(atPath: Inbox.heartbeat.path) { try? Data().write(to: Inbox.heartbeat) }
      try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: Inbox.heartbeat.path)
      lastBeat = now
    }
    let r = Inbox.pending()
    if r != requests || foldersChanged {
      foldersChanged = false
      if r != requests { requests = r }
      combine()
    }
    let t = ProcessInfo.processInfo.systemUptime
    if t >= nextLive {
      nextLive = t + 0.32
      pollQuestions()
      pollClaude()
    }
    if t >= nextScan && !busy {
      nextScan = t + 2
      refresh()
    }
    if t >= nextIndex && !indexing { indexHistory() }
  }
  func refresh(force: Bool = false) {
    if force {
      pollClaude()
      indexHistory()
    }
    guard !busy else { return }
    busy = true
    queue.async { [self] in
      let snapshot = catalog.scan(force: force, includeHistory: false)
      DispatchQueue.main.async {
        self.busy = false
        self.validateFolders(snapshot.folderCandidates, force: force)
        self.normal = snapshot.sessions
        self.codexSources = snapshot.codexSources
        self.pollQuestions()
        if self.warnings != snapshot.warnings { self.warnings = snapshot.warnings }
        self.combine()
        self.loading = false
        if CommandLine.arguments.contains("--counts") {
          let counts = Dictionary(grouping: self.sessions, by: \.provider).mapValues {
            [$0.count, $0.filter(\.live).count]
          }
          print(
            counts, "mapped", self.live.filter { !$0.pane.isEmpty }.count, "issues",
            self.warnings.count, "shortcut", self.shortcut)
          NSApp.terminate(nil)
        }
      }
    }
  }
  func combine() {
    var list = claude.map { LiveClaude.overlay($0, on: normal) } ?? normal
    if !pendingQuestions.isEmpty {
      for i in list.indices {
        guard let pending = pendingQuestions[list[i].id] else { continue }
        let visible = pending.filter { !hiddenCalls.contains($0.call) }
        guard let q = visible.first else { continue }
        list[i].phase = .waiting
        list[i].questions = visible
        list[i].detail = q.summary
      }
      list.sort(by: Session.priority)
    }
    for r in requests.reversed() {
      let old = list.first { $0.provider == r.provider && $0.key == r.session }
      var s =
        old
        ?? Session(
          provider: r.provider, key: r.session, title: r.tool, cwd: r.folder,
          source: "Permission hook", phase: .waiting, time: r.expires - 90)
      list.removeAll { $0.id == s.id }
      s.phase = .waiting
      s.questions = []
      s.requestID = r.id
      s.detail = "Review " + r.tool
      list.insert(s, at: 0)
    }
    let studio = list.filter { studioFolders.contains($0.cwd) }
    var log = activity
    log.tracks = log.tracks.filter { studioFolders.contains($0.value.session.cwd) }
    log.sample(studio, at: Date().timeIntervalSince1970)
    activity = log
    guard list != sessions else {
      onStatus?()
      return
    }
    let prev = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0.phase) })
    let now = Date.timeIntervalSinceReferenceDate
    let oldQuestions = Dictionary(
      uniqueKeysWithValues: sessions.filter { $0.question != nil }.map {
        ($0.id, $0.questions.map(\.call))
      })
    let changes = list.filter {
      $0.live
        && (prev[$0.id] == nil || [.saved, .offline, .done].contains(prev[$0.id] ?? .offline)
          || (prev[$0.id] != $0.phase && $0.phase == .waiting)
          || ($0.question != nil && oldQuestions[$0.id] != $0.questions.map(\.call)))
    }
    if !loading, let s = changes.first {
      arrived = arrived.filter { now - $0.value < 2 }.merging(
        Dictionary(uniqueKeysWithValues: changes.map { ($0.id, now) })
      ) { _, new in new }

      notify((s.phase == .waiting ? "Needs you  ·  " : "New session  ·  ") + s.title)
      if s.phase == .waiting { NSApp.requestUserAttention(.informationalRequest) }
    }
    receipts.resetRunning(list)
    dockOrder.update(list)
    sessions = list
    onStatus?()
  }
  func notify(_ msg: String) {
    message = msg
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
      if self.message == msg { self.message = "" }
    }
  }
  func copy(_ value: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
    notify("Copied to clipboard")
  }
  func review(_ s: Session) {
    markRead(s)
    mode = .pro
    scope = request(s) != nil || s.phase == .waiting ? .inbox : .all
    provider = ""
    query = ""
    selection = s.id
  }
  // Release the blocking hook before switching apps so the provider can
  // display its own prompt. This path never issues an allow or deny.
  func openOriginal(_ s: Session, request: Request?) {
    if let request {
      guard self.request(s) == request, Inbox.handoff(request) else {
        notify("Request expired or already handled")
        tick()
        jump(s)
        return
      }
      tick()
    }
    jump(s)
  }
  func open(_ s: Session) {
    if request(s) != nil {
      review(s)
      return
    }
    jump(s)
  }
  func link(_ str: String) {
    guard let u = URL(string: str), NSWorkspace.shared.open(u) else {
      notify("No application could open the link")
      return
    }
  }
  private let windowFocus = WindowFocus()
  private let navigation = DispatchQueue(label: "relay.navigation", qos: .userInitiated)

  private func selectPane(_ s: Session, token: Int, attempts: Int = 0) {
    guard windowFocus.current == token else { return }
    navigation.async { [self] in
      guard let (shell, fg) = paneInfo(s.pane), [shell, fg].contains(s.pid) else {
        DispatchQueue.main.async {
          guard self.windowFocus.current == token else { return }
          self.notify("Pane changed. Refreshing…")
          self.refresh(force: true)
        }
        return
      }
      let ok = command(ha, ["do", "pane.focus", "--terminal", s.pane])
        .flatMap(json)?["ok"] as? Bool == true
      DispatchQueue.main.async {
        guard self.windowFocus.current == token else { return }
        let app = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.herdr.app").first
        if ok, let app {
          self.windowFocus.raise(app, title: s.title, token: token)
        } else if attempts > 0 {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.selectPane(s, token: token, attempts: attempts - 1)
          }
        } else {
          self.notify("Could not focus the Herdr pane. Try refreshing sessions.")
        }
      }
    }
  }

  func jump(_ s: Session) {
    markRead(s)
    let token = windowFocus.begin()
    if !s.pane.isEmpty {
      let id = "dev.herdr.app"
      if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty,
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
      {
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { app, _ in
          DispatchQueue.main.async {
            guard self.windowFocus.current == token else { return }
            guard app != nil else { self.notify("Unable to open Herdr"); return }
            self.selectPane(s, token: token, attempts: 3)
          }
        }
      } else {
        selectPane(s, token: token)
      }
    } else if s.desktop.hasPrefix("local_"), valid(s.desktop),
      let url = URL(string: "claude://claude.ai/epitaxy/" + s.desktop)
    {
      windowFocus.open(url, title: s.title, token: token) { self.notify("Could not open Claude") }
    } else if s.provider == "Codex", UUID(uuidString: s.key) != nil,
      let url = URL(string: "codex://threads/" + s.key)
    {
      windowFocus.open(url, title: s.title, token: token) { self.notify("Could not open Codex") }
    } else if !s.link.isEmpty {
      link(s.link)
    } else if s.provider == "Claude Code" && s.pid == 0, let cmd = s.resumeCommand {
      copy(cmd)
    } else if s.action == "Jump to terminal", valid(s.tty) {
      let script =
        s.host == "Terminal"
        ? """
        tell application "Terminal"
          repeat with w in windows
            repeat with t in tabs of w
              if tty of t is "/dev/\(s.tty)" then
                if miniaturized of w then set miniaturized of w to false
                set selected tab of w to t
                set index of w to 1
                activate
                return true
              end if
            end repeat
          end repeat
        end tell
        return false
        """
        : """
        tell application "iTerm2"
          repeat with w in windows
            repeat with t in tabs of w
              repeat with s in sessions of t
                if tty of s is "/dev/\(s.tty)" then
                  if miniaturized of w then set miniaturized of w to false
                  select w
                  select t
                  select s
                  activate
                  return true
                end if
              end repeat
            end repeat
          end repeat
        end tell
        return false
        """
      navigation.async {
        let match = Proc.list()[s.pid]?.tty == s.tty
        let d = match ? command("/usr/bin/osascript", ["-e", script], timeout: 30) : nil
        if d == nil || String(decoding: d!, as: UTF8.self).hasPrefix("false") {
          DispatchQueue.main.async {
            self.notify("Could not select \(s.tty). Check Automation permissions.")
          }
        }
      }
    } else if s.action == "Show app" {
      let host =
        s.provider == "Antigravity"
        ? "Antigravity"
        : (s.host.contains("Code") || s.host == "Electron" ? "Visual Studio Code" : s.host)
      if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == host })
      {
        windowFocus.raise(app, title: s.title, token: token)
      } else if host == "Antigravity" {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Antigravity.app"))
      } else {
        notify("No matching window. Terminal " + s.tty)
      }
    } else {
      copy(s.key)
    }
  }
}
