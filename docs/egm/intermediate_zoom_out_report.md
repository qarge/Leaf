# Goldfish Review Report — Stage 8 (Intermediate Zoom Out)

Status: resolved

**Resolution (2026-10-29, the owner: "Fix the Stage 8 findings, escalate my rules"):**

| # | Suggestion | What was done |
|---|---|---|
| 1 | PROPOSE FIX | "Notes for the cleanup" names its three passages; nothing else goes when phase 6 ends. `Font`'s place in `Look.swift` moved into CV-1.4, so CV-1.4 no longer depends on CV-1.5 |
| 2 | **ESCALATE (E4)** | Not changed: CV-7.6 is the owner's rule (below) |
| 3 | PROPOSE FIX | "Changes of behaviour" cut to one sentence: phase 5 marks them |
| 4 | PROPOSE FIX | CV-12.5 (C): a backup's name and a conflict copy's suffix stay the same in every language (`Backups.namePrefix`, ADR-0013, ADR-0005) |
| 5 | PROPOSE FIX | CV-5.7 (C) names the helpers: read and move keep theirs, writing and deleting share one `coordinated(writing:options:)`; the two writing helpers are the same code (checked) |
| 6 | PROPOSE FIX | CV-3.7 (C) keeps only the Boolean prefix; `Preferences.Key` reverted in CV-10.4 and CV-11.5 |
| 7 | PROPOSE FIX | CV-1.5's list of leftover types deleted |
| 8 | PROPOSE FIX | CV-3.1 renames `NoteSummary.encrypted` (a Boolean, checked); `encrypted` dropped from the Renames bullet |
| 9 | PROPOSE FIX | CV-13.6 (C): the reason is now "a test target cannot depend on another, and a support target is not worth it" |
| 10 | PROPOSE FIX | CV-12.4 (C): a `LocalizedStringKey` string gets its comment in `App/Localizable.xcstrings`. Checked with `swiftc -emit-localized-strings` and `xcstringstool sync`: a comment there survives a sync, and a `comment:` in code replaces it. No component takes two kinds of title |
| 11 | PROPOSE FIX | CV-6.5 (C): "a question goes through `presentAlert` too, which hands back the answer"; the details go to the doc comments |

**E4 decided (2026-10-29), applied:** (a). CV-7.7 wins: a button's work that assigns after an `await` picks its way by
CV-7.7 and checks before it assigns; the start/keep/cancel recipe is gone; writes are never cancelled. (b) was not
taken up: a button's work stays a method of the model.

