#!/bin/bash
# Build locally and install a new copy without changing any provider configuration.
set -euo pipefail
cd "$(dirname "$0")"
launch=1
case "${1:-}" in
  --no-launch) launch=0 ;;
  "") ;;
  *) echo "Usage: ./install.sh [--no-launch]" >&2; exit 2 ;;
esac
if [[ "$(uname -s)" != Darwin ]] || (( $(sw_vers -productVersion | cut -d. -f1) < 14 )); then
  echo "Relay requires macOS 14 or later." >&2
  exit 1
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Install Apple's developer tools with xcode-select --install, then retry." >&2
  exit 1
fi
dest="${RELAY_INSTALL_DIR:-$HOME/Applications}"
[[ "$dest" = /* ]] || { echo "Choose an absolute install directory." >&2; exit 2; }
target="$dest/Relay.app"
if [[ -e "$target" || -L "$target" ]] || [[ -e /Applications/Relay.app && "$dest" == "$HOME/Applications" ]]; then
  echo "Relay already exists. Quit it and move the existing app to a backup location before updating." >&2
  exit 1
fi
mkdir -p "$dest" build
out=$(mktemp -d "$PWD/build/install.XXXXXXXX")
RELAY_CACHE="${RELAY_CACHE:-$PWD/build/Cache}" ./build.sh "$out"
staging=$(mktemp -d "$dest/.relay-stage.XXXXXXXX")
ditto "$out/Relay.app" "$staging/Relay.app"
codesign --verify --strict --deep "$staging/Relay.app"
mv -n "$staging/Relay.app" "$target"
rmdir "$staging"
codesign --verify --strict --deep "$target"
echo "Installed $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist") at $target"
if [[ "$launch" == 1 ]]; then open "$target"; fi
