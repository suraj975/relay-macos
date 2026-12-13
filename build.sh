#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="${1:-build}"
mkdir -p "$out"
app="$out/Relay.app/Contents"
cache="${RELAY_CACHE:-$out/Cache}"
mkdir -p "$cache" "$app/MacOS" "$app/Resources"
cache="$(cd "$cache" && pwd -P)"
compile_relay() {
  swiftc -j 5 -swift-version 5 -module-cache-path "$cache" -target "$1-apple-macosx14.0" Sources/*.swift -o "$2"
}
if [[ "${RELAY_UNIVERSAL:-0}" == 1 ]]; then
  compile_relay arm64 "$out/Relay-arm64"
  compile_relay x86_64 "$out/Relay-x86_64"
  lipo -create "$out/Relay-arm64" "$out/Relay-x86_64" -output "$app/MacOS/Relay"
else
  compile_relay "$(uname -m)" "$app/MacOS/Relay"
fi
cp Assets/* "$app/Resources/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.relay.studio</string>
<key>CFBundleName</key><string>Relay</string>
<key>CFBundleExecutable</key><string>Relay</string>
<key>CFBundleIconFile</key><string>Relay.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>11</string>
<key>CFBundleShortVersionString</key><string>0.7.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Relay uses Automation to select the terminal tab you choose.</string>
</dict></plist>
PLIST
codesign --force --sign - "$out/Relay.app"
codesign --verify --strict "$out/Relay.app"
