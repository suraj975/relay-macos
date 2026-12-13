---
name: install-relay-macos
description: Clone, build, install, verify or update the native Relay session monitor on an Apple Mac running macOS 14 or newer. Use when the user asks to set up Relay for Claude Code, Codex or terminals.
---

# Install Relay for macOS

Use the native repository at https://github.com/suraj975/relay-macos.git. The app uses Swift and AppKit. No npm, Homebrew, cloud account or signing service is needed.

1. Check `uname -s`, `sw_vers -productVersion` and `uname -m`. Continue only on Darwin with macOS product version 14 or newer (arm64 or x86_64). Check `xcrun --find swiftc` and `git --version`. If tools are missing, offer `xcode-select --install` and wait for the user to finish the Apple dialog. A current Xcode installation may be needed for older SDKs.
2. Use a user-selected checkout directory or a new folder in the working directory. If already inside this repository, reuse it. Otherwise run `git clone https://github.com/suraj975/relay-macos.git relay-macos` and enter `relay-macos`. Check the remote, working tree and commit with `git remote -v`, `git status --short` and `git rev-parse HEAD`. Keep local edits intact. Use `git pull --ff-only` only for an intended update to a clean checkout.
3. Check for Relay in `~/Applications` and `/Applications` and for a running copy with `pgrep -x Relay`. Avoid duplicate instances. An existing install may have hooks bound to its exact path. For updates, have the user finish any open approvals, quit Relay and preserve the previous bundle in a separate backup location before installing at the same path. Restore the backup if verification fails.
4. Review `install.sh` and `build.sh`. Run `./install.sh --no-launch` from the checkout. Default target is `$HOME/Applications/Relay.app`. To use another writable folder, set `RELAY_INSTALL_DIR` to an absolute directory and adjust the target below. Do not disable Gatekeeper or change system security settings.
5. Verify the installed bundle and launch it unless the user requested installation only.

```sh
app="$HOME/Applications/Relay.app"
codesign --verify --deep --strict "$app"
plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"
open "$app"
```

Check that the correct executable is running with `pgrep -x Relay` and `ps -p PID -o command=`. Report the version, destination, source revision and any launch failure. A successful ad hoc signature is a local integrity check, not Apple notarization.

Leave provider settings untouched during installation. Explain how to open Overview and use Control + Option + Space. If asked about approvals, point to Settings → Connections and explain that each connection writes a provider hook and backs up the original configuration. The user signs in directly through each provider and reviews permission prompts. Do not answer live requests or run the paid live-session tests as part of setup.

For build problems, use `./test.sh --fixtures-only` and [the guide](docs/guide.md). Avoid collecting or pasting private session contents in diagnostic reports.
