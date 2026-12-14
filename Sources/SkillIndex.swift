import Foundation

/// A skill installed for Claude Code or Codex, read from its SKILL.md header.
struct Skill: Identifiable, Equatable {
  var name: String, summary: String, provider: String, origin: String, path: String
  var id: String { path }
  var search: String { [name, summary, provider, origin].joined(separator: " ") }
}

enum SkillIndex {
  /// Reads `name` and `description` from a SKILL.md YAML front matter block.
  static func header(_ text: String) -> (name: String, summary: String) {
    var name = "", summary = ""
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return ("", "") }
    for line in lines.dropFirst() {
      if line.trimmingCharacters(in: .whitespaces) == "---" { break }
      let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
      guard parts.count == 2 else { continue }
      var value = parts[1].trimmingCharacters(in: .whitespaces)
      if value.count >= 2, let f = value.first, f == "\"" || f == "'", value.last == f {
        value = String(value.dropFirst().dropLast())
      }
      switch parts[0].trimmingCharacters(in: .whitespaces) {
      case "name": name = value
      case "description": summary = value
      default: break
      }
    }
    return (name, summary)
  }

  /// Every `<dir>/*/SKILL.md` below one skills folder.
  static func folder(_ dir: URL, provider: String, origin: String, prefix: String = "") -> [Skill] {
    files(dir).compactMap { sub in
      let file = sub.appendingPathComponent("SKILL.md")
      guard let data = try? Data(contentsOf: file), data.count < 1_000_000 else { return nil }
      let h = header(String(decoding: data, as: UTF8.self))
      let name = first(h.name, sub.lastPathComponent)
      return Skill(
        name: prefix + name, summary: compact(h.summary), provider: provider, origin: origin,
        path: file.path)
    }
  }

  /// Skills from installed Claude Code plugins, named `plugin:skill`.
  static func plugins(_ root: URL) -> [Skill] {
    let manifest = root.appendingPathComponent("plugins/installed_plugins.json")
    guard let data = try? Data(contentsOf: manifest),
      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let plugins = obj["plugins"] as? [String: Any]
    else { return [] }
    var out = [Skill]()
    for (key, value) in plugins {
      guard let installs = value as? [[String: Any]],
        let path = installs.last?["installPath"] as? String, path.hasPrefix("/")
      else { continue }
      let plugin = String(key.split(separator: "@").first ?? Substring(key))
      out += folder(
        URL(fileURLWithPath: path).appendingPathComponent("skills"), provider: "Claude Code",
        origin: "Plugin " + plugin, prefix: plugin + ":")
    }
    return out
  }

  /// User, plugin, built-in and project skills for both providers.
  static func scan(projects: Set<String>, home: URL = home) -> [Skill] {
    let claude = home.appendingPathComponent(".claude"), codex = home.appendingPathComponent(".codex")
    var all =
      folder(claude.appendingPathComponent("skills"), provider: "Claude Code", origin: "User")
      + plugins(claude)
      + folder(codex.appendingPathComponent("skills"), provider: "Codex", origin: "User")
      + folder(
        codex.appendingPathComponent("skills/.system"), provider: "Codex", origin: "Built-in")
    for p in projects.sorted() where p.hasPrefix("/") && p != home.path {
      let dir = URL(fileURLWithPath: p), name = dir.lastPathComponent
      all += folder(
        dir.appendingPathComponent(".claude/skills"), provider: "Claude Code",
        origin: "Project " + name)
      all += folder(
        dir.appendingPathComponent(".codex/skills"), provider: "Codex", origin: "Project " + name)
    }
    var seen = Set<String>()
    return all.filter { seen.insert($0.path).inserted }.sorted {
      ($0.provider, $0.name.lowercased()) < ($1.provider, $1.name.lowercased())
    }
  }
}
