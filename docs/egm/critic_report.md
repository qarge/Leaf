# Goldfish Review Report — Stage 7 (Critic Review)

**Target:** `docs/standards/CONVENTIONS.md` (lines 1-675, full file)
**Reviewer lenses:** `design` (D) and `structural` (S) against `feature-spec-standard.md`; `style` (Y) by its persona.
**Context given:** every file the target links to, `App/GlassControls.swift`, `.swift-format`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding; nothing under `~/projects/wisp` was read.

**Raw counts:** design 1 Blocker · 11 Major · 7 Nit; structural 0 · 7 · 5; style 0 · 16 · 12.
**After merging duplicates:** **1 Blocker · 28 Major · 17 Nit.** Where reviewers disagreed on severity, the higher one is
kept. The "Sources" line maps each item to the raw findings (D1 = design finding 1, Y-M3 = style Major 3, and so on) and
to the earlier reports (Z5 = `zoom_out_report.md`, C6 = `comprehension_report.md`).

**How the feature-spec standard fits:** all three reviewers agree that the problem, goals and non-goals are covered in
effect by lines 3-19 and the cleanup plan, and that the architecture parts barely apply to a conventions document. The
standard's Alternatives and Risks rules do apply (items 2 and 3).

**Elephant check:** marked **checked** below where I read the code and the claim holds; unmarked items have not been
checked yet.

---

## 🔴 Blocker

### 1. CV-7.7's single "one at a time" pattern would drop a link's text and undo audit CP-12 — **checked**
* **Sources:** D1
* **Affected Scope:** CV-7.7 (lines 361-363)
* **Discrepancy Description:** CV-7.7 sets one way to run work one at a time: cancel the running `Task` and check
  `Task.isCancelled`. It then lists as "Don't" two places that work differently on purpose:
  - `linkInProgress` (`SheetController+Links.swift:95-106`) runs each `leaf:` link or Shortcuts action *after* the ones
    before it. A link can carry text from another app (`.newNote(text)`). If a second link cancels the first while it
    waits, that text never gets in and nobody is told. That breaks CV-6.4 ("never silent") and the product promise that
    Leaf never loses text.
  - `galleryReloading`/`galleryReloadAgain` (`SheetController+Gallery.swift:161-174`) merge a burst of sync changes into
    one rerun after the running reload (audit CP-12). Cancelling instead starts a new folder scan per change, and the
    cancelled scan still runs to the end unless the scan checks for cancellation. During a steady burst the gallery may
    never finish a reload.
* **Rationale & Recommendation:** Split CV-7.7 into three named cases: **latest wins** (cancel the previous: Spotlight,
  outline stats, search); **every request finishes, in order** (a chain or one stream consumer: links, intents, anything
  that writes); **merge into one rerun after the running one** (reloads for outside changes). Take `linkInProgress` and the
  gallery flags off the "Don't" list.

---

## 🟡 Major

### 2. Rejected alternatives have no reasons, and the shared reason for (C) rules often does not hold
* **Sources:** D2, S1
* **Affected Scope:** lines 3-7; every **(C)** rule; e.g. CV-2.2 (82-83), CV-3.3 (134-135), CV-7.8 (365-367), CV-11.1 (482-484)
* **Discrepancy Description:** The standard fails a document that picks one path without documented reasons for rejecting
  the others. Each rule lists rejected variants ("Don't", the "Not" column), but most give no reason, and the inventory
  cannot supply them ("facts only, no proposals"). The (C) rules share one reason, "the Swift API Design Guidelines with
  the least change", which does not cover locks, timers, test notation or alert plumbing, and is sometimes not the least
  change: CV-7.8 picks `Mutex` (0 uses) over `OSAllocatedUnfairLock` (2 uses); the same applies to CV-7.3's timer row,
  CV-13.9, CV-11.8 and CV-5.7. Rules that do give a reason (CV-7.3, CV-11.6, CV-13.5, CV-3.5) show the pattern.
* **Rationale & Recommendation:** Phase 3 is when the owner reviews the (C) rules. Add one line to each (C) rule naming
  the rejected variants (with inventory counts) and the concrete reason; for the owner's rules, link the inventory
  subsection.

