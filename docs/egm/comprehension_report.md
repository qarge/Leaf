# Goldfish Review Report — Stage 6 (Comprehension Test)

**Target:** `docs/standards/CONVENTIONS.md` (lines 1-675, full file; no implementation plan section)
**Reviewer lens:** `egm-comprehension` (one instance), against `re-implementation-standard.md`
**Context given:** every file the target links to, `App/GlassControls.swift`, `.swift-format`.
**Constraints given:** the missing `scripts/check-design.sh` is not a finding; nothing under `~/projects/wisp` was read.

**Verdict:** the rules are mostly concrete, and the do/don't examples help. The main weakness: several rules contradict each
other, or depend on terms, helpers or test setup the document never defines. A new reader has to guess in those places,
which goes against the document's own aim of "one way for each kind of task".

**Severity count:** 0 Blocker · 17 Major · 12 Nit

**Elephant check:** I checked these claims against the code, and they hold: the CV-2.1 order against `GlassSegments`
(`@Binding var selection` before `let segments`, GlassControls.swift:753-754); `Explanation` (`SheetController+Alerts.swift:14`)
and `lastOtherApp` (`SheetController.swift:160`) existing but not defined in the document; `eventually` calling `Task.sleep`.
I dropped one sub-point from Nit 12 (a remark on CV-10.4 that described the rule without naming a gap).

**Overlap with Stage 5** (`zoom_out_report.md`): Major 2 = Z5-4, Major 6 = Z5-11, Major 9 = Z5-7, Major 16 = Z5-6,
Major 17 overlaps Z5-2 and Z5-3, Nit 1 = Z5-9, Nit 2 = Z5-8, Nit 12a = Z5-5. Two reviewers who did not see each other's
work found these independently, which makes them more likely to be real.

---

## Prioritized Findings (Blockers -> Major -> Nits)

### C-1. It is unclear whether the "(C)" rules apply now - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** lines 5-7 and every **(C)** marker; CV-12.5 (lines 569-572)
* **Discrepancy Description:** "(C)" means "Claude's choice … the owner reviews it in phase 3". The document never says
  whether a (C) rule applies to code written before that review, or whether the marker is removed after it. CV-12.5 also
  calls one LeafCore rule "a backlog item for the owner to look at", so that rule is neither in force nor clearly waiting.
* **Rationale & Recommendation:** Say in the preamble whether (C) rules apply until the owner changes them, and what
  happens to the marker after phase 3. Say whether a "backlog item" rule applies now.

### C-2. The file-layout rules contradict each other, and the split leaves some declarations with no home - Severity: Major
* **Reviewer Lens:** `comprehension` (also Z5-4)
* **Affected Scope:** CV-1.1 (lines 29-30), CV-1.4 (lines 53-54), CV-1.5 (lines 60-61)
* **Discrepancy Description:** CV-1.1 says "a type that another file uses has its own file". CV-1.5 delegates the split of
  `GlassControls.swift` to DESIGN_SYSTEM.md §3.1, which puts several shared types in one file (`Menus.swift` holds
  `MenuPanel`, `MenuRow`, `ChoiceMenu`, `ActionMenu`, `MenuEvents`; `Dropdowns.swift` and `ButtonStyles.swift` work the
  same way). CV-1.4 puts an extension of a type Leaf does not own in `Type+Topic.swift`, yet the shared `extension View`
  surfaces go to `Surfaces.swift` and `extension Font` to `Look.swift`. The split also never places `extension NoteColor`
  (`swatch`, `label`), `OutlineColor`, `Notification.Name.sheetDidHide`, `ViewAnchor`/`AnchorView`, `ChoiceRow` and
  `AnyTransition.menu` (GlassControls.swift:39, :120, :1085, :1415-1434, :1167, :1078).
* **Rationale & Recommendation:** Settle one rule (see Z5-4), and give every declaration now in `GlassControls.swift` a
  target file.

### C-3. CV-2.1 does not say whether its lists in parentheses set an order - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-2.1 (lines 65-80)
* **Discrepancy Description:** "The inputs (`let`, plain `var`, `@Binding`, `@Bindable`), then `@State`, `@FocusState` and
  `@AppStorage`" could be an order or a set. The Don't ("a `@State` in the middle of the `@AppStorage` list") suggests the
  order matters. If it does, the Do example breaks it: `GlassSegments` declares `@Binding var selection` before
  `let segments`. The rule also does not say whether a private nested type goes in step 1 or step 6
  (`SoftButtonStyle.Surface` sits last), whether a private static constant goes in step 2 or step 6, or how a model's stored
  properties are ordered.
* **Rationale & Recommendation:** Say "in this order" or "in any order" inside each group; place private nested types and
  private static constants; add the model's order.

