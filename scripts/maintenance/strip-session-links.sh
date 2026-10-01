#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Removes Claude session links (audit LIC-2) and Claude co-author lines (audit LIC-4) from commit messages, in a NEW
# mirror clone, never in place.
#
#   scripts/maintenance/strip-session-links.sh SOURCE NEW_DIR
#
# SOURCE is the repository to read (a URL such as https://github.com/qarge/Leaf.git, or a local path); it is only
# cloned, never changed. NEW_DIR must not exist: the script makes a fresh mirror clone there and rewrites that.
# Only message lines exactly like
#   Claude-Session: https://claude.ai/code/session_<letters and digits>
#   Co-Authored-By: Claude <model name> <noreply@anthropic.com>
# are removed (and blank lines this leaves at the very end of a message). Files, trees, authors, dates and tag
# names stay as they are. At the end the script proves it: no such line is left, and every branch and tag points
# at the same file tree as before. Nothing is pushed.
#
# Needs git-filter-repo (MIT): brew install git-filter-repo
set -eu

if [ $# -ne 2 ]; then
    echo "usage: $0 SOURCE NEW_DIR   (SOURCE is only cloned; NEW_DIR must not exist)" >&2
    exit 2
fi
source_repo=$1
target=$2
if [ -e "$target" ]; then
    echo "$target already exists; give a new directory, so nothing that exists is rewritten" >&2
    exit 2
fi
if ! command -v git-filter-repo >/dev/null 2>&1; then
    echo "git-filter-repo is not installed (brew install git-filter-repo)" >&2
    exit 2
fi

line_pattern='^Claude-Session: https://claude\.ai/code/session_[A-Za-z0-9]+$'
coauthor_pattern='^Co-Authored-By: Claude[^<]*<noreply@anthropic\.com>$'
checks=$(mktemp -d)

# A real copy (--no-local makes no hard links into SOURCE), with every branch and tag as its own ref.
git clone --quiet --mirror --no-local "$source_repo" "$target"
cd "$target"

echo "== before"
total=$(git rev-list --all | wc -l | tr -d ' ')
with_links=$(git log --all --format=%H --extended-regexp --grep="$line_pattern" --grep="$coauthor_pattern" |
    sort -u | wc -l | tr -d ' ')
echo "commits: $total, with a session link or a Claude co-author line: $with_links"
git for-each-ref --format='%(refname)' refs/heads refs/tags | while read -r ref; do
    printf '%s %s\n' "$ref" "$(git rev-parse "$ref^{tree}")"
done | sort >"$checks/trees-before"
git for-each-ref --format='%(refname)' refs/tags | sort >"$checks/tags-before"

git filter-repo --quiet --message-callback '
import re
line = re.compile(
    rb"^(Claude-Session: https://claude\.ai/code/session_[A-Za-z0-9]+"
    rb"|Co-Authored-By: Claude[^<\n]*<noreply@anthropic\.com>)[ \t]*\r?(\n|$)",
    re.MULTILINE)
cleaned = line.sub(b"", message)
if cleaned != message:
    cleaned = cleaned.rstrip(b"\r\n") + b"\n"
return cleaned
'

echo "== after"
left=$(git log --all --format=%H --extended-regexp --grep="$line_pattern" --grep="$coauthor_pattern" | wc -l | tr -d ' ')
loose=$(git log --all --format=%H --grep='claude.ai/code/session' --grep='^Co-Authored-By: Claude' | wc -l | tr -d ' ')
rewritten=$(awk 'NR > 1 && $1 != $2' filter-repo/commit-map | wc -l | tr -d ' ')
echo "lines left: $left (any session link or Claude co-author line: $loose)"
echo "commit messages changed: $with_links; commit ids changed (they and every descendant): $rewritten of $total"
git for-each-ref --format='%(refname)' refs/heads refs/tags | while read -r ref; do
    printf '%s %s\n' "$ref" "$(git rev-parse "$ref^{tree}")"
done | sort >"$checks/trees-after"
git for-each-ref --format='%(refname)' refs/tags | sort >"$checks/tags-after"

status=0
if [ "$left" -ne 0 ] || [ "$loose" -ne 0 ]; then
    echo "FAIL: session links or co-author lines remain" >&2
    status=1
fi
if cmp -s "$checks/trees-before" "$checks/trees-after"; then
    echo "every branch and tag points at the same file tree as before: $(wc -l <"$checks/trees-after" | tr -d ' ') refs"
else
    echo "FAIL: a branch or tag now points at a different tree" >&2
    diff "$checks/trees-before" "$checks/trees-after" >&2 || true
    status=1
fi
if ! cmp -s "$checks/tags-before" "$checks/tags-after"; then
    echo "FAIL: the set of tags changed" >&2
    status=1
fi
cp filter-repo/commit-map "$checks/commit-map"
echo "old → new commit ids: $checks/commit-map"
echo "rewritten mirror: $(pwd) (not pushed)"
exit $status
