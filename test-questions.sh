#!/bin/bash
set -eu
cd "$(dirname "$0")"
./build.sh
out=build/QuestionTest
mkdir -p "$out"
ditto build/Relay.app "$out/Relay.app"
plutil -replace CFBundleIdentifier -string local.relay.questioncheck "$out/Relay.app/Contents/Info.plist"
swiftc -j 5 -swift-version 5 -D QUESTION_TEST -module-cache-path build/Cache -target "$(uname -m)-apple-macosx14.0" Sources/*.swift Tests/QuestionCheck.swift -o "$out/Relay.app/Contents/MacOS/Relay"
codesign --force --sign - "$out/Relay.app"
"$out/Relay.app/Contents/MacOS/Relay" --smoke "$PWD/$out"
