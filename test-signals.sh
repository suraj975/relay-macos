#!/bin/bash
set -eu
cd "$(dirname "$0")"
./build.sh
out=build/SignalTest
mkdir -p "$out"
ditto build/Relay.app "$out/Relay.app"
plutil -replace CFBundleIdentifier -string local.relay.signalcheck "$out/Relay.app/Contents/Info.plist"
swiftc -swift-version 5 -D SIGNAL_TEST -module-cache-path build/Cache -target "$(uname -m)-apple-macosx14.0" Sources/*.swift Tests/SignalCheck.swift -o "$out/Relay.app/Contents/MacOS/Relay"
codesign --force --sign - "$out/Relay.app"
"$out/Relay.app/Contents/MacOS/Relay" --smoke "$PWD/$out"
