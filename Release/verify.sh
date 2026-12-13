#!/bin/bash
set -euo pipefail
image="${1:?Supply a Relay DMG}"
kind="${2:?Specify local or public}"
[[ "$kind" == local || "$kind" == public ]] || exit 2
hdiutil verify "$image" -quiet
mnt=$(mktemp -d "${TMPDIR:-/tmp}/relay-test.XXXXXXXX")
mounted=0
cleanup() {
  if [[ "$mounted" == 1 ]]; then hdiutil detach -quiet "$mnt" || return 1; fi
  rmdir "$mnt"
}
trap cleanup EXIT
hdiutil attach "$image" -readonly -nobrowse -noautoopen -mountpoint "$mnt" -quiet
mounted=1
app="$mnt/Relay.app"
[[ "$(readlink "$mnt/Applications")" == /Applications ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.relay.studio ]]
[[ -f "$app/Contents/Resources/Relay.icns" ]]
lipo "$app/Contents/MacOS/Relay" -verify_arch arm64 x86_64
codesign --verify --deep --strict --all-architectures "$app"
if [[ "$kind" == public ]]; then
  codesign --verify --strict "$image"
  xcrun stapler validate "$image"
  xcrun stapler validate "$app"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
  spctl --assess --type execute --verbose=2 "$app"
else
  codesign -dv "$app" 2>&1 | grep 'Signature=adhoc'
fi
echo "Verified $kind disk image, both architectures, app signature and Applications link."
