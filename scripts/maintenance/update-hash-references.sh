#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# After a history rewrite, points commit hashes quoted in documents at the rewritten commits (audit LIC-2).
#
#   scripts/maintenance/update-hash-references.sh COMMIT_MAP FILE...
#
# COMMIT_MAP is git filter-repo's old → new map (strip-session-links.sh prints where it is). Every hash of 7 to 40
# hex digits in the files that is the start of an old commit id is replaced by the new id, cut to the same length.
# Anything that is not a known commit is left alone. The files are changed in place; review with git diff.
set -eu
if [ $# -lt 2 ]; then
    echo "usage: $0 COMMIT_MAP FILE..." >&2
    exit 2
fi
map=$1
shift
/usr/bin/python3 - "$map" "$@" <<'PY'
import re, sys
pairs = [line.split() for line in open(sys.argv[1]).read().splitlines()[1:] if line.strip()]
old_to_new = {old: new for old, new in pairs if old != new}
hex_word = re.compile(r"\b[0-9a-f]{7,40}\b")
for path in sys.argv[2:]:
    text = open(path, encoding="utf-8").read()
    changed = unknown = 0
    def swap(match):
        global changed, unknown
        short = match.group(0)
        hits = [old for old in old_to_new if old.startswith(short)]
        if len(hits) != 1:
            unknown += 1 if not hits else 0
            return short
        changed += 1
        return old_to_new[hits[0]][: len(short)]
    updated = hex_word.sub(swap, text)
    open(path, "w", encoding="utf-8").write(updated)
    print(f"{path}: {changed} hashes updated, {unknown} hex words left alone (not commits of the map)")
PY
