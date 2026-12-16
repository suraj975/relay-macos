# Relay • Mac preview 0.7.1

Relay requires macOS 14 or later. Drag **Relay.app** into **Applications**, eject the disk image, and open Relay from Applications. Disk images marked **LOCAL** are ad hoc builds for testing on the build Mac. See the [release guide](../RELEASE.md) for signing and notarization. No separate sign-in or server is required. The app reads the local Mac account’s sessions. Close the window to keep the dock and menu bar active. Quit with ⌘Q to stop scanning.

## First launch on a new Mac

![Welcome screen with sample connections](images/Welcome.png)

Relay needs no account. It discovers supported sessions that the current macOS user can access locally. Install and sign in to Claude Code or Codex using each tool’s own setup. If you already use them on this Mac, you do not need to sign in again in Relay. Local history can remain visible after sign-out. Relay does not sign in to providers, share credentials or sync conversations from another Mac.

The welcome screen checks local sessions automatically. Choose **Scan again** to refresh. Click **Connect approvals** for each tool you want to use or choose **Open Overview** to keep monitoring without approval routing. The button writes a permission hook to the tool’s default profile and backs up existing settings. **Hook saved** confirms a configuration entry exists. Reload the tool and review any trust prompt before relying on it. If you move Relay, choose **Reconnect** to update the path.

Existing users can open **Relay → Welcome to Relay…** at any time. Put Relay in its permanent location before connecting approvals. In Connections, enable each provider separately if you want Relay to handle supported permission requests. Session discovery works independently. Terminal automation may ask for permission the first time you jump to a tab.

## Find a session

| Shortcut | Result |
|---|---|
| Control + Option + Space | Open the floating switcher from any app. Type a project, title, terminal, session ID or provider. Use arrows and Return. |
| Control + Option + F | Search sessions beside the floating dock (also the magnifying glass at the top of the dock). |

Both global shortcuts can be changed under **Settings → Shortcuts**. A shortcut needs Control, Option or Command.
| ⌘1 | Minimal. This view also opens from the waveform in the menu bar. |
| ⌘2 | Professional. Inspect a session, double-click to open it or review the inbox. |
| ⌘3 | Enter Studio. Choose a tab at the top or use one of the next three shortcuts. |
| ⌥⌘1 | Studio Overview opens the project browser and live list. |
| ⌥⌘2 | Studio Rooms shows the animated workspace. |
| ⌥⌘3 | Studio Timeline shows changes in session status. |
| ⌘F | Search all sessions, including saved history. |
| ⌘R | Refresh metadata and rebuild the local index. |
| ⇧⌘D | Toggle the floating dock while Relay is active. |
| ⌘, | See connection counts, choose additional Claude configuration directories or manage approval routing. |

## Studio

Open Studio with ⌘3. The Studio menu next to the Relay mark switches back to Professional or Minimal. You can also select any view directly from the Mac View menu.

- **Overview** has a collapsible project sidebar. Select a folder to scope the session list or choose All projects. Search and status filters narrow the list. Expand Idle to see sleeping sessions. Projectless, empty, hidden-only and inaccessible folders stay out of Studio. Their sessions remain available in Professional and the dock.
- Select a row for the last 30 minutes of observed activity and its recent changes. Blank time is unobserved. Use the arrow for navigation or the info button to inspect the session. Right-click a project to open its room.
- **Needs you** remains visible across project filters. Use the request count to select another waiting session. A supported short command can be decided directly in the banner when its full input fits. Larger requests use Review request for the full input and working directory. Unrouted questions must be answered in the original app.
- **Rooms** opens the Shared Loft. Choose Pine Ridge, Harbor or Skyline in the room menu. Select Classic to return to the four-desk room with the activity sidebar. The last Studio tab, scene, lighting, weather, label visibility and animation setting are saved locally.
- **Auto** follows the Mac clock at 06:00 for morning, 12:00 for afternoon, 17:00 for sunset and 20:00 for night. It rechecks after waking. Pick a fixed light to override it. Clear, Rain and Snow are visual effects you choose independently. No location or weather service is used.
- The loft shows up to eight sessions per page with waiting sessions first. Idle sessions have their own paged lounge. When every session is idle, the sleeping robots take the main floor. Click a robot to open its destination, or its label to inspect it. In the lounge, click the card to inspect or its arrow to open. Routed requests open for explicit review. Focus hides the surrounding navigation. Pause or use macOS Reduce Motion to stop room animations. Session updates continue.
- **Timeline** shows observed changes while Relay runs, even with its window closed. Auto starts at one minute, widens to five, then thirty. Pick a fixed window for comparisons. Hover over a bar for observed times or click a row for details. Stripes mark waiting. Blank space means no observation. Sessions that leave Studio appear offline until they age out. Provider statuses can be estimates.
- Activity history stays in memory and resets on quit. Durations measure time since Relay first observed the current state. The timeline keeps a rolling 30 minutes, and recent activity lists up to 40 matching events from the latest 400. A sleep or scan gap longer than 12 seconds starts a new span. Stored provider history remains available with ⌘F.

