# Audit progress

## Audit of 2026-10-01

- Branch `audit/2026-10-01`, baseline tag `pre-audit-2026-10-01` (797d552). Findings and statuses: `AUDIT-2026-10-01.md`.
- Done: baseline and read-only audit (20 findings: 2 critical, 1 high, 2 medium, the rest low or info).
- Fixed: DS-11, DS-12, DS-13, DS-14, DS-16, SEC-6, SEC-7, SEC-8, AP-9, LIC-3, QA-11, DOC-1: every finding that needs no decision.
- Deferred: PERF-1, PERF-2, AP-9 (reverted after the review), AP-11 (found by the review). Accepted: CI-6. Waiting for the owner: DS-15, SEC-9, ED-15, AP-10, LIC-4, RV-18.
- Final check: clean Debug and Release builds with 0 warnings, all package tests green, lint clean, performance in the baseline's band. Code review of the diff done; RV-11 to RV-20 handled (see the audit).
- Final check after the review fixes (2026-10-01): clean builds 0 warnings, 319 tests green, lint clean; UI tests run once the owner authenticated Automation Mode: two tests broken since 2026-09-30 fixed (QA-12), the rest pass, with a status-menu flake (CI-7); the owner's stored Copy Code Block shortcut is ⇧⌘C (AP-12). The branch's Release build is installed. Waiting for the owner: the decisions, the manual checklist (items 20–25), merge and push.
- The owner's decisions (2026-10-01) applied: DS-15, ED-15, AP-10, RV-18 fixed; SEC-9 and LIC-4 left; AP-12 is the owner's to record. The owner's report of UI bugs: UI-1 to UI-7 fixed (UI-4 not reproduced, asked about).
- The owner's screenshot (2026-10-01 evening): UI-4 reproduced (a SwiftUI loss of gradient text) and fixed; UI-8 (the font chooser handed the keyboard to the main shortcut's recorder) found and fixed; the owner's requests done (reset button beside every shortcut, pencil inside the notebook row, no checks in the places menu, the same hover lift in list and grid, the filter icon's fill). Checks: 323 package tests, 28 UI tests in one run, lint, headers, translations, 0 warnings. The owner allowed merge and push once every bug is fixed. Before the merge: UI-9 (the narrow gallery toolbar, the last known limit) and UI-10 (the empty state behind a search) fixed; 29 UI tests pass (three on a rerun after the status-menu timeout, CI-7).
- Merged into `main` and pushed (2026-10-01, the owner's permission). GitHub's CI turned out red since 2026-09-21 (missed by the audit): CI-8 (a package test waiting on the clock while other suites held the main actor) and CI-9 (UI tests typing on a Mac that capitalizes) fixed, and CI-7 (the status-menu timeout) fixed with them. Two full UI runs: 29 of 29. On the runner two more turned up and were fixed: CI-10 (the slide-in test measured the note, which scroll bars narrow there) and CI-11 (Xcode 26.6 crashed compiling the Intel slice of a generic hosting view). CI is green on `c56b605`, every step, for the first time since 2026-09-17.

## Audit of 2026-09-22

- Branch `audit/opus-5.5`, baseline tag `pre-audit-baseline`. Statuses live in `AUDIT-2026-09-22.md`.
- Done: all critical and high findings; medium ED-8, ED-4, ED-5, ED-6, ED-7, ED-9, DS-8, CP-3, CP-4, CP-5, CP-6, AP-1, AP-2, QA-5, CI-1. All medium findings are closed; low: DS-10, CP-7, CP-8, CP-9, CP-12, CP-13, CP-15, CP-16, W-1, W-2, SEC-4, SEC-5, AP-4, AP-5, AP-6, AP-8, ED-10, ED-11, ED-12, ED-14, QA-1, QA-2, QA-3, QA-4, QA-6, QA-8, QA-10, QA-7, QA-9, LIC-1, L10N-1, L10N-3, A11Y-1, A11Y-2, CI-2, CI-3, CI-4, CI-5.
- Final check done (2026-09-24). Owner's decisions received on 2026-09-26: SEC-1 (link policy), AP-3 (⌘Q hides while Leaf is inactive), AP-7 (shortcut rules), DS-9 (strict frontmatter, checked on a copy of the real notes), LIC-2 (prepare, do not rewrite history).
- Done 2026-09-26: SEC-1, AP-3, AP-7, DS-9 fixed; LIC-2 prepared; deferred items in the roadmap; checks green (0 warnings, 254 tests). Waiting for the owner: manual checklist, the history rewrite, merge and push.
- Done 2026-09-26, with the owner's permission: `audit/opus-5.5` merged into `main`; LIC-2 history rewrite force-pushed (72 messages changed, 228 of 249 commit ids, file trees identical, no session link left; backups `~/Leaf-backup-20260926.git` and `.bundle`); commit ids in this audit updated. Still open: the owner's manual checklist.
