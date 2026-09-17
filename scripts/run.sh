#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 <OWNER>
#
# Builds Leaf (Debug) and launches it:  scripts/run.sh
# Leaf has no Dock icon and opens no window at launch. Look for the leaf icon in the menu bar,
# or press Shift-Command-Space to show the sheet.
set -eu
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "XcodeGen is required: brew install xcodegen" >&2; exit 1; }
xcodegen generate --quiet
xcodebuild -scheme Leaf -configuration Debug -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData \
    -quiet build
APP="build/DerivedData/Build/Products/Debug/Leaf.app"

# A copy that is already running would keep showing the old build. Quit it first (it saves before quitting).
if pgrep -f "Leaf.app/Contents/MacOS/Leaf" >/dev/null; then
    osascript -e 'tell application id "com.example.Leaf" to quit'
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -f "Leaf.app/Contents/MacOS/Leaf" >/dev/null || break
        sleep 0.5
    done
fi

open "$APP"
echo "Leaf is running: click the leaf icon in the menu bar or press Shift-Command-Space to show the sheet."
