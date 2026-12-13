#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="${1:-$PWD/build/WelcomeTest}"
mkdir -p "$out"
cache="${RELAY_CACHE:-$out/Cache}"
mkdir -p "$cache" "$out/Relay.app/Contents/MacOS"
app="$out/Relay.app"
swiftc -j 5 -swift-version 5 -D WELCOME_TEST -module-cache-path "$cache" -target "$(uname -m)-apple-macosx14.0" Sources/*.swift Tests/WelcomeCheck.swift -o "$app/Contents/MacOS/Relay"
cat >"$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Relay</string>
<key>CFBundleIdentifier</key><string>local.relay.welcomecheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
if [[ "${BUILD_ONLY:-0}" != 1 ]]; then
  "$app/Contents/MacOS/Relay" --smoke "$out"
fi
