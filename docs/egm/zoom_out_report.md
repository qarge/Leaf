# Goldfish Review Report — Stage 5 (Initial Zoom Out)

**Target:** `docs/standards/CONVENTIONS.md` (lines 1-675, full file)
**Reviewer lens:** `egm-zoom-out` (one instance), against `zoom-out-standard.md`
**Context given:** every file the target links to, `App/GlassControls.swift`, `.swift-format`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding (phase 4 writes it); nothing under `~/projects/wisp` was read.

**Verdict:** needs changes. The document passes the context check: it says what it is for, why, and who chose the rules. It
mostly picks existing helpers and platform tools (`Mutex`, `ContinuousClock`, Swift Testing, `presentAlert`). The problems
are a backlog living inside the standard, one rule that would rebuild helpers that already exist, three contradictions, and
one product change that clashes with how backups are stored.

**Severity count:** 0 Blocker · 5 Major · 6 Nit

**Elephant check:** I checked these claims against the code, and they hold: the backup prefix (`Backups.swift:41`, `:110`,
`:169`), the existing coordinated helpers (`NoteStore.swift:987`, `:997`, `:1045`; `Backups.swift:253`, `:262`), the four
hand-written `.forDeleting` sites, `presentAlert`/`showInFinder` being `private`, and the missing `EditorTests/TestSupport.swift`.
The other claims have not been checked yet; that happens when the findings are resolved.

---

## Prioritized Findings (Blockers -> Major -> Nits)

### 1. CV-12.5 would rename backups by UI language, which breaks how backups are found - Severity: Major
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-12.5, the "LeafCore writes no words of its own" bullet (lines 569-572)
* **Discrepancy Description:** The bullet moves the names of new notebooks, import folders, conflict copies, pictures and
  backups out of LeafCore so the app can localize them. Backups are found by the fixed prefix `"Leaf Backup "`
  (`Backups.swift:41`), which `list`, `move`, `prune` and the leftover cleanup depend on. The code says the name is the same
  in every language on purpose (`Backups.swift:271`), and ADR-0013 fixes the format. ADR-0005 fixes the conflict-copy name
  the same way. If the prefix followed the UI language, backups made under the other language would drop out of the restore
  list, never be pruned, and their `.partial` leftovers would never be cleaned up.
* **Rationale & Recommendation:** The bullet already calls this a backlog item for the owner, so the behaviour change itself
  is flagged. What is missing is the exception: names that code reads back or an ADR fixes (backups, conflict copies)
  must stay fixed. The parts that could change (notebook, import and untitled names) already come from the caller through
  `untitledPrefix:`. Either take the bullet out of the standard and keep only the backlog item, or exempt names that code
  parses or an ADR fixes.

### 2. The standard repeats the inventory as a work list that will go stale - Severity: Major
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** The "Examples" bullet (lines 17-18); the per-site "Don't" and rename lists (for example lines 34-36,
  78-80, 107-109, 129-137, 162-168, 197-199, 235-238, 261-262, 311-312, 319-321, 358-359, 412-414, 450-452, 517-518,
  557-559, 599-601, 611-613, 620-622); §14 (lines 641-667); phase steps in CV-5.3 (line 251), CV-5.5 (line 259), CV-1.5,
  CV-15.1.
* **Discrepancy Description:** Much of the document copies the inventory's `file:line` references at `b63dfe8`. Phase 5's
  drift report already turns those into the backlog. Every line number goes stale once phase 6 starts, yet phase 7 makes
  this document permanent, and CLAUDE.md requires every session that edits Swift to read all 675 lines. Some "Do" examples
  describe the target state, not the code: CV-4.1's "Do" (line 196) says `presentAlert` and `showInFinder` are internal,
  but both are `private` today. §14's convention is its first sentence. The 20-row table after it plans phase 6 (where each
  helper goes and which copies it replaces), and its rows have no ids, although line 15 says every rule has a CV-n.m id.
* **Rationale & Recommendation:** Keep one short "don't" per rule that quotes the pattern, not a list of every site. Move
  the long lists, the §14 table (with ids) and the phase steps into the backlog and the cleanup plan.

### 3. CV-5.7 plans one coordination function where most of it already exists - Severity: Major
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-5.7 (lines 267-269)
* **Discrepancy Description:** The rule plans "one function" for "8 pairs". Most of those 8 already go through such a
  function: `NoteStore.coordinatedRead`, `coordinatedMove`, `coordinatedWrite` (`NoteStore.swift:987`, `:997`, `:1045`)
  and `Backups.coordinated(reading:)`, `coordinated(writing:)` (`Backups.swift:253`, `:262`) each run the block and rethrow
  whichever error came first. `coordinatedWrite` and `coordinated(writing:)` are the same code word for word. Only four
  `.forDeleting` sites are written out by hand (`NoteStore.swift:119`, `:409`, `:502`, `:798`).
* **Rationale & Recommendation:** One function covering read, write and the two-URL move would need options and different
  argument counts on the save path (storage invariant 2). The smaller step: one shared `coordinated(writing:options:)` in
  LeafCore, used by NoteStore and Backups, which the four deletes then call. Read and move keep their own helpers.

### 4. CV-1.5 contradicts CV-1.1 and CV-1.4 - Severity: Major
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-1.5 (lines 60-61) against CV-1.1 (lines 29-30) and CV-1.4 (lines 53-54)
* **Discrepancy Description:** CV-1.5 splits `GlassControls.swift` into one file per component of DESIGN_SYSTEM §3. That
  table puts several shared types into one file: `Menus.swift` (`MenuPanel`, `MenuRow`, `ChoiceMenu`, `ActionMenu`,
  `MenuEvents`), `ButtonStyles.swift` (`SoftButtonStyle`, `PressInStyle`) and `Dropdowns.swift`. It also puts the `Font`
  extension into `Look.swift`. This breaks CV-1.1 ("a type that another file uses has its own file") and CV-1.4 (an
  extension of a type Leaf does not own lives in `Type+Topic.swift`).
