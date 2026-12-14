import AppKit
import SwiftUI

struct SkillsView: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @State var skills = [Skill]()
  @State var loading = true
  @State var provider = ""
  @State var query = ""
  var shown: [Skill] {
    skills.filter {
      (provider.isEmpty || $0.provider == provider)
        && (query.isEmpty || $0.search.localizedCaseInsensitiveContains(query))
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("Skills").font(.title2.bold())
        Spacer()
        TextField("Filter skills", text: $query).textFieldStyle(.roundedBorder).frame(width: 220)
        Picker("", selection: $provider) {
          Text("All").tag("")
          Text("Claude Code").tag("Claude Code")
          Text("Codex").tag("Codex")
        }.labelsHidden().pickerStyle(.segmented).frame(width: 240)
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(18)
      Divider()
      if loading {
        ProgressView("Reading skills…").frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if shown.isEmpty {
        ContentUnavailableView(
          "No skills found", systemImage: "sparkles",
          description: Text("Skills live in ~/.claude/skills, ~/.codex/skills and project folders.")
        ).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(shown) { s in
          HStack(alignment: .top, spacing: 12) {
            Image(systemName: s.provider == "Codex" ? "hexagon.fill" : "sun.max.fill")
              .foregroundStyle(s.provider == "Codex" ? mint : Color(red: 1, green: 0.54, blue: 0.33))
            VStack(alignment: .leading, spacing: 3) {
              HStack {
                Text(s.name).font(.system(size: 13, weight: .semibold)).textSelection(.enabled)
                Text(s.origin).font(.caption).foregroundStyle(dim)
              }
              if !s.summary.isEmpty {
                Text(s.summary).font(.caption).foregroundStyle(dim).lineLimit(2)
              }
            }
            Spacer()
            Button {
              NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: s.path)])
            } label: {
              Image(systemName: "folder")
            }.buttonStyle(.plain).help("Show SKILL.md in Finder")
          }.padding(.vertical, 3)
        }
      }
      Divider()
      Text("\(shown.count) of \(skills.count) skills").font(.caption).foregroundStyle(dim)
        .padding(8)
    }.frame(minWidth: 720, minHeight: 520)
      .onAppear {
        let projects = Set(m.sessions.map(\.cwd))
        DispatchQueue.global(qos: .userInitiated).async {
          let found = SkillIndex.scan(projects: projects)
          DispatchQueue.main.async {
            skills = found
            loading = false
          }
        }
      }
  }
}