### 3. No risks section, and rules that change behaviour are not marked
* **Sources:** D3, S2
* **Affected Scope:** whole document; lines 17-19; the rules below
* **Discrepancy Description:** The cleanup plan says phase 6 changes no behaviour and phase 5 marks any change.
  DESIGN_SYSTEM has a "Visible changes" rule for this; CONVENTIONS flags only CV-12.5's file names. Unmarked changes:
  - CV-5.1/CV-5.3: failures the 88 `try?` swallow become throws, so new alerts and log lines appear;
  - CV-6.4: a dropped sticky-note change is now reported;
  - CV-6.5: alerts move from `beginSheetModal(for: panel)` to the `presentAlert` queue; the quit alert leaves its Task;
  - CV-7.3 timer row: the backup timer fires while a menu is open;
  - CV-11.6, CV-11.9: focus and closing timing changes;
  - CV-12.3, CV-12.5: new keys; "Esc", "Tab", "Return" become localized, so `check-translations.sh` fails until translated;
  - CV-10.4: Welcome takes Settings' defaults; where they differ today, new users get other defaults;
  - CV-8.4: a log field becomes private.
* **Rationale & Recommendation:** Add a marker such as **(B)** on each rule that changes behaviour, so phase 5 marks its
  backlog items, and a short risks section covering renames (item 4), behaviour changes and the lint rollout (item 5).

### 4. Renames orphan identifiers that CLAUDE.md's safety rules name; stored keys miss the journal — partly **checked**
* **Sources:** D12, S2 (risk 1), Y-N12 · also Z5-5, C6-N12
* **Affected Scope:** preamble (lines 13-14, 19); CV-3.1 (102-109); CV-3.3 (134); §14 row (649)
* **Discrepancy Description:** `sheetShown` → `isSheetShown` (CLAUDE.md: "use `sheetShown`, never `panel.isVisible`");
  `encrypted` → `isEncrypted` (CLAUDE.md:134); `Backups.isInside` → `URL.isInside` (CLAUDE.md:139); `GlassSegments`,
  `GlassIconButton` and `Accent.shared` in ARCHITECTURE.md. Nothing says the other documents change. Separately, the
  stored-key list (line 104: "user defaults, frontmatter") leaves out Codable fields written to disk:
  `NoteStore.RecoveryEntry` (the recovery journal) and `Backups.Manifest`. A renamed field in the journal is where text
  would be lost.
* **Rationale & Recommendation:** Add a rule: renaming an identifier that CLAUDE.md, ARCHITECTURE.md or an ADR names
  updates that text in the same commit. Extend the stored-key list to "Codable fields written to disk (journal, backup
  manifest)". Three stages found the first half independently.

### 5. Lint enforcement: "only report" cannot work under `--strict`, and tests are not covered — partly **checked**
* **Sources:** D4, S3, Y-N9 · also Z5-7, C6-9
* **Affected Scope:** CV-5.5 (255-262), CV-9.1 (410), CV-13.7 (629), CV-15.1 (669-673)
* **Discrepancy Description:** CI runs `swift format lint --strict` (`.github/workflows/ci.yml:40`), and `.swift-format`
  only switches rules on or off, so turning the three rules on fails CI and every Claude turn at once. All three
  reviewers report that `NeverForceUnwrap` and `NeverUseForceTry` skip test code (files importing XCTest, and `@Test`
  functions in recent releases); this must be confirmed against the macos-26 toolchain. Implicitly unwrapped optionals
  are not covered at all (`NeverUseImplicitlyUnwrappedOptionals` is off; `SheetFlowUITests.swift:11`,
  `PerformanceTests.swift:28`).
* **Rationale & Recommendation:** Describe the report-only step (for example a second, non-strict lint with its own
  `--configuration`, merged into `.swift-format` when phase 6 ends), and say tests are checked by reading or by a grep in
  phase 4's script.

### 6. CV-2.3 ("a protocol conformance is its own extension") has no scope
* **Sources:** D5 · also C6-5
* **Affected Scope:** CV-2.3 (lines 90-98)
* **Discrepancy Description:** Read literally, every `struct …: View`, `ButtonStyle`, `PreferenceKey`, `Error`, `Sendable`
  and `CaseIterable` moves into an extension. That contradicts CV-2.1 (`body` is member 5 of the type), CV-5.2
  (`enum …Error: Error, Sendable` in the declaration) and Swift itself (a raw-value enum names its raw type in the
  declaration: `enum OutlineColor: String`). A script or a literal phase-6 pass would rewrite every view.