### C-4. CV-2.2's MARK groups clash with CV-2.1's fixed order - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-2.2 (lines 82-88)
* **Discrepancy Description:** The MARK examples group by purpose ("Tables", "Resizing pictures", "Code blocks"). CV-2.1
  orders members by kind. The document does not say whether purpose groups sit inside steps 5 and 6, or replace the order.
  "Longer than 150 lines" does not say whether extensions in other files count.
* **Rationale & Recommendation:** Say where purpose groups sit in the order, and what the 150 lines count.

### C-5. CV-2.3 is too broad if read literally, and does not say where the extension lives - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-2.3 (lines 90-98); also line 230
* **Discrepancy Description:** Read literally, "a protocol conformance is its own extension" covers every
  `struct X: View`, `ButtonStyle`, `PreferenceKey`, and the `enum …Error: Error, Sendable` header that CV-5.2 itself
  requires. The intended scope (delegate protocols? AppKit protocols?) is not stated. The rule also does not say whether the
  extension stays in the type's file or goes to `Type+Protocol.swift` under CV-1.3.
* **Rationale & Recommendation:** Name which conformances the rule covers and which it exempts, and where the extension goes.

### C-6. "Soft UI controls start with `Soft`" conflicts with names the design system keeps - Severity: Major
* **Reviewer Lens:** `comprehension` (also Z5-11)
* **Affected Scope:** CV-3.3 (lines 134-135)
* **Discrepancy Description:** DESIGN_SYSTEM DS-1.3 counts fields, tracks and knobs as soft UI, and DS-3.1 keeps
  `NumberField`, `TextArea`, `ChoiceDropdown` and `RoundCheck` without the prefix, while the new `SoftField` has it. The
  rule neither defines "soft UI" nor links DS-1.3.
* **Rationale & Recommendation:** Link DS-1.3 and list the exceptions, or rename them in the design system.

### C-7. The verb rules contradict each other, and a "notice" has no defined shape - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-3.5 (lines 151-153); CV-5.2 (lines 239-240); §6 (lines 273-303)
* **Discrepancy Description:** `show…` is kept for "a screen or a mode into the sheet" and `present…` for alerts, but the same
  rule keeps `show…Alert` for notices, and CV-4.1 and CV-14 keep `showInFinder`. CV-5.2 names "the app's `Explanation`"
  without defining it (a `LocalizedError` at `SheetController+Alerts.swift:14`). CV-5.2 says a notice "is its own type" but
  gives no name, shape or path to the screen. §6 covers only failures and questions: it never says whether a notice is an
  `NSAlert`, which `alertStyle` it uses, or whether it can be a `MessageLine`.
* **Rationale & Recommendation:** Settle the verbs, list the exceptions, define `Explanation`, and add a rule for notices.

### C-8. The `try?` scope in CV-5.3 contradicts itself - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-5.3 (lines 242-251)
* **Discrepancy Description:** Cleaning up Leaf's own temporary files is allowed, but `try?` is also "never in an action the
  person started", which leaves cleanup inside an export or import unresolved. A comment is required "unless it is plain
  cleanup", yet the only example is plain cleanup and has a comment.
* **Rationale & Recommendation:** Say which rule wins for cleanup inside a person's action, and make the example match the
  comment rule.

### C-9. The lint rollout and how it covers tests are not explained - Severity: Major
* **Reviewer Lens:** `comprehension` (also Z5-7)
* **Affected Scope:** CV-5.5 (lines 256-259); CV-9.1 (line 410); CV-15.1 (lines 671-673)
* **Discrepancy Description:** From phase 4, three rules are switched on but "only report" until phase 6. CI runs
  `swift format lint --strict`, which fails on any finding (`.swift-format` has only on/off switches), and the project's
  hooks stop a turn while lint fails. CV-5.5 bans force unwraps "in the app, the modules or the tests" and says swift-format
  checks it. The reviewer reports that swift-format's `NeverForceUnwrap` and `NeverUseForceTry` skip test code (files that
  import XCTest, functions marked `@Test`); this needs checking against the installed version.
* **Rationale & Recommendation:** Say how a rule can be on and only report, and how tests are checked for force unwraps.

