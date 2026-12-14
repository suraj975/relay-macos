#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build/Cache
swiftc -module-cache-path build/Cache Sources/{Catalog,CodexQuestions,Live,Signals,Inbox,Robots,Reactions,DockLayout,Activity,SkillIndex,Shortcuts}.swift Tests/Check.swift -o build/check
build/check build "$@"