**E4 (finding 2, as escalated).** CV-7.6, the owner's rule, has a view's button work run as a model method that
cancels the previous task. CV-7.7 (Claude's) says work that writes runs in order and is never cancelled, and three of
CV-7.6's four "Don't" sites write (Move Back, the daily backup, a new notebook). Until the owner decides, CV-7.7 wins for
writes, since data safety comes first. Two decisions:
- (a) Recommended: the view bullet says "a button's work that assigns after an `await` picks its way by CV-7.7 and
  checks before it assigns", and drops the start/keep/cancel recipe.
- (b) Also from Z5-10: does a one-off view task (SettingsView's two archive tasks) still need a model class? Recommended:
  no. A view `Task` that checks the value after its await is as safe and needs no new file.

**Target:** `docs/standards/CONVENTIONS.md` (lines 1-737, full file, after commit `20f53ba`)
**Reviewer lens:** `egm-zoom-out` (one new instance), against `zoom-out-standard.md`
**Context given:** `zoom_out_report.md`, `goldfish_review_report.md`, every file the target links to,
`App/GlassControls.swift`, `.swift-format`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding; nothing under `~/projects/wisp` was read.

**Verdict:** needs changes. The document still passes the context check. Most Stage 7 fixes keep it simple and use
patterns the code already has: CV-7.7's three cases, CV-7.8 back to `OSAllocatedUnfairLock`, CV-3.1's Codable keys, the
scoping of CV-11.1 and CV-11.2, and the Renames bullet.

**Severity count:** 0 Blocker · 5 Major · 6 Nit

**Where the findings come from:** nine of the eleven (1, 2, 3, 6-11) were added or made worse by the Stage 7 edits,
which Claude wrote. Two (4, 5) are Stage 5 findings that Stage 7 did not cover.

**Elephant check:** these claims hold:
- the cleanup-notes bullet's test catches lasting rules at lines 18, 286, 457 and 733-735;
- three link failures beep today (`SheetController+Links.swift:117`, `:134`, `:150`), and CV-6.3 turns them into alerts,
  which the behaviour list misses;
- two of CV-7.6's "Don't" sites are writes (`SettingsView.swift:323`, `BackupsView.swift:76`);
- moving the key constants touches 95 references in 15 files;
- `NoteStore.encrypted` is a private `Set<UUID>` (`NoteStore.swift:78`).

---

## Prioritized Findings (Blockers -> Major -> Nits)

### 1. The "Notes for the cleanup" bullet would delete rules that must last - Severity: Major
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 24a
* **Affected Scope:** lines 27-29; it catches lines 17-18, 285-287 (CV-5.5), 457 (CV-9.1), 733-735 (CV-15.1), and
  CV-1.5 (75-78), which CV-1.4 (68-69) and DESIGN_SYSTEM.md (8-9) depend on.
* **Discrepancy Description:** The test "a sentence that names a phase … goes when phase 6 ends" would remove "in the
  tests it is checked by reading" (CV-5.5), the lint check of public docs (CV-9.1) and most of CV-15.1. CV-1.5 is the only
  place that puts `Look` and `Font` in `Look.swift`. Without it, CV-1.4 would send the `Font` extension to a `Font+…` file.
* **Rationale & Recommendation:** Write the lasting sentences as they will read after the cleanup, with no phase in them;
  the schedule already lives in the cleanup plan. Move "`Look` and `Font` in `Look.swift`" into CV-1.4's exception. The
  bullet then covers only true one-offs: CV-5.3's "all 88", CV-7.4's "102 places", the note above §14's table.

### 2. CV-7.6's recipe for view tasks contradicts the new CV-7.7, and still forces a model class - Severity: Major
* **Reviewer Lens:** `zoom-out` · **Source:** Z5-10, made worse by Stage 7 edit 1
* **Affected Scope:** CV-7.6, the view bullet (lines 388-392) and its "Don't" (393-394), against CV-7.7's second bullet
  (401-403)
* **Discrepancy Description:** CV-7.6 has the model cancel the previous `Task` for every button's work. CV-7.7 now says
  work that writes runs in order and is never cancelled. Three of CV-7.6's four "Don't" sites write: Move Back
  (`SettingsView.swift:323`), the daily backup (`BackupsView.swift:76`) and the new notebook (`GalleryView.swift:1493`).
  So CV-7.6 asks for the pattern CV-7.7 forbids. SettingsView still has no model, so the recipe also forces a new class
  and file (CV-1.2) for two one-off tasks.
* **Rationale & Recommendation:** The view bullet says "work that assigns after an `await` picks its way by CV-7.7 and
  checks before it assigns", and drops the start/keep/cancel recipe. CV-7.6 is the owner's rule, so this change is the
  owner's to approve.

### 3. "Changes of behaviour" repeats phase 5's job and leaves changes out - Severity: Major
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 3
* **Affected Scope:** lines 22-26
* **Discrepancy Description:** Phase 5 already marks "anything visible or any change of behaviour"
  (`CLEANUP-2026-10-27.md:118`), so the bullet is a second, hand-kept index. It is also incomplete: under CV-6.3 with
  CV-6.1, the beeps for a failed link (`SheetController+Links.swift:117`, `:134`, `:150`) become alerts, and CV-6.3 is not
  listed; CV-7.6 and CV-14.7 also change outcomes. A reader or phase 5 may take the list as complete, and phase 6 promises
  no unmarked change.
* **Rationale & Recommendation:** Cut it to one sentence, "a backlog item that changes behaviour is marked (phase 5)",
  or delete it.

### 4. CV-12.5 would still rename backups and conflict copies by language - Severity: Major
* **Reviewer Lens:** `zoom-out` · **Source:** Z5-1 (not covered by Stage 7)
* **Affected Scope:** lines 623-626
* **Discrepancy Description:** Backups are found by the fixed `namePrefix` (`Backups.swift:41`); listing (:110) and the
  cleanup of leftovers (:169) depend on it. ADR-0013:24 fixes the backup folder's name, ADR-0005:24 the conflict copy's.
* **Rationale & Recommendation:** The bullet is (C). Exempt the names that code reads back or an ADR fixes; the rest
  already come from the caller, as `untitledPrefix:` does.

### 5. CV-5.7 asks for one function where most of it already exists - Severity: Major
* **Reviewer Lens:** `zoom-out` · **Source:** Z5-3 (not covered by Stage 7)
* **Affected Scope:** lines 295-297
* **Discrepancy Description:** Four of the "8 pairs" are already the bodies of helpers (`coordinatedMove`,
  `coordinatedWrite`, `NoteStore.swift:997`, `:1045`; `coordinated(reading:)`, `coordinated(writing:)`,
  `Backups.swift:253`, `:262`). Only the four `.forDeleting` sites are written by hand (`NoteStore.swift:119`, `:409`,
  `:502`, `:798`). One function for read, write, two-URL move and delete would need options and different argument counts.
* **Rationale & Recommendation:** One shared `coordinated(writing:options:)` in LeafCore, which the deletes call; read and
  move keep their own helpers. The rule is (C).

### 6. The CV-3.7 fix moves every key constant to rename four accessors - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 15
* **Affected Scope:** CV-3.7 (lines 202-206), CV-10.4 (511), CV-11.5 (557)
* **Discrepancy Description:** Four accessors break the rule (`opening`, `transparency`, `trashDaysKept`,
  `welcomeWasShown`). `Preferences.Key` rewrites 95 references in 15 files. A search for the key already finds the accessor,
  because the accessor's body reads the key.
* **Rationale & Recommendation:** Drop CV-3.7 (it is (C)), or keep only the Boolean-prefix part. Either way, revert
  `Preferences.Key` in CV-10.4 and CV-11.5.

### 7. CV-1.5's new list of leftover types contradicts other rules - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 7a
* **Affected Scope:** lines 76-78
* **Discrepancy Description:** `AnyTransition.menu` is sent to CV-1.4, but CV-11.10 and DS-2.15 make it
  `Look.Motion.menuIn`/`menuOut`. `ChoiceRow` would get its own file by CV-1.1, but DS-3.4's new `MenuRow` replaces it.
  `NoteColor` is Leaf's own type, so neither CV-1.1 (types) nor CV-1.4 (types Leaf does not own) places its extension.
* **Rationale & Recommendation:** Delete the list. The general rules and §3.1 cover these types, and a one-file migration
  list does not belong in a standing document.

### 8. The Renames bullet's `encrypted` points at two different identifiers - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 4
* **Affected Scope:** lines 31-33; CV-3.1 (132)
* **Discrepancy Description:** CLAUDE.md and ARCHITECTURE.md name `NoteStore.encrypted`, a private `Set<UUID>`
  (`NoteStore.swift:78`). CV-3.1 renames `NoteSummary.encrypted`, a Boolean. A phase-6 session following the bullet
  could rename the Set to `isEncrypted`.
* **Rationale & Recommendation:** Write `NoteSummary.encrypted` in CV-3.1's list, and drop `encrypted` from the Renames
  bullet's examples.

### 9. CV-13.6 gives a wrong reason for copying test helpers - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 10
* **Affected Scope:** lines 673-675
* **Discrepancy Description:** "SwiftPM test targets cannot share code" is too broad: a test target cannot depend on
  another test target, but it can depend on an ordinary target that holds shared helpers.
* **Rationale & Recommendation:** Keep one copy per module, the simpler choice at this size, and correct the reason:
  "a test target cannot depend on another, and a shared support target is not worth it for these few helpers".

### 10. CV-12.4 makes every component take two kinds of title - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 9
* **Affected Scope:** lines 613-615, against CV-3.2 (142)
* **Discrepancy Description:** "A component that takes words also takes `Text`" doubles each component's initializer,
  even where a one- or two-word title never comes. CV-3.2 says `LocalizedStringKey` *or* `Text`.
* **Rationale & Recommendation:** Pick one way to carry the translator's comment, not both on every component.

### 11. CV-6.5 now specifies one helper's API and one call site's duty - Severity: Nit
* **Reviewer Lens:** `zoom-out` · **Source:** Stage 7 edit 13
* **Affected Scope:** lines 328-330
* **Discrepancy Description:** The type `presentAlert`'s handler receives and the quit alert's call to
  `reply(toApplicationShouldTerminate:)` concern one function and one call site.
* **Rationale & Recommendation:** The rule needs only "a question goes through `presentAlert`, which hands back the
  answer". The details belong in the doc comments of `presentAlert` and the quit handler.

---

## Status of the first zoom-out report

| # | Finding | Status |
|---|---|---|
| Z5-1 | CV-12.5 backup and conflict-copy names | Still stands (4) |
| Z5-2 | Inventory repeated as a work list | Covered by Stage 7 (24a fixed, 24b contested); the fix caused 1 |
| Z5-3 | CV-5.7 rebuilds existing helpers | Still stands (5) |
| Z5-4 | CV-1.5 against CV-1.1 and CV-1.4 | 7a fixed, rest is escalation E3; the fix caused 1 and 7 |
| Z5-5 | Renames orphan identifiers in other documents | Resolved; small problem in 8 |
| Z5-6 | Shared test helper out of reach | Resolved; wrong reason in 9 |
| Z5-7 | "Only report" under `--strict` | 5a fixed, rest is escalation E2 |
| Z5-8 | DocC-fields rule written twice | Resolved |
| Z5-9 | CV-4.5 wrong reference | Resolved |
| Z5-10 | CV-7.6 forces a model class | Still stands, and worse (2) |
| Z5-11 | `Soft` prefix against the design system | Resolved |

Escalations E1-E3 from `goldfish_review_report.md` remain open and were not re-reported.
