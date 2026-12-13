#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
kind="${1:-local}"
dest="${2:-$PWD/dist}"
profile="${RELAY_NOTARY_PROFILE:-Relay}"
case "$kind" in
  local) suffix="-LOCAL" ;;
  public)
    suffix=""
    identity="${RELAY_SIGN_ID:-}"
    if [[ ! "$identity" =~ ^[A-Fa-f0-9]{40}$ ]] ||
      ! security find-identity -v -p codesigning | grep -iF "$identity" | grep -q '"Developer ID Application:'; then
      echo "Set RELAY_SIGN_ID to the SHA-1 fingerprint of an installed Developer ID Application identity." >&2
      exit 1
    fi
    xcrun notarytool history --keychain-profile "$profile" >/dev/null
    ;;
  *) echo "Usage: ./release.sh local|public [output-directory]" >&2; exit 2 ;;
esac
mkdir -p "$dest"
work=$(mktemp -d "${RELAY_WORK:-${TMPDIR:-/tmp}}/relay-release.XXXXXXXX")
echo "Staging in $work"
app="$work/Relay.app"
if [[ "$kind" == local && -n "${RELAY_LOCAL_BUILD:-}" ]]; then
  ditto "$RELAY_LOCAL_BUILD" "$app"
else
  RELAY_UNIVERSAL=1 ./build.sh "$work"
fi
lipo "$app/Contents/MacOS/Relay" -verify_arch arm64 x86_64
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
name="Relay-$version-universal$suffix.dmg"
image="$work/$name"
notarize() {
  local artifact="$1" result="$2" id status
  xcrun notarytool submit "$artifact" --keychain-profile "$profile" --wait --output-format json > "$result"
  id=$(plutil -extract id raw "$result")
  status=$(plutil -extract status raw "$result")
  echo "Apple submission $id returned $status"
  xcrun notarytool log "$id" --keychain-profile "$profile" "$result.log"
  cat "$result.log"
  [[ "$status" == Accepted ]] || exit 1
}
if [[ "$kind" == public ]]; then
  codesign --force --options runtime --timestamp --entitlements Release/Relay.entitlements --sign "$identity" "$app"
  codesign --verify --deep --strict --all-architectures "$app"
  ditto -c -k --keepParent "$app" "$work/Relay.zip"
  notarize "$work/Relay.zip" "$work/app.json"
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
else
  echo "LOCAL TEST ONLY. This image has no Apple notarization."
  codesign --force --options runtime --entitlements Release/Relay.entitlements --sign - "$app"
fi
mkdir "$work/Install"
ditto "$app" "$work/Install/Relay.app"
ln -s /Applications "$work/Install/Applications"
if [[ "$kind" == local ]]; then
  printf '%s\n' 'Local test build only. No Apple notarization.' 'Drag Relay into Applications and launch it from there.' > "$work/Install/Local test only.txt"
fi
hdiutil create -fs HFS+ -format UDZO -volname "Relay Installer" -srcfolder "$work/Install" "$image"
if [[ "$kind" == public ]]; then
  codesign --timestamp --sign "$identity" "$image"
  notarize "$image" "$work/dmg.json"
  xcrun stapler staple "$image"
fi
Release/verify.sh "$image" "$kind"
(cd "$work" && shasum -a 256 "$name" > "$name.sha256")
cp "$image" "$image.sha256" "$dest/"
(cd "$dest" && shasum -a 256 -c "$name.sha256")
echo "$dest/$name"
