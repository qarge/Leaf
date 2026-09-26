#!/bin/sh
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Copyright (c) 2026 qarge
#
# Points git at the hooks kept in scripts/git-hooks, so every clone gets the same checks. Run once per clone.
set -eu
cd "$(dirname "$0")/.."
git config core.hooksPath scripts/git-hooks
echo "git hooks: using scripts/git-hooks ($(ls scripts/git-hooks | tr '\n' ' '))"
