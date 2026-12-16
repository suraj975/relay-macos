# Relay for macOS

[![macOS build and tests](https://github.com/suraj975/relay-macos/actions/workflows/macos.yml/badge.svg)](https://github.com/suraj975/relay-macos/actions/workflows/macos.yml)

**See which coding session needs you, then jump straight back to it.** Relay brings Claude Code, Codex and local terminal activity into one native Mac app. It runs locally with the tools you already use, without a Relay account.

![Relay Studio Rooms showing fictional coding agents in a shared night-time workspace](docs/images/Rooms.png)

*All images use fictional sessions from Relay’s test fixtures.*

## Install on a Mac

Requires **macOS 14 Sonoma or later**, Apple silicon or Intel, and Xcode Command Line Tools with Swift. Run `xcode-select --install` if the tools are missing. Finish the Apple installer before continuing.

```sh
git clone https://github.com/suraj975/relay-macos.git
cd relay-macos
./install.sh
```

The script compiles the source on your Mac, verifies its local signature, installs **~/Applications/Relay.app** and opens it. No administrator access or package manager is required. Use `./install.sh --no-launch` to install without starting the app. This preview is distributed as source. A build signed locally for testing is not Apple-notarized.

### Have an AI agent install it

Give a coding agent with access to your Mac this prompt.

> Install Relay for macOS from https://github.com/suraj975/relay-macos using its SKILL.md. Verify the build, launch the app and leave approval routing off.

[Read the installation skill](SKILL.md) · [Detailed user guide](docs/guide.md) · [Build and release guide](RELEASE.md)

## First launch

<img align="right" src="docs/images/Dock.gif" alt="Animated dock with a question, failure and running sessions" width="76">

1. Open Claude Code or Codex and sign in there if needed. Relay detects supported local sessions automatically. You can also use Relay with just a terminal.
2. Choose **Open Overview**. Waiting sessions rise to the top. Click **↗** to open one in its original app where supported.
3. Drag the dotted grip to move the dock up, down or across displays. Hover for details. Choose **Settings → Floating dock** to adjust labels, filters, animation and auto-hide.
4. Press **Control + Option + Space** from any app to search sessions, or click the magnifying glass at the top of the dock (**Control + Option + F**). Change either shortcut under **Settings → Shortcuts**. Close the window to keep Relay running or press **⌘Q** to quit.

**Window focus.** Opening a session brings the provider forward on its existing display. Relay uses the registered app for Claude and Codex links and checks the pane identity before selecting it in Herdr. If a window stays minimized, use **Settings → Connections → Enable Accessibility** to let Relay restore and raise the selected window. Without this permission, Relay relies on the provider and the macOS reopen action. Relay leaves window positions unchanged.

**Optional approvals.** Use Settings → Connections to enable each provider separately. Relay backs up and edits the default provider’s hook configuration. Restart the provider and review any trust prompts. Only eligible manual requests appear in Relay. Codex’s automatic reviewer remains in control of automatic requests. Use **↗** to return a request without deciding, or **Allow once** or **Deny** after reviewing the full input. Unanswered requests return to the provider after 90 seconds. Answer questions in the original app.

<br clear="right">

## Expandable dock

Hover over the dock to see live activity. A blue dot marks unread results. Open a preview to jump to the session or mark a result as read. Adjust expansion, hover delay and ordering in **Settings → Floating dock**. [See the dock guide](docs/guide.md#floating-dock).

<p>
  <img src="docs/images/Dock-expanded.png" width="280" alt="Expanded dock with a waiting session and unread results">
  <img src="docs/images/Dock-live.png" width="280" alt="Live preview with reported steps and progress">
  <img src="docs/images/Dock-result.png" width="280" alt="Finished preview with Mark as read">
</p>

## Studio

### Overview

Filter by project, compare activity and find sessions waiting for input. Idle work folds away automatically.

![Overview of fictional projects, grouped by status with an attention banner](docs/images/Overview.png)

### Timeline

Inspect up to 30 minutes of observed activity. Gaps indicate times when Relay was not observing the session.

![Timeline showing example session state changes over thirty minutes](docs/images/Timeline.png)

### More ways to work

| Shortcut | View |
| --- | --- |
| ⌘1 / ⌘2 / ⌘3 | Minimal, Professional or Studio |
| ⌥⌘1 / ⌥⌘2 / ⌥⌘3 | Overview, Rooms or Timeline |
| ⇧⌘D | Toggle the floating dock |
| ⌘F | Search history |
| ⌘, | Connections and dock settings |

## Privacy and limitations

Relay reads local session metadata, selected transcript entries and process information. It may display command arguments, project paths or questions on screen. Keep your screen private when sharing. Approval routing uses files in your macOS account and assumes you trust other processes running as that user. Relay sends no session data to a hosted service. Opening a link hands off to the provider.

Detection depends on local file formats and can miss some prompts. A session may remain in local history after sign-out. Terminal navigation can require Automation permission. Web-only sessions and sessions on other devices are outside this build. The native app targets Apple macOS. Intel hardware testing remains open.

## Update or remove

Quit Relay first. For an update, move the previous app to a backup location, run `git pull --ff-only` in this checkout, then run `./install.sh` again using the same destination. If the location changes, choose **Reconnect** for existing hooks.

Before uninstalling, select **Remove hook** for each connected provider under Settings → Connections. Quit Relay and move the app to the Trash. Your source tools and their session histories stay in place.

## Development

```sh
./build.sh
./test.sh --fixtures-only
./test-studio.sh
```

The last command opens a test window and renders example screenshots. The [guide](docs/guide.md) covers additional tests, real-provider checks and [adding your own agent](docs/guide.md#add-an-agent). GitHub Actions runs isolated tests and a temporary installation on macOS.
