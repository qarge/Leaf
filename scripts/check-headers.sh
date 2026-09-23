#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Fails when a source file lacks the license header (docs/adr/0010-licensing.md).
# With --release it also fails while owner, contact or bundle ID placeholders remain (see set-owner.sh).
set -eu
cd "$(dirname "$0")/.."
status=0
for file in $(git ls-files '*.swift' '*.yml' '*.yaml' '*.sh' '.gitignore'); do
    if ! head -n 4 "$file" | grep -q 'SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0'; then
        echo "missing license header: $file"
        status=1
    fi
done
# Lines marked "leaf:old-bundle-id" name the placeholder domain on purpose, to carry old settings over.
if [ "${1:-}" = "--release" ] && git grep -nE '<OWN[E]R>|&lt;OWN[E]R&gt;|<CONTAC[T]>|&lt;CONTAC[T]&gt;|com\.exampl[e]' \
    | grep -v 'leaf:old-bundle-id'; then
    echo "placeholders remain: run scripts/set-owner.sh before releasing"
    status=1
fi
exit $status
