import Carbon
import Foundation

/// A global keyboard shortcut stored with Carbon key code and modifier mask,
/// plus the key's printable name captured when it was recorded.
struct HotKey: Codable, Equatable {
  var code: UInt32, mods: UInt32, key: String

  static let switcher = HotKey(
    code: UInt32(kVK_Space), mods: UInt32(controlKey | optionKey), key: "Space")
  static let dockSearch = HotKey(
    code: UInt32(kVK_ANSI_F), mods: UInt32(controlKey | optionKey), key: "F")

  /// Global shortcuts need at least one of Control, Option or Command so that
  /// plain typing in other apps is never captured.
  var valid: Bool { mods & UInt32(controlKey | optionKey | cmdKey) != 0 && !key.isEmpty }
  var display: String {
    var s = ""
    if mods & UInt32(controlKey) != 0 { s += "⌃ " }
    if mods & UInt32(optionKey) != 0 { s += "⌥ " }
    if mods & UInt32(shiftKey) != 0 { s += "⇧ " }
    if mods & UInt32(cmdKey) != 0 { s += "⌘ " }
    return s + key
  }
  /// Names for keys whose characters do not print well.
  static func name(code: UInt16, characters: String) -> String {
    switch Int(code) {
    case kVK_Space: return "Space"
    case kVK_Return: return "Return"
    case kVK_Tab: return "Tab"
    case kVK_Delete: return "Delete"
    case kVK_LeftArrow: return "←"
    case kVK_RightArrow: return "→"
    case kVK_UpArrow: return "↑"
    case kVK_DownArrow: return "↓"
    default:
      let c = characters.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      return c.count == 1 ? c : ""
    }
  }
}

enum ShortcutAction: UInt32, CaseIterable, Codable {
  case switcher = 1, dockSearch = 2
  var title: String {
    switch self {
    case .switcher: return "Open the switcher"
    case .dockSearch: return "Search from the dock"
    }
  }
  var fallback: HotKey { self == .switcher ? .switcher : .dockSearch }
}

struct HotKeys: Codable, Equatable {
  var switcher = HotKey.switcher, dockSearch = HotKey.dockSearch
  static let key = "shortcuts.v1"
  subscript(_ a: ShortcutAction) -> HotKey {
    get { a == .switcher ? switcher : dockSearch }
    set { if a == .switcher { switcher = newValue } else { dockSearch = newValue } }
  }
  /// Returns the action already using `hk`, other than `except`.
  func conflict(_ hk: HotKey, except: ShortcutAction) -> ShortcutAction? {
    ShortcutAction.allCases.first {
      $0 != except && self[$0].code == hk.code && self[$0].mods == hk.mods
    }
  }
  static func read(_ d: UserDefaults) -> HotKeys {
    guard let data = d.data(forKey: key), let v = try? JSONDecoder().decode(Self.self, from: data)
    else { return Self() }
    return v
  }
  func save(_ d: UserDefaults) {
    if let data = try? JSONEncoder().encode(self) { d.set(data, forKey: Self.key) }
  }
}