* **Rationale & Recommendation:** Limit the rule to secondary roles (delegate, data-source, validation protocols such as
  `NSWindowDelegate`, `NSMenuItemValidation`). The protocol that defines the type stays in its declaration.

### 7. The `GlassControls.swift` split contradicts CV-1.1 and CV-1.4, and leaves types with no home
* **Sources:** D6, S4 · also Z5-4, C6-2
* **Affected Scope:** CV-1.1 (29-36), CV-1.4 (53-54), CV-1.5 (60-61), against DESIGN_SYSTEM §3.1 (279-298)
* **Discrepancy Description:** DS §3.1 groups shared types (`Menus.swift`: five types, including `MenuEvents`, which
  CV-11.8 makes the one shared monitor; `ButtonStyles.swift`: `SoftButtonStyle` and `PressInStyle`, which the gallery
  uses; `Dropdowns.swift`; `Surfaces.swift`, which CV-1.4 would name `View+Surfaces.swift`), and CV-1.5 puts
  `extension Font` into `Look.swift`. Neither document places `extension NoteColor`, `OutlineColor`, `AnyTransition.menu`
  (CV-1.4 vs CV-11.10/DS-2.15 point different ways), `Notification.Name.sheetDidHide`, `DropdownMenus`, `ChoiceRow` or
  `ViewAnchor`/`AnchorView`.
* **Rationale & Recommendation:** Make DS §3.1's File column the authority with an explicit exception in CV-1.1 (or change
  the table), and give each leftover declaration a file. Four reviewers in three stages found this independently.

### 8. CV-11.1 and CV-11.2 ban functions the design system requires
* **Sources:** Y-M3, D6 (part) · also C6-N8
* **Affected Scope:** CV-11.1 (482-484), CV-11.2 (490-493)
* **Discrepancy Description:** "No `func … -> some View`" also bans `glassSurface(in:)`, `softSurface(in:)`, `softInset(in:)`
  (`GlassControls.swift:208`, `:221`, `:231`), which CV-11.2 requires, and `dropdownMenus()` (`:1103`). CV-11.2 allows a
  `View` extension "only for a surface", which also rules out `dropdownMenus()`, yet DS-3.6 makes it the required way to
  draw dropdown menus. Protocol requirements (`makeBody`, `body(content:)`) also need an exemption.
* **Rationale & Recommendation:** Scope CV-11.1 to view pieces inside a type's `body`; add the dropdown overlay to CV-11.2's
  allowed list.

### 9. CV-12.4's translator comment cannot be written on a `LocalizedStringKey` argument
* **Sources:** D7 · also C6-15
* **Affected Scope:** CV-12.1 (543-545), CV-12.4 (561-562)
* **Discrepancy Description:** Components take `LocalizedStringKey`, which has no `comment:` parameter, so the most common
  one-word case (`label: "Smaller"`, `GlassControls.swift:553`) cannot carry a comment where it is written. Today there are
  0 comments in code and 0 in `App/Localizable.xcstrings`.
* **Rationale & Recommendation:** Pick one place: call sites pass `Text("…", comment: "…")`, or the comment lives in the
  string catalog (check that Xcode keeps a catalog-only comment when it extracts strings again).

### 10. "The one" shared test helper cannot be shared between SwiftPM test targets — partly **checked**
* **Sources:** D8 · also Z5-6, C6-16
* **Affected Scope:** CV-13.4 (595-601), CV-13.6 (615-622)
* **Discrepancy Description:** `SeededGenerator` is in MarkdownEngineTests, `TemporaryFolder` in LeafCoreTests, and
  EditorTests has no `TestSupport.swift`. SwiftPM test targets cannot depend on each other, so the "Don't"s for `SplitMix`,
  FontTests' and ImageTests' folders and the unseeded TextMergeTests cannot be fixed as written.
