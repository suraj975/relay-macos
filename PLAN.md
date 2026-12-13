# Relay for macOS

## Goal and scope
Bring every discoverable local Claude Code session into one native switcher, including desktop conversations, terminal sessions and resumable project transcripts. Show separate states for waiting, running, idle, saved and disconnected. Reuse the Mac's existing accounts. No hosted service, login form, screen control or stored credentials.

## Implementation sequence and checks

1. **Local catalog.** Join Claude’s per-process registry to desktop metadata and top-level project transcripts by session ID. Verify process identity, keep distinct sessions sharing a folder and retain saved history separately. Include alternate configuration roots. Compare the result to independent filesystem counts.
2. **Navigation.** Route desktop IDs to Claude links, Herdr terminals by foreground PID, Codex to thread links and terminal tabs by tty where supported. Validate destinations again at click time. Offer a copyable CLI resume command for history. Never paste into a terminal or submit a prompt.
3. **One model, three modes.** Minimal offers a menu bar and keyboard switcher. Professional provides search, project context, activity, history and an inbox. Studio offers project grids, animated four-desk rooms with an expanded view, and an in-memory timeline of observed status changes. Verify same-name projects, missing observations, retention, and both wide and compact layouts. Preserve selection by stable ID as statuses change.
4. **Integrations.** Read Codex thread metadata and recent lifecycle events, Antigravity's local index, and foreground processes on terminals. Accept new providers as per-session JSON files. Test expiry, malformed input and duplicate identifiers. Keep file input separate from executable actions.
5. **Decisions.** Start in observation mode. Waiting dialogs open at their source. Offer an explicit, reversible local permission hook for supported new Claude Code and Codex requests. Display the full action and folder, bind one decision to one outstanding request, expire it, fall back to native handling and never send keystrokes. Test with synthetic requests without changing real permissions.
6. **Floating dock.** Keep an independent panel on the selected display. Snap to either side, constrain vertical movement to the usable area, retain settings and mirror live updates without a second catalog scan. Test both edges, click routing, filtering, overflow, auto-hide and window closure.
7. **Release gate.** Compile and sign a local app, run fixtures, verify real local coverage, launch on the Mac, verify all three views, report any limits. Keep existing provider settings intact by default.

## Next milestones
- Validate interactive approvals with a user-selected test project after enabling a connector. Expand per-tool rendering and notification preferences. Evaluate direct selection for unsupported IDEs via their extension APIs.
- Pair a phone only after designing device enrollment, authenticated encrypted transport, revocation, lock-screen redaction and replay protection. Keep the Mac authoritative and require an unlocked review. No remote execution in this release.
- For Windows or a remote machine, run a local collector there and reuse the event contract. Treat web-only Claude chats, Cowork, and third-party agent histories as separate sources requiring supported access. No cookie scraping.
- Later experiments include conflict warnings, opt-in usage summaries and more Studio animations. Avoid inferring a permission request or a failed job from elapsed time alone.
