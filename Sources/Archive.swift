import AppKit

extension Model {
  /// Opens a new Terminal window in the session's folder and resumes it with
  /// the provider's own CLI. Works for archived sessions too: archiving only
  /// hides a session in the desktop apps, the transcript stays on disk.
  func resumeInTerminal(_ s: Session) {
    guard let cmd = s.resumeCommand else {
      notify("This session cannot be resumed in a terminal")
      return
    }
    let script = """
      tell application "Terminal"
        activate
        do script \(appleScriptString(cmd))
      end tell
      """
    queue.async {
      let ok = command("/usr/bin/osascript", ["-e", script], timeout: 30) != nil
      DispatchQueue.main.async {
        if !ok {
          self.copy(cmd)
          self.notify("Could not open Terminal. Resume command copied instead.")
        }
      }
    }
  }

  /// Unarchives a Codex session through `codex unarchive`, so Codex updates
  /// its own database and files. Relay never edits Codex data directly.
  func restore(_ s: Session) {
    guard s.provider == "Codex", s.archived, UUID(uuidString: s.key) != nil else { return }
    let alert = NSAlert()
    alert.messageText = "Restore “\(s.title)”?"
    alert.informativeText = "Relay will run “codex unarchive \(s.key)”. The session returns to Codex’s normal list."
    alert.addButton(withTitle: "Restore")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    queue.async {
      // A login, interactive shell picks up the user's PATH (npm, nvm, ~/.local/bin).
      let ok =
        command("/bin/zsh", ["-lic", "codex unarchive " + s.key], timeout: 30) != nil
      DispatchQueue.main.async {
        self.notify(ok ? "Restored in Codex" : "Codex could not restore this session")
        if ok { self.refresh(force: true) }
      }
    }
  }
}