* **Rationale & Recommendation:** State one approach: a `LeafTestSupport` target (and update ARCHITECTURE's layout), or one
  identical copy per test module as a named exception.

### 11. CV-13.5 removes `settle()` and names nothing for checks that something did *not* happen — **checked**
* **Sources:** D9
* **Affected Scope:** CV-13.5 (603-613)
* **Discrepancy Description:** `settle()` (`Tests/LeafCoreTests/TestSupport.swift:101-104`, used 3 times in
  AutosaverTests) is the only helper for negative checks. `eventually` only waits for something to become true. Without a
  wait, a negative check runs before the woken task does and passes whether or not the bug is there.
* **Rationale & Recommendation:** Name the replacement: drive the case with `TestClock` and await an explicit signal (the
  held continuation at `AutosaverTests.swift:19`), or a helper that yields a fixed number of times without sleeping and
  documents that limit.

### 12. CV-7.8's `Mutex` cannot replace a lock that an escaping closure captures — partly **checked**
* **Sources:** D10
* **Affected Scope:** CV-7.8 (365-367)
* **Discrepancy Description:** `Mutex` is non-copyable, so an escaping closure cannot capture it. `FontLibrary.download`
  (`Sources/Editor/FontLibrary.swift:42-66`) shares an `OSAllocatedUnfairLock` between a `@Sendable` helper and the
  CoreText progress callback (checked). The reviewer also believes `NoteStoreTests.swift:24-25`, which returns the lock in
  a tuple, cannot hold a non-copyable value (not checked).
* **Rationale & Recommendation:** Allow `OSAllocatedUnfairLock` where a closure captures the state, or make the wrapper (a
  final class holding a `Mutex`) part of the rule.

### 13. CV-6.5 routes questions through `presentAlert`, which gives no answer back — **checked**
* **Sources:** D11
* **Affected Scope:** CV-6.5 (292-303), CV-4.1 (196)
* **Discrepancy Description:** `presentAlert` calls `beginSheetModal` with no handler and drops `runModal()`'s result
  (`SheetController+Alerts.swift:34-53`). The quit alert must call `reply(toApplicationShouldTerminate:)`
  (`AppDelegate.swift:453-472`), and the link question needs Cancel or Open. If the answer is lost in the move, Leaf either
  stays in `.terminateLater` and cannot quit, or quits without asking about unsaved text.
* **Rationale & Recommendation:** Put the answer path in the rule: a completion that receives the `ModalResponse`, and the
  quit path always replies.

### 14. Some "Do" examples are not in the code base — **checked**
* **Sources:** Y-M1, D17 (Nit) · also Z5-2
* **Affected Scope:** line 17 against CV-1.2 (32-33), CV-3.7 (180), CV-4.1 (196)
* **Discrepancy Description:** Line 17 says the examples come from this code base. `GalleryModel.swift` does not exist
  (`GalleryModel` is in `App/GalleryView.swift:9`); `Preferences.sheetOpening` is today the key constant
  (`AppDelegate.swift:184`) and the accessor is `opening`; `isWelcomeShown` is `welcomeWasShown` in the code;
  `presentAlert` and `showInFinder` are private. CV-1.1's `SettingRow` "Do" becomes a "Don't" once DS §3.1 gives it its
  own file.
* **Rationale & Recommendation:** Say in line 17 that a "Do" may show the target form, or label those examples.

### 15. CV-3.7 names the accessor the same as its key constant — **checked**
* **Sources:** Y-M2
* **Affected Scope:** CV-3.7 (177-181), CV-10.4 (462-463), line 506
* **Discrepancy Description:** Key constants are named after their keys (`static let sheetOpening = "sheetOpening"`,
  `AppDelegate.swift:184`). Naming the accessor after the key declares a second `Preferences.sheetOpening`, which Swift
  rejects as a redeclaration, for every setting that is not a Boolean. Neither rule says what the constant becomes.
* **Rationale & Recommendation:** Rename the key constants (for example a nested `Key` enum) or the accessor rule.

### 16. CV-11.5 contradicts itself on who owns a settings key
* **Sources:** Y-M4
* **Affected Scope:** CV-11.5 (506-510)
* **Discrepancy Description:** Views use `@AppStorage` and models go through `Preferences`, yet a key is read and written
  one way within a feature. The rule's own "Don't" (`editorFont` used by `FontChooserModel` and its view) is what the first
  sentence produces.
* **Rationale & Recommendation:** Say which side owns the key when a view and its model both need it.

### 17. The `Soft` prefix rule disagrees with names the design system keeps
* **Sources:** Y-M5, D16 (Nit) · also Z5-11, C6-6
* **Affected Scope:** CV-3.3 (131, 134-135)
* **Discrepancy Description:** `NumberField`, `TextArea`, `ChoiceDropdown` and `RoundCheck` are soft UI by DS-1.3 and keep
  their names in DS §3.1; `RoundCheck` is cited two lines earlier as a control with no suffix.
* **Rationale & Recommendation:** Narrow it to "`Glass…` controls drawn as soft UI become `Soft…`", or rename them in the
  design system. Four reviewers in three stages found this.

### 18. CV-3.2's heading claims every word is SwiftUI's
* **Sources:** Y-M6
* **Affected Scope:** line 111; rows at 116, 120, 123-125
* **Discrepancy Description:** `staysPressed`, `picture`, `decide(_:)`, `isWorking` and `detail` are not SwiftUI terms;
  three are marked (C).
* **Rationale & Recommendation:** "SwiftUI's word where it has one, otherwise the word in this table."

### 19. CV-3.5's verb rules contradict each other
* **Sources:** Y-M7 · also C6-7
* **Affected Scope:** CV-3.5 (151-153, 157-158, 164-166)
* **Discrepancy Description:** `show…` means a screen into the sheet and `present…` an alert over it, yet `show…Alert` is
  kept. A member without side effects is a noun phrase, yet the pure `EditCommands` functions are `toggleWrap`,
  `insertLink`, `remind`. In "puts something over it", "it" could be the sheet or the editor.
* **Rationale & Recommendation:** Settle the verbs and list the exceptions (including `showInFinder`).

### 20. CV-3.8 does not say whether its abbreviation list is complete
* **Sources:** Y-M8
* **Affected Scope:** line 183, against lines 143 and 620
* **Discrepancy Description:** "No abbreviations but `url`, `id`, `UTF16`, `x`, `y`" reads as complete, which bans
  `HTMLRenderer` (prescribed by CV-3.4), `PNG`, `PDF`, `UTF8`.
* **Rationale & Recommendation:** Say whether acronyms count and whether the list is complete; "but" for "except" reads as
  archaic.

### 21. CV-12.5's product-name exception contradicts its own "Don't"
* **Sources:** Y-M9
* **Affected Scope:** CV-12.5 (564-568)
* **Discrepancy Description:** A product name stays untranslated, yet "Apple Notes" must be localized («Заметки»).
* **Rationale & Recommendation:** "A product name that is the same in every language."

### 22. CV-2.1 and CV-2.2 leave member order open to two readings
* **Sources:** Y-M10, D15 (Nit) · also C6-3, C6-4
* **Affected Scope:** CV-2.1 (65-80), CV-2.2 (82-88)
* **Discrepancy Description:** Whether the parenthesised lists set an order (the `GlassSegments` "Do" breaks it if so);
  "a computed property sits with the members it serves" against step 6 (private last; `GlassTextButton.paint`); which of
  `body` and the main API comes first (`KeyCombo`); and how CV-2.2's topic groups ("Toolbar", "Tables") fit CV-2.1's
  grouping by kind.
* **Rationale & Recommendation:** Say "in this order" or "in any order" per group, and where topic groups sit.

### 23. Judgment words make several rules uncheckable
* **Sources:** Y-M11 · also C6-13
* **Affected Scope:** lines 243, 258, 294, 390, 408-409, 446, 644
* **Discrepancy Description:** "plain cleanup", "a plain outcome", "large action", "one short sentence", "what a check
  needs", "not plain from its name", "not obvious", "the best of the copies", and "0, 1, 2 as in 'a half'". Line 16 says
  rules are checked by reading code; two readers will disagree in the drift report.
* **Rationale & Recommendation:** Replace each with a test a reader can apply, or mark the rule as a judgment rule.

### 24. Cleanup scheduling and line numbers sit inside rules meant to last
* **Sources:** Y-M12, S11 (Nit), S2 (risk 2), D18 (stale lines) · also Z5-2
* **Affected Scope:** lines 5-7, 16-18, 60-61, 251, 259, 267-269, 340, 387, 410, 571-572, 643-644, 671-673
* **Discrepancy Description:** Phase 7 makes this the standing document, but it holds phase statements ("the owner reviews
  it in phase 3", "Phase 6 reads all 88"), inventory counts ("102 places", "the 8 … pairs"), one-time tasks (CV-1.5) and
  `file:line` pins to `b63dfe8` that have already moved (`asyncAfter` is now at `MarkdownEditor.swift:1455`, cited 1449).
* **Rationale & Recommendation:** Move the scheduling into the cleanup plan or one "Transition" section that phase 6
  deletes; give a symbol name beside each line number.

### 25. Some words carry several meanings
* **Sources:** Y-M13
* **Affected Scope:** throughout
* **Discrepancy Description:** "owner" (the project owner, lines 3-6, 273, 428, 571, 672, and the object holding
  something, 121, 345, 361); "field" (stored property, 207, 436; text field, 513, 522); "key" (localization, keyboard,
  settings; two in one sentence at 550-552); "case" (enum case, 236, 253; "the key is not its case", 224, 636).
* **Rationale & Recommendation:** Keep "the owner" for the person; use "stored property", "settings key", "string key".

### 26. CV-13.3 uses "subject" in two senses, and its examples contradict the literal reading
* **Sources:** Y-M14
* **Affected Scope:** CV-13.3 (585-587)
* **Discrepancy Description:** Read literally, "passive when the subject is the thing tested" makes `saveKeepsCreationDate`
  passive and `invalidUTF8IsRefused` active, the opposite of both "Do" examples.
* **Rationale & Recommendation:** Restate with one sense of "subject".

### 27. It is unclear what a (C) mark covers, and whether (C) rules apply now
* **Sources:** Y-M15, S9 (Nit) · also C6-1
* **Affected Scope:** lines 5-7 and every (C)
* **Discrepancy Description:** The mark sits on whole rules (12 headings), single clauses, table rows and bullets, in two
  spellings, so a search for `**(C)**` misses twelve rules and the owner's phase-3 review cannot tell which text is
  Claude's. "With the least change" does not say change to what.
* **Rationale & Recommendation:** One spelling, a defined scope (rule, clause or row), and a sentence on whether (C) rules
  apply until the owner changes them.

### 28. Duplicated rules and a wrong cross-reference
* **Sources:** S7, Y-M16, D18 · also Z5-8, Z5-9, C6-11, C6-N1, C6-N2
* **Affected Scope:** CV-1.3/CV-4.1 (45-46, 193-194); CV-4.5 (215-216); CV-5.6/CV-9.6 (264-265, 442); CV-7.6/CV-7.7
  (356, 361); CV-5.7 vs §14
* **Discrepancy Description:** CV-4.5 repeats CV-13.6 and cites CV-13.7 (Checks). CV-5.6 (marked C) and CV-9.6 (not
  marked) state the same DocC rule, and CV-5.6's "not 'Returns whether…'" conflicts with CV-9.1. CV-7.6 and CV-7.7 give
  two checks for one pattern. CV-5.7 is a §14 row written as prose.
* **Rationale & Recommendation:** Keep one copy of each, fix the reference to CV-13.6, settle the (C) status of the DocC rule.

### 29. Some rules have no id of their own, and many lack Do/Don't examples
* **Sources:** S5, S6, D18, Y-N1 · also Z5-2, C6-17
* **Affected Scope:** line 15; §14 (641-667); bullets at 239-240, 468-469, 569-572, 573-574, 609-610
* **Discrepancy Description:** §14 is 21 rows under one id (cited as "CV-14"), and five rules hide as unnumbered bullets, so
  the drift report cannot point at them. The plan's phase 2 asks for a Do and a Don't per rule; 23 rules have neither and
  14 have only a "Don't". The ones a reader cannot apply without an example: CV-11.2, CV-6.1-6.3, CV-7.8, CV-4.3, CV-13.9.
  Examples are written five different ways.
* **Rationale & Recommendation:** Give every row and bullet rule an id; add examples where the rule cannot be applied
  without one; use one example notation.

---

## 🟢 Nit

| # | Finding | Scope | Sources |
|---|---|---|---|
| N1 | Rule titles are bold paragraphs, not headings, so no rule can be linked directly (CLAUDE.md links CV-13.9 through `#13-tests`); titles vary between statements and topic labels, some stop mid-sentence, endings vary. | all rule titles | S8 |
| N2 | Links to other documents are inconsistent (CLAUDE.md linked at 12-13, plain text at 352, 508, 671; DS-4.9 unlinked at 568); line 508's "(CLAUDE.md)" backs `notesFolderPath`, which CLAUDE.md never names. | 352, 508, 568, 671 | S10 |
| N3 | No rule says whether a script can check it, so phase 4 cannot work from this document alone. | 15-16 | S12 |
| N4 | The arrow → is undefined and used for rename, "leads to" and "before → after". | 107-185, 275, 279, 635 | Y-N2 |
| N5 | "Don't" is both a label and an imperative (136, 341-342, 573-574). | 136, 341, 573 | Y-N3 |
| N6 | Undefined idioms: "brings it to the rule", "the owner's ladder", "step aside", "an alert to the app that was in front", "next pass", "takes the keyboard", "how a button answers", "request ticket", "goes", "if it shows", "has one home". | 18-454 | Y-N4 · C6-10, C6-N11 |
| N7 | CV-11.3's heading says "one way", then lists three; it does not say how Settings writes the accent (`GradientSwatches`, :168) and misses the `Accent.shared` reads in GlassControls (:166, :439). | 495-500 | Y-N5, D16 · C6-N9 |
| N8 | Background vs person-started is not fully defined ("without a click" leaves keyboard actions out); "reported" may contradict CV-6.2. | 279, 286 | Y-N6 |
| N9 | CV-1.3's "one `extension` per file" conflicts with CV-2.2 and CV-2.3. | 44, 82-90 | Y-N7 |
| N10 | CV-9.3's closed list of source forms omits forms the code uses ("the owner's request of …", `GlassControls.swift:978`; "the owner's rule of …", :1301). | 426-431 | Y-N8 · C6-N3 |
| N11 | Spelling mixes "initialiser" with "localized"; Swift's term is "initializer". | 144 | Y-N10 |
| N12 | The zsh `log` tip is an operations note, not a code convention. | 387 | Y-N11, S11 |
| N13 | "A `static let` in the type" does not compile in a generic type (`GlassSegments<Value>`, `SoftButtonStyle<S>`, `ChoiceDropdown<Value>`, `ChoiceMenu<Value>`); CV-10.1's literals 1 and 2 conflict with DS-1.5's "only 0 in views". | 446-447, 477-478 | D13 |
| N14 | CV-4.1's `fileprivate` condition reads backwards for the pattern CV-1.1 asks for (`fileprivate static var ink`, :1068); `.swift-format` forces `private` at file scope. | 191-193 | D14 · C6-N6 |
| N15 | DS uses `bordered` and `prominent`, the bare-adjective form CV-3.1 renames. | CV-3.1 vs DS-3.2/3.3 | D16 |
| N16 | EditorTests default to the main actor too, so CV-13.8 contradicts CV-7.1 there; `SWIFT_APPROACHABLE_CONCURRENCY` is on only for the app, which explains CV-7.2's two words. | 307-321, 632 | D19 |
| N17 | CV-9.2's "changes in the same commit" cannot be checked by reading the code. | CV-9.2 | D18 |

---

## Traceability: raw finding → item

- **Design:** D1→1 · D2→2 · D3→3 · D4→5 · D5→6 · D6→7, 8 · D7→9 · D8→10 · D9→11 · D10→12 · D11→13 · D12→4 · D13→N13 ·
  D14→N14 · D15→22 · D16→17, N7, N15 · D17→14 · D18→24, 28, 29, N17 · D19→N16
- **Structural:** S1→2 · S2→3, 4, 24 · S3→5 · S4→7 · S5→29 · S6→29 · S7→28 · S8→N1 · S9→27 · S10→N2 · S11→24, N12 · S12→N3
- **Style:** Y-M1→14 · Y-M2→15 · Y-M3→8 · Y-M4→16 · Y-M5→17 · Y-M6→18 · Y-M7→19 · Y-M8→20 · Y-M9→21 · Y-M10→22 ·
  Y-M11→23 · Y-M12→24 · Y-M13→25 · Y-M14→26 · Y-M15→27 · Y-M16→28 · Y-N1→29 · Y-N2→N4 · Y-N3→N5 · Y-N4→N6 · Y-N5→N7 ·
  Y-N6→N8 · Y-N7→N9 · Y-N8→N10 · Y-N9→5 · Y-N10→N11 · Y-N11→N12 · Y-N12→4

**New in this stage** (not in Z5 or C6): items 1, 3, 8, 11, 12, 13, 14, 15, 16, 18, 20, 21, 25, 26 and most nits. The
Blocker and items 11-13 are the ones where following the rule as written would break working behaviour.
