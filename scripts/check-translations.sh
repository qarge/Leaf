#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Fails when a string in the app's catalog has no finished Russian translation (the UI ships in English and
# Russian). Plural variations count when every form is translated; strings marked "shouldTranslate": false are
# skipped.
set -eu
cd "$(dirname "$0")/.."
/usr/bin/python3 - App/Localizable.xcstrings <<'PY'
import json, sys

def translated(unit_or_variations):
    if "stringUnit" in unit_or_variations:
        return unit_or_variations["stringUnit"].get("state") == "translated"
    variations = unit_or_variations.get("variations", {})
    forms = [form for kind in variations.values() for form in kind.values()]
    return bool(forms) and all(translated(form) for form in forms)

catalog = json.load(open(sys.argv[1]))
missing = [
    key for key, entry in catalog["strings"].items()
    if entry.get("shouldTranslate", True) and not translated(entry.get("localizations", {}).get("ru", {}))
]
for key in missing:
    print(f"no Russian translation: {key!r}")
print(f"{len(catalog['strings'])} strings, {len(missing)} without Russian")
sys.exit(1 if missing else 0)
PY