## Floating dock

The dock starts on the right and works with all three modes and over other apps. Close or minimize the main window to keep it out of the way. Quitting Relay stops the dock.

Choose **Expand on hover** (default), **Always expanded** or **Compact only** in **Floating dock → Expansion**. **Hover delay** sets how long to pause before expanding or previewing, from 0 to 1.5 seconds (default 0.3). **Freeze order while hovering** is on by default. It keeps click targets in place while statuses change and restores request priority when the pointer leaves the dock and card.

A blue dot marks a recent **Finished** result you haven't opened through Relay. Hover to preview without clearing it. Open the result from Relay or choose **Mark as read** to clear the dot. Returning to work resets the marker for the next completion. Relay keeps up to 400 session IDs and completion timestamps locally. It can't tell whether you read the result directly in another app.

The timer measures how long Relay has observed the current run. The preview can show Codex tool activity, reported plan steps or a short excerpt of the final reply. Details depend on the provider. A progress bar appears only with known counts. These details can be visible during screen sharing. Screenshots below use fictional sessions and sample progress.

<p>
  <img src="images/Dock-expanded.png" width="280" alt="Expanded dock with a waiting session and unread results">
  <img src="images/Dock-live.png" width="280" alt="Live preview with reported steps and progress">
  <img src="images/Dock-result.png" width="280" alt="Finished preview with Mark as read">
</p>

- Choose **Settings → Floating dock → Robot style**. Labeled shows the project or session name below each robot. Compact keeps only the icons. Running sessions have a moving mint ring, and an amber question mark distinguishes Codex questions from approval alerts.
- Drag the six dots vertically. Cross the middle of a display to switch sides. Drag onto another display to move there. Double-click the dots to center vertically. Relay remembers the display, side and relative height between launches.
- Hover over a robot to see its project, status and available action. Click to open the session where supported. If the provider only supports copying an ID or a resume command, Relay shows details first. A routed permission request opens the inbox for your decision. Clicking a robot never approves the request.
- Robot colors identify the provider. Claude Code is orange, Codex is white, Terminal is slate, and other providers are blue. Each badge stays readable with motion turned off.
  - **Running** has mint audio bars and typing hands.
  - **Needs you** has an amber exclamation point and a waving hand.
  - **Idle** has a blue moon and sleeping eyes.
  - **Finished** has a purple check and raised arms.
  - **Failed** has a red cross and X-shaped eyes.
- Scroll through the dock when more than six sessions are available. The dock and quick switcher put pending approvals and questions first. New or updated work moves just below those requests. Finishing or becoming idle leaves a session in place. New requests scroll into view. The **All** dock and empty quick search include the last 30 minutes of completions. The button below the robots shows **? N** or **! N** while input is pending and **All** or **+N** otherwise. It opens the quick switcher. Type to search live and saved sessions.
- Click the gear or choose **Dock** in the main window. Choose the edge, display, size and animation preference. **All** includes live sessions and recent completions. **Active** includes running, waiting and failed sessions. **Alerts** shows waiting and failed sessions.
- Auto-hide leaves a slim tab. Hover there to reveal the dock. New sessions and newly waiting jobs briefly reveal it. Turn off **Show floating dock** to hide it completely. The **View** menu brings it back.