* **Rationale & Recommendation:** Choose one rule. The smaller choice: let CV-1.1 allow a component's small family of types
  in one file (fewer files, and it matches the design system's grouping). CV-1.5 is then a one-time migration that CV-1.1
  and the design system's table already cover, and can be deleted.

### 5. Renames would orphan safety rules that name identifiers in other documents - Severity: Major
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** The preamble (lines 11-14 "nothing here weakens them", line 19 "Changing a rule"), CV-3.1 (line 107),
  CV-3.3 (lines 129-135), CV-3.5 (lines 167-168), §14 (line 649)
* **Discrepancy Description:** CLAUDE.md says "use `sheetShown`, never `panel.isVisible`"; CV-3.1 renames it
  `isSheetShown`. CLAUDE.md says "is inside a folder" is `Backups.isInside`; §14 replaces it with `URL.isInside(_:)`.
  ARCHITECTURE.md names `GlassSegments`, `GlassIconButton`, `FontChooser`, `EncryptCard`, `imageWidth`, `focusMode` and
  `sheetShown` (13 places). CV-9.2 updates comments together with code, but nothing updates documents. A later session that
  searches CLAUDE.md for the new name finds nothing, so in practice the guard is lost.
* **Rationale & Recommendation:** Add one line under "Changing a rule": a rename updates every document that names the
  identifier (CLAUDE.md, ARCHITECTURE.md, ADRs) in the same commit. For `isInside`, also ask whether moving a working,
  documented helper is worth that churn.

### 6. "The one" shared test helper cannot reach EditorTests - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-13.4 (lines 595-601), CV-13.5 (lines 603-613), CV-13.6 (lines 615-622)
* **Discrepancy Description:** `EditorTests` has no `TestSupport.swift`. `TemporaryFolder` and `eventually` live in
  `Tests/LeafCoreTests/TestSupport.swift`, `SeededGenerator` in `Tests/MarkdownEngineTests/TestSupport.swift`, and
  `Package.swift` gives `EditorTests` no dependency on another test target. So "the one seeded generator" (replacing
  `SplitMix`), `TemporaryFolder` for FontTests/ImageTests/ExportTests and `eventually` for ImageTests are out of its reach.
  The UI tests' red PNG cannot share code either.
* **Rationale & Recommendation:** Say which approach applies. The smaller one is a copy per test module, which "the
  module's TestSupport.swift" already implies; reword "the one" to match. The other option is a new shared test-support
  target.

### 7. "Report only" lint rules cannot coexist with `--strict` lint - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-15.1 (lines 671-673), CV-5.5 (line 259), CV-9.1 (line 410)
* **Discrepancy Description:** CI lints with `--strict`, and a hook stops a turn from ending while lint fails. Once phase 4
  turns these three rules on in `.swift-format`, they fail CI and every Claude turn that edits Swift, so "only report" is
  impossible without a second, non-strict lint run or per-rule severity. Separately, the reviewer believes swift-format
  skips files that import XCTest for `NeverForceUnwrap` and `NeverUseForceTry`. If so, CV-5.5's "in the tests" stays a
  reading rule for UITests. This needs checking against the installed version and against `import Testing`.
* **Rationale & Recommendation:** State how a rule is reported without failing the strict lint, or drop "only report".

### 8. The DocC-fields rule is written twice - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-5.6 (lines 264-265) and CV-9.6 (line 442)
* **Discrepancy Description:** Both say to use DocC fields only when the summary does not already say it.
* **Rationale & Recommendation:** Keep CV-9.6 and fold CV-5.6's "not 'Returns whether…' in prose" into it.

### 9. CV-4.5 cites the wrong rule - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-4.5 (lines 215-216)
* **Discrepancy Description:** It points to CV-13.7 (Checks). The helpers-and-fixtures rule is CV-13.6, and CV-4.5
  repeats it.
* **Rationale & Recommendation:** Replace the text with one reference to CV-13.6.

### 10. CV-7.6 forces a model class for one-off button tasks - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-7.6, the view bullet (lines 354-357)
* **Discrepancy Description:** "A button's work is a method of the model" forces a new model class and file (CV-1.2) for
  SettingsView's two archive tasks (`App/SettingsView.swift:273-276`, `:322-325`). SettingsView has no settings model, only
  `ImportModel`.
* **Rationale & Recommendation:** For a one-off, a view `Task` that checks the value after its await is just as safe and
  needs no extra class. Allow it, or say why a model is still worth it.

### 11. The `Soft` prefix rule disagrees with the design system - Severity: Nit
* **Reviewer Lens:** `zoom-out`
* **Affected Scope:** CV-3.3 (lines 134-135)
* **Discrepancy Description:** "Soft UI controls start with `Soft`", but DESIGN_SYSTEM.md §3.1 keeps `NumberField` and
  `TextArea` without the prefix while the new `SoftField` has it. All three are soft inset fields.
* **Rationale & Recommendation:** List `NumberField` and `TextArea` as exceptions, or rename them in the design system.

---

## Coverage note from the reviewer

The reviewer read the persona, the standard, the target, both context files and every linked document (CLAUDE.md,
ARCHITECTURE.md, DESIGN_SYSTEM.md, the cleanup plan, the inventory). The target names dozens of Swift files by `file:line`.
The reviewer read only the ones these findings depend on, not all of them in full.
