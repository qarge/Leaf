#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Builds Leaf (Release), puts it in /Applications and starts it:  scripts/install.sh
# A Leaf that is running (this one, or a Debug build from run.sh) is asked to quit first, which saves the open note.
# Nothing is ever killed: if Leaf is still running after 20 seconds (for example it is asking about a note it could
# not save), the script stops and leaves the installed app as it was.
set -eu
cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "XcodeGen is required: brew install xcodegen" >&2; exit 1; }
xcodegen generate --quiet
xcodebuild -scheme Leaf -configuration Release -destination "platform=macOS" -derivedDataPath build/Install \
    -quiet build
built="build/Install/Build/Products/Release/Leaf.app"
target="/Applications/Leaf.app"

running() { pgrep -x Leaf >/dev/null; }  # the process name exactly: -f would match any command line mentioning Leaf

# Each quit reaches one copy; a Debug build and the installed one can run side by side.
tries=0
while running; do
    [ $((tries % 10)) -eq 0 ] && osascript -e 'tell application id "io.github.qarge.Leaf" to quit' >/dev/null 2>&1 || true
    tries=$((tries + 1))
    if [ "$tries" -gt 40 ]; then
        echo "Leaf is still running (maybe it is asking something). Answer it, then run this again." >&2
        exit 1
    fi
    sleep 0.5
done

# The new copy is complete before the old one goes, so /Applications never holds half an app.
rm -rf "$target.new"
ditto "$built" "$target.new"
rm -rf "$target"
mv "$target.new" "$target"
open "$target"
echo "Leaf is installed in /Applications and running: the leaf icon in the menu bar, or Option-Space."