## Coverage

- **Claude Code** checks the session registry and linked Desktop records about every 400 ms, independently of history, terminals and Studio indexing. A current standing question or blocked answer box can make a Desktop session show **Needs you** even when its CLI process says idle. Click the robot to answer in Claude. Suggestions alone and ordinary question marks do not trigger an alert. This depends on Claude writing the relevant metadata. Process liveness is checked when accessible. The minute-by-minute history scan joins desktop metadata, CLI history and top-level project transcripts by ID. It skips subagent logs. Add a separate Claude config directory for another local profile. Claude Desktop uses its local conversation link. Whether the client selects the thread can depend on the installed build and session limits. For historical CLI sessions, copy the resume command, review it and run it in your preferred shell.
- **Herdr** matches foreground or shell PIDs to terminal addresses and rechecks them before requesting focus. The local Herdr CLI returns pane details that can include screen data. Relay uses PID fields only and does not save the screen. Its app needs to be open for navigation.
- **Other terminals** show foreground process names on local ttys. An idle shell and an active foreground process have different markers. Terminal and iTerm2 selection can require macOS Automation permission. Some IDEs support app-level focus only. Relay does not type answers into a terminal.
- **Codex** reads the local thread database in read-only mode, skipping internal subagents and batch exec records. It falls back to session index metadata. Running status is an estimate based on recent local events. Open uses the installed codex URL handler.
- **Antigravity** reads titles and folders from its saved local index. Opening brings up the app. Live updates require a provider that publishes events.
- Web-only conversations, Cowork, other machines, iPhone pairing and native Windows support are outside this Mac preview. Local provider file formats can change. Links and terminal selection depend on the host app.

## Codex questions

Relay checks structured Codex questions separately from command approvals. A multiple-choice or free-text request appears under **Needs you**. Hover over the dock robot for a preview or choose **Details** in Overview to read every field. Click the robot or **Answer in Codex** to open the original thread. Only Codex submits the answer.

An asynchronous question can stay open while work continues or the turn finishes. Relay clears it on a recorded reply, cancellation, failure, or new turn. If Codex closes a card without recording that event, use **Details → Hide alert**. This hides only that question in Relay. Only the most recent 100 hidden call IDs are stored in preferences. Questions and choices may be visible to anyone viewing your screen.

Detection depends on local Codex logs. Relay follows new entries about every 400 ms after discovery. It considers unarchived threads updated in the last six hours and starts with the last 4 MiB per file. Older prompts, unusually large records and unlogged dialogs can be missed. Ordinary chat text never triggers an alert by itself.

## Approval routing is optional

By default, a waiting session opens the original dialog. To review supported new prompts in Relay, choose **Connections → Connect approvals** for Claude Code or Codex. Review the confirmation first. Keep the app in its chosen location. Relay backs up the existing settings next to the original, preserves unrelated hooks, and inserts a PermissionRequest command in the default profile. Reload the provider and review any hook trust prompt. To undo, select **Remove hook** before moving or deleting Relay.

For Codex, Relay checks the reviewer for the exact turn before it creates a permission alert. **Approve for me** stays with Codex. If the reviewer cannot be confirmed, Relay immediately returns control to Codex without a decision. Manual requests can still be reviewed in Relay. Multiple-choice and free-text questions are tracked independently.

**Review request** opens the full input when a command cannot be shown safely in one row. Use **↗** on a pending approval to hand it back to the provider and open the original session where supported. The handoff neither approves nor denies the command. Once handed back, that request can no longer be answered from Relay. The provider decides whether to show a prompt.

Relay checks for local permission requests about every 200 ms. For supported Bash, Edit, Write or apply_patch inputs of up to 50 KB, the inbox displays the submitted tool input and working directory. Check the whole input. **Allow once** and **Deny** apply to a single request. No answer within 90 seconds, an unsupported request or an unavailable app returns control to the provider. Provider policies and other hooks still apply. Existing dialogs cannot be claimed retroactively.

