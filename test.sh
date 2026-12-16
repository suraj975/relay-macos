#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build/Cache
swiftc -module-cache-path build/Cache Sources/{Catalog,CodexQuestions,Live,Signals,Inbox,Robots,Reactions,DockActivity,DockLayout,Activity,SkillIndex,Shortcuts,WindowFocus}.swift Tests/Check.swift -o build/check
build/check build "$@"
