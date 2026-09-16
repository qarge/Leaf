#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 <OWNER>
#
# Replaces the owner, contact and bundle ID placeholders in every tracked file.
#   scripts/set-owner.sh "Jane Doe" "jane@example.org" "org.janedoe"
# The patterns below use [E]-style classes so this script does not match (and rewrite) itself.
set -eu
if [ $# -ne 3 ]; then
    echo 'usage: scripts/set-owner.sh "Owner Name" "contact email or URL" "bundle.id.prefix"' >&2
    exit 2
fi
cd "$(dirname "$0")/.."
export LEAF_OWNER="$1" LEAF_CONTACT="$2" LEAF_BUNDLE_PREFIX="$3"
git grep -lzE '<OWN[E]R>|&lt;OWN[E]R&gt;|<CONTAC[T]>|&lt;CONTAC[T]&gt;|com\.exampl[e]' | xargs -0 perl -pi -e '
    s/<OWN[E]R>|&lt;OWN[E]R&gt;/$ENV{LEAF_OWNER}/g;
    s/<CONTAC[T]>|&lt;CONTAC[T]&gt;/$ENV{LEAF_CONTACT}/g;
    s/com\.exampl[e]/$ENV{LEAF_BUNDLE_PREFIX}/g;
'
echo "Placeholders replaced. Review with: git diff"