### C-10. CV-6.5's alert mechanics use undefined terms - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-6.5 (lines 296-301); CV-14 row (line 664)
* **Discrepancy Description:** "Step aside" is never defined, but CV-14 asks for a new `stepAside()` helper. `lastOtherApp`
  is not explained (a private property, `SheetController.swift:160`; ARCHITECTURE.md calls it "the last other app that
  became active"). "An alert to the app that was in front" is too vague to implement. The rule bans running a modal alert
  "inside a main-queue block" but requires `RunLoop.main.perform`, which also runs on the main thread. It does not say why
  one leaves the main actor free during the alert and the other does not. A rewrite of `presentAlert` needs that, because
  autosaves depend on the main actor.
* **Rationale & Recommendation:** Define "step aside" and `lastOtherApp`, and state in one sentence why `RunLoop.main.perform`
  is safe where a main-queue block is not.

### C-11. CV-7.6 and CV-7.7 give three ways to detect stale results, with no way to choose - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-7.6, CV-7.7 (lines 350-363)
* **Discrepancy Description:** CV-7.6 says to check "a request ticket or the id" after each await. CV-7.7 says to cancel and
  check `Task.isCancelled`. Neither says when to use which. "Request ticket" is never defined (a counter compared after the
  await, like `sourceSwitches` in the inventory).
* **Rationale & Recommendation:** Define the ticket, and give the condition that picks each of the three.

### C-12. CV-9.1's scope in tests is unclear - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-9.1 (lines 408-414), with CV-13.3 (lines 585-593)
* **Discrepancy Description:** `Tests/` and `UITests/` are in scope, and `@Test` functions are not private. Read literally,
  "every non-private member has a `///`" requires a doc comment on all 406 tests and 33 UI tests. CV-13.3 suggests the test's
  name is its description.
* **Rationale & Recommendation:** Say whether test functions are exempt.

### C-13. CV-10.1's exceptions cannot be checked by reading or by a script - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-10.1 (lines 446-452)
* **Discrepancy Description:** "2 as in 'a half'" and "plain arithmetic" are not defined. It is unclear whether
  `width - knob`, `button.midX * 2` or `size * 0.45` need names. Line 16 promises every rule can be checked by reading, and
  phase 4 turns checkable rules into a script.
* **Rationale & Recommendation:** Give a test a reader can apply, for example a list of allowed literals and where.

### C-14. A model's localized `String` has no allowed way onto the screen - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-12.1 (lines 543-548), CV-12.5 (lines 564-565)
* **Discrepancy Description:** Models produce `String(localized:)`; views take `LocalizedStringKey`; `Text(verbatim:)` is
  allowed only for product names and the person's own data. So a model's localized message (for example a `MessageLine`
  fed from a model's `String?`) breaks one of the rules whichever way it is shown.
* **Rationale & Recommendation:** Allow `Text(verbatim:)` or `Text(_: String)` for text that is already localized, or say
  the model hands the view a key.

### C-15. CV-12.4 has no way to put a translator comment on a string passed as `LocalizedStringKey` - Severity: Major
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-12.4 (lines 561-562)
* **Discrepancy Description:** Components take `LocalizedStringKey` (CV-12.1, CV-3.2), for example
  `SoftTextButton(title: "Open")`. A literal passed that way cannot carry a `comment:`.
* **Rationale & Recommendation:** Say whether such components take `Text`, whether the comment is written in
  `Localizable.xcstrings`, or another way.

### C-16. "One shared test helper" assumes a shared test target that does not exist - Severity: Major
* **Reviewer Lens:** `comprehension` (also Z5-6)
* **Affected Scope:** CV-13.4 to CV-13.6 (lines 595-622)
* **Discrepancy Description:** `Package.swift` has three separate test targets and no shared support module. `EditorTests`
  has no `TestSupport.swift`, and the UI tests are an Xcode target that cannot import package test code. So "the one seeded
  generator in TestSupport" (`SplitMix` in EditorTests, `SeededGenerator` in MarkdownEngineTests), "a red PNG" (drawn in the
  package tests and in `SheetFlowUITests`) and the single `LeafTests-` prefix cannot be shared without setup the document
  does not describe. `eventually` exists only in `LeafCoreTests/TestSupport.swift:93`, and it calls `Task.sleep` itself,
  which sits badly next to "no `Task.sleep`". "The Moscow calendar" and `waitUntil` are not defined.
* **Rationale & Recommendation:** Choose a copy per test module or a shared test-support target (see Z5-6); allow
  `eventually`'s own sleep; define the two terms.

### C-17. CV-14 and CV-5.7 leave the planned helpers without names, modules or signatures - Severity: Major
* **Reviewer Lens:** `comprehension` (overlaps Z5-2, Z5-3)
* **Affected Scope:** CV-5.7 (lines 267-269); §14 (lines 643-667)
* **Discrepancy Description:** Many rows say only "one function in Editor", "one helper in MarkdownEditor", "one helper that
  activates Leaf…", "one property of `Preferences`" or "one throwing helper per module". "Suggestions ranked" names no
  module. CV-5.7's coordination helper has no name. The drift report cannot check calls against a helper with no name, and
  the rows have no CV ids, though line 15 says every rule has one.
* **Rationale & Recommendation:** Name each helper and its module, and give each row an id, or move the table to the
  backlog (Z5-2).

---

### C-N1. CV-4.5 cites the wrong rule - Severity: Nit
* **Reviewer Lens:** `comprehension` (also Z5-9)
* **Affected Scope:** line 216
* **Discrepancy Description:** It points to CV-13.7 (Checks); the helpers-and-fixtures rule is CV-13.6.

### C-N2. The DocC-fields rule is written twice, and one half contradicts it - Severity: Nit
* **Reviewer Lens:** `comprehension` (also Z5-8)
* **Affected Scope:** CV-5.6 (lines 264-265), CV-9.6 (line 442)
* **Discrepancy Description:** Both say the same thing. CV-5.6's second sentence ("Not 'Returns whether…' … in prose beside
  `- Returns:` elsewhere") also seems to contradict "when the summary line does not already say it".

### C-N3. CV-9.3's list of source forms is incomplete - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-9.3 (lines 426-431)
* **Discrepancy Description:** The list is closed, but the code uses "(the owner's request of 2026-10-06)" and "the owner's
  rule of 2026-10-13" (GlassControls.swift:978, :1301), and neither form is listed. Where "review RV-n" ids come from is
  not said.

### C-N4. `dismiss` is ambiguous - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-3.2 (lines 121-122)
* **Discrepancy Description:** `ChoiceMenu.dismiss` and `ActionMenu.dismiss` are closures passed in by the caller, which
  the table would rename `onDismiss`, but they are called as `dismiss()`, which the table keeps.

### C-N5. "A search for the key finds both" depends on case - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-3.7 (lines 177-178)
* **Discrepancy Description:** It holds only for a case-insensitive search: `welcomeShown` against `isWelcomeShown`.

### C-N6. Access keywords are underspecified - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-4.1 (lines 191-194)
* **Discrepancy Description:** It does not say whether `internal` is written or left out. The `fileprivate` condition is
  misleading: Swift's `private` already reaches extensions of the same type in the same file, and `.swift-format` forces
  `private` at file scope.

### C-N7. Gaps in CV-5.5 - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-5.5 (lines 256-259)
* **Discrepancy Description:** It does not say whether implicitly unwrapped optionals (`T!`) count as `!`, whether
  `precondition` and `assert` are allowed, or what "a plain outcome" means.

### C-N8. View-piece rules conflict with a kept function and need protocol exemptions - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-11.1, CV-11.2 (lines 482-493)
* **Discrepancy Description:** "No `func … -> some View`" and "a `View` extension only for a surface" both conflict with the
  kept `dropdownMenus()`. Protocol requirements such as `makeBody` and `body(content:)` need to be exempt.

### C-N9. How Settings sets the accent is not said - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** CV-11.3 (lines 495-497)
* **Discrepancy Description:** With `Accent.shared` off-limits, the rule does not say how Settings sets the accent
  (`GradientSwatches` writes it at GlassControls.swift:168), or whether components count as "screens" (`GlassTextButton`
  reads it at :439).

### C-N10. Two names cannot be reached as written - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** line 449; CV-11.11
* **Discrepancy Description:** `PressInStyle.pressDepth` is a private static inside the nested private `Pressable`
  (GlassControls.swift:371). The `AnchorView` that CV-11.11 makes the one click-through view is a private nested class
  (:1430), and the rule does not say it becomes internal.

### C-N11. Terms with no definition or link - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** throughout
* **Discrepancy Description:** "the owner", "Claude", "the person", "a part", "Welcome", "the next pass" (lines 328, 512),
  "the owner's ladder" (273), `focusRequest` (529), `sharingType` (298), "a check" (390), "a feature" (507), "ponytail"
  (433), and an unlinked "Swift API Design Guidelines" (6).

### C-N12. Smaller unclear points - Severity: Nit
* **Reviewer Lens:** `comprehension`
* **Affected Scope:** lines 13-14, 19, 344-345, 675
* **Discrepancy Description:**
  - Renames such as `sheetShown` → `isSheetShown`, `Backups.isInside` → `URL.isInside`, `GlassSegments` → `SoftSegments`,
    `imageWidth` → `pictureWidth` clash with names CLAUDE.md and ARCHITECTURE.md tell readers to use, and the document does
    not say when those documents change (also Z5-5).
  - CV-15.2 does not say which builds must be free of warnings (line 675).
  - CV-7.5's "removed when its owner goes" does not say how under Swift 6, where a main-actor class's `deinit` is not
    isolated (lines 344-345).

---

## Coverage note from the reviewer

The reviewer read the persona, the standard, the whole target, every linked document (the cleanup plan, all of the
inventory, DESIGN_SYSTEM.md, CLAUDE.md, ARCHITECTURE.md) and both context files (`App/GlassControls.swift` in full,
`.swift-format`). To check claims it also read `Tests/LeafCoreTests/TestSupport.swift` and `Package.swift`, and searched
`App/`. Every search stayed inside the Leaf repository.