The local file channel under ~/Library/Application Support/Relay/Requests is private to the current OS account. Requests may contain sensitive command arguments or code. This does not isolate processes running as the same user. Keep direct approval routing off for untrusted local processes. Relay stores no permanent decision log. Relay does not upload session data. Opening links hands off to the relevant application. The connector reads selected local history text to label sessions. Keep the screen private when sharing.

## Add an agent

Use **Connections → Open providers folder**. An agent or wrapper can write one UTF-8 JSON file per session, using a temporary file and atomic rename. No app rebuild is needed. Run this example from the Relay source folder with Python 3.

```sh
python3 Integrations/publish.py Builder job42 running --title "Build the dashboard"
python3 Integrations/publish.py Builder job42 waiting --title "Review the dashboard"
python3 Integrations/publish.py Builder job42 done --title "Dashboard ready"
python3 Integrations/publish.py Builder job42 remove
```

The directory is ~/Library/Application Support/Relay/Providers. Allow one scan interval between updates to see each change. Use a new ID for each independent task. Send a heartbeat before the TTL elapses. The helper automatically sets updatedAt to the current Unix time in seconds.

```json
{
  "provider": "Builder",
  "id": "job42",
  "title": "Build the dashboard",
  "cwd": "/path/to/project",
  "status": "running",
  "updatedAt": 1797150000,
  "ttl": 120,
  "url": "https://example.com/jobs/42"
}
```

Use running, idle, waiting, failed or done. TTL is clamped to 10–3600 seconds. Expired records go to History as Offline. The optional HTTPS URL opens only when chosen. Omit it for local-only tasks. Third-party entries are namespaced and cannot request inline permission grants. The app ignores malformed files and unsupported URL schemes. Only publish trusted titles, paths and links.


Custom providers can optionally include a short `activity` label, `steps` (completed step names), numeric `completed` and `total`, and a `result` summary with optional `filesChanged` and `testsPassed` counts. The card shows up to two completed steps. Keep sensitive data out of these fields.

## Build and verify

From this folder with Xcode command-line tools installed, run the following.

```sh
./build.sh
./test.sh
open build/Relay.app
```

Run ./test-questions.sh to check local Codex question fixtures, asynchronous delivery, dock priority, partial writes, a second prompt, dismissal and reply handling.

Run ./test-welcome.sh to verify the setup screen, upgrade behavior and connections using temporary files.

Run ./test-studio.sh to exercise Overview selection, idle folding, request visibility, all three views and Focus with labeled sample data in an isolated app. The test saves desktop and compact screenshots under build/StudioTest.

Run ./test-signals.sh to measure changes from simulated local Claude files to the floating dock while the slower catalog is unavailable. This test never answers a real question.

Run ./test-dock.sh to open an isolated sample app and exercise dock gestures, saved placement, request selection, previews, overflow and settings. The test saves sample screenshots under build/DockTest.

Tests use isolated approval and settings fixtures plus a read-only local catalog check. Passing --real to test.sh additionally requires real active Claude records and matches Herdr foreground IDs. No packages or network access are needed. See the [development plan](../PLAN.md).

## Repeat a live approval check

From the source directory, run `python3 Integrations/live_check.py claude` or `python3 Integrations/live_check.py codex`. Set `RELAY_APP` to the path of the installed app if it is outside Applications. This uses a real signed-in local CLI session and can count toward model usage. Claude runs with an ask rule scoped to this test. Codex uses the account's listed default model and manual review for this test session. Your regular session policies stay unchanged.

Open Relay with ⌘2 and select Inbox. Match the printed filename and review the full command before choosing **Allow once** or **Deny** within 90 seconds. The only requested command creates one empty temporary marker. The launcher checks the result, removes its temporary folder and lets you choose another test. An absent marker by itself cannot distinguish timeout from explicit denial. The test sessions can remain in the providers' histories.

For new regular sessions, only supported requests that reach a provider's PermissionRequest hook are eligible. Already permitted actions do not trigger Relay. An existing session may need to be reopened for changed settings or hook trust to apply. To disable routing, open Connections and choose Remove hook for the provider.
