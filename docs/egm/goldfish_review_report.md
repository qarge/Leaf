# Goldfish Annotated Review Report — Stage 7 resolution

**Target:** `docs/standards/CONVENTIONS.md` (lines 1-675)
**Findings:** `docs/egm/critic_report.md` (1 Blocker · 28 Major · 17 Nit)
Status: resolved

**Resolution (2026-10-29, the owner: "auto accept"):** all 38 PROPOSE FIX items applied to the target. One wording
changed from the proposal: in 28a, CV-7.6 says when the id or a ticket applies ("when the result does not come back
through the task it cancels"); the proposed "otherwise" could never apply, since the same sentence has the model cancel
the previous task. The 3 escalations (E1-E3) are still open and the target does not change for them; the 5 contested
and 11 declined findings are unchanged. Line numbers below are from before the edits.

## How each finding was sorted (the owner's instructions)

- **PROPOSE FIX:** the Blocker, and every fix that makes a rule clearer or removes a contradiction.
- **ESCALATE:** anything that would change a choice the owner made in the phase 2 interview. The document is the record of
  that interview: a rule without **(C)** is the owner's, a rule with **(C)** is Claude's (lines 5-7).
- **CONTEST:** the finding is wrong, with evidence the reviewer could read.
- **DECLINE:** a Nit that is only wording taste, or that neither clarifies a rule nor removes a contradiction.

A fix marked **reads your rule** changes no choice, but settles which reading of an owner's rule the text means, chosen
to fit that rule's own examples. Reject it if it is not what you meant.

**Facts checked for this report:**
- `swift format lint` (this Mac's swift-format, `main`) skips every file that imports `Testing` or `XCTest` for
  `NeverForceUnwrap`, even a plain function in it. Without `--strict` a finding is a warning, exit code 0; with
  `--strict` it is an error, exit code 1.
- The inventory's conformance variants were both delegate protocols (`AppDelegate.swift:877`, `:916`;
  `SheetController.swift:772`).
- The inventory's lock variants were `OSAllocatedUnfairLock` (2) and `NSLock` (1). `Mutex` was not one of them.
- `EditorTests` default to the main actor (`Package.swift`); `SWIFT_APPROACHABLE_CONCURRENCY` is on for the app only
  (`project.yml`).
- Key constants are named for their keys (`static let sheetOpening = "sheetOpening"`, 40 of them in `AppDelegate.swift`).

## Summary

| # | Finding | Sev. | Suggestion |
|---|---|---|---|
| 1 | CV-7.7 one pattern breaks links and CP-12 | Blocker | PROPOSE FIX |
| 2a | (C) basis "least change" inaccurate | Major | PROPOSE FIX |
| 2b | No reasons for the owner's rejected variants | Major | **ESCALATE** |
| 3 | Behaviour changes not marked | Major | PROPOSE FIX |
| 4 | Renames orphan CLAUDE.md identifiers; journal keys | Major | PROPOSE FIX |
| 5a | swift-format does not check tests | Major | PROPOSE FIX |
| 5b | "Only report" impossible under `--strict` | Major | **ESCALATE** |
| 6 | CV-2.3 conformance scope | Major | PROPOSE FIX (reads your rule) |
| 7a | CV-1.4 vs §3.1 files; leftover types | Major | PROPOSE FIX |
| 7b | CV-1.1 vs DESIGN_SYSTEM §3.1 grouping | Major | **ESCALATE** |
| 8 | CV-11.1/11.2 ban required functions | Major | PROPOSE FIX |
| 9 | Translator comment on `LocalizedStringKey` | Major | PROPOSE FIX |
| 10 | Test helpers across test targets | Major | PROPOSE FIX |
| 11 | `settle()` removed, no replacement | Major | PROPOSE FIX |
| 12 | `Mutex` vs escaping closures | Major | PROPOSE FIX |
| 13 | `presentAlert` gives no answer | Major | PROPOSE FIX |
| 14 | "Do" examples not in the code | Major | PROPOSE FIX |
| 15 | CV-3.7 accessor clashes with key constant | Major | PROPOSE FIX |
| 16 | CV-11.5 view vs model key | Major | PROPOSE FIX (reads your rule) |
| 17 | `Soft` prefix vs §3.1 names | Major | PROPOSE FIX |
| 18 | CV-3.2 heading | Major | PROPOSE FIX |
| 19 | CV-3.5 verbs contradict | Major | PROPOSE FIX |
| 20 | CV-3.8 abbreviation list | Major | PROPOSE FIX |
| 21 | CV-12.5 product names vs Apple Notes | Major | PROPOSE FIX |
| 22 | CV-2.1/2.2 member order | Major | PROPOSE FIX (reads your rule) |
| 23a | CV-10.1, CV-5.3, CV-5.5 vague exceptions | Major | PROPOSE FIX (CV-10.1 reads your rule) |
| 23b | Other judgment words | Major | CONTEST |
| 24a | Cleanup notes inside standing rules | Major | PROPOSE FIX |
| 24b | Stale line numbers | Major | CONTEST |
| 25 | Words with several meanings | Major | PROPOSE FIX |
| 26 | CV-13.3 "subject" | Major | PROPOSE FIX (reads your rule) |
| 27 | (C) mark scope | Major | PROPOSE FIX |
| 28a | CV-4.5 ref, CV-5.6/9.6, CV-7.6 ticket | Major | PROPOSE FIX (CV-7.6 reads your rule) |
| 28b | CV-1.3 vs CV-4.1; CV-5.7 vs §14 | Major | CONTEST |
| 29a | §14 rows without ids | Major | PROPOSE FIX |
| 29b | Bullet rules without ids | Major | CONTEST |
| 29c | Rules without examples | Major | PROPOSE FIX (four rules) |
| 29d | Five example notations | Major | CONTEST |
| N2a | Vague `notesFolderPath` pointer | Nit | PROPOSE FIX |
| N6a | "step aside", "an alert to the app…" | Nit | PROPOSE FIX |
| N7 | CV-11.3 "one way"; accent writer | Nit | PROPOSE FIX |
| N8 | Background vs person-started; "reported" | Nit | PROPOSE FIX |
| N9 | CV-1.3 one extension vs CV-2.3 | Nit | PROPOSE FIX |
| N13 | `static let` in generic types | Nit | PROPOSE FIX |
| N14 | `fileprivate` condition | Nit | PROPOSE FIX |
| N16 | EditorTests isolation; approachable concurrency | Nit | PROPOSE FIX |
| N1, N2b, N3, N4, N5, N6b, N10, N11, N12, N15, N17 | see below | Nit | DECLINE |

**Totals:** 38 PROPOSE FIX · 3 ESCALATE · 5 CONTEST · 11 DECLINE.

---

## Escalations (need your decision)

**The owner's decisions (2026-10-29), applied:** E1, left as it is. E2 (b): no reporting; the three rules join
`.swift-format` when phase 6 ends (CV-15.1, CV-5.5, CV-9.1, the cleanup plan's phases 4 and 6). A declared `T!`
counts as a force unwrap, with the same exceptions as `!` (CV-5.5). E3 (a), settled with the design system's E3: a
family that DESIGN_SYSTEM.md §3.1 lists in one file stays there (CV-1.1); CV-1.5 places the leftover types.

### E1 = 2b. Reasons for the variants you rejected [`design`, `structural`] - Severity: Major
* **Affected Scope:** every rule without (C)
* **Discrepancy Description:** The feature-spec standard wants a reason for each rejected option. Your rules give none,
  and the inventory cannot supply them ("facts only").
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** Only you know your reasons; no file holds them. Writing reasons in your name would invent them.
* ***Proposed Edit:*** none. Recommendation: leave it. Your choice is the documented basis (lines 3-5), and the (C)
  rules get their basis fixed in 2a. If you want a reason on some rule, say which and why, and I add it.

### E2 = 5b. "Until phase 6 ends they only report" cannot work under `--strict` [`design`, `structural`, `style`] - Severity: Major
* **Affected Scope:** CV-15.1 (lines 671-673); the cleanup plan's phase 4
* **Discrepancy Description:** CI and the lint hook run `swift format lint --strict`, which fails on any finding.
  `.swift-format` has only on/off switches, so turning the three rules on there in phase 4 fails CI at once.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** "On from phase 4" and "only report until phase 6" are your choice (2026-10-28) and the plan's.
  Something has to give, and the choice of what gives is yours.
* ***Proposed Edit:*** two ways:
    * (a) Recommended: from phase 4 the three rules run in a second lint without `--strict`, with a configuration file of
      their own, which reports with exit code 0 (checked). When phase 6 ends they move into `.swift-format`. Change to
      CV-15.1: "From phase 4, a second run (`swift format lint` without `--strict`, its own configuration) also checks
      `AllPublicDeclarationsHaveDocumentation`, `NeverForceUnwrap` and `NeverUseForceTry` (the owner's choice,
      2026-10-28) and only reports. When phase 6 ends they move into `.swift-format` and fail the lint like the other
      rules."
    * (b) Simpler: no reporting; the three go into `.swift-format` when phase 6 ends.
    * Also yours to decide: does a declared `T!` (an implicitly unwrapped optional) count as a force unwrap under CV-5.5?
      `NeverUseImplicitlyUnwrappedOptionals` is off today.

### E3 = 7b. CV-1.1 against DESIGN_SYSTEM §3.1's file grouping [`design`, `structural`] - Severity: Major
* **Affected Scope:** CV-1.1 (lines 29-30); CV-1.5 (60-61); DESIGN_SYSTEM.md §3.1
* **Discrepancy Description:** CV-1.1 says "a type that another file uses has its own file". §3.1 puts shared types
  together: five in `Menus.swift` (including `MenuEvents`), two in `ButtonStyles.swift`, three in `Dropdowns.swift`.
* ***AI Suggestion:*** ESCALATE
* ***Justification:*** Both rules are yours; either fix changes one of them.
* ***Proposed Edit:*** two ways:
    * (a) Recommended: §3.1's File column wins. CV-1.1 gains: "A family of components that DESIGN_SYSTEM.md §3.1 lists
      in one file stays in that file." Fewer files, and it matches how the design system groups components.
    * (b) CV-1.1 wins: §3.1 gives each shared type its own file (`Menus.swift` becomes five files), in the design
      system's review.

---

## Prioritized Findings & AI Suggestions

### [1] CV-7.7 one pattern breaks the link chain and CP-12 [`design`] - Severity: Blocker
*   **Affected Scope:** [Lines 361-363](../standards/CONVENTIONS.md#L361-L363) (§7)
*   **Discrepancy Description:** Cancelling the running task replaces `linkInProgress` (a second link would cancel the
    first, whose text then never gets in) and the CP-12 merge of gallery reloads (a scan per change).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Checked against `SheetController+Links.swift:95-106` and `SheetController+Gallery.swift:161-174`.
    The rule is (C), so it is Claude's to change. Data safety comes first.
*   ***Proposed Edit:*** replace CV-7.7 with:
    ```
    **CV-7.7 One at a time (C).** What a newer request means picks the way:

    - The newest wins (a newer request makes the running work useless): the object that runs the work keeps the running
      `Task`, cancels it before starting the next and checks `Task.isCancelled` after each await (as `SpotlightIndex`
      does).
    - Every request runs, in order (each carries something that must not be lost: a `leaf:` link, a Shortcuts action,
      anything that writes): each new `Task` awaits the one before it, as `perform(_:)` does with `linkInProgress`. Never
      cancel one: a cancelled link's text never gets in.
    - A burst becomes one rerun (a newer request asks for the same work again: reloads for outside changes): one flag for
      the running work and one for "again", as `reloadGalleryForOutsideChanges` does with `galleryReloading` and
      `galleryReloadAgain` (audit CP-12). Cancelling instead would start a folder scan per change.
    - Don't: a guard flag before `DispatchQueue.main.async`.
    ```

### [2a] The (C) basis "with the least change" does not hold for every (C) rule [`design`, `structural`] - Severity: Major
*   **Affected Scope:** [Lines 5-7](../standards/CONVENTIONS.md#L5-L7) (preamble)
*   **Discrepancy Description:** The Swift API Design Guidelines say nothing about locks or alerts, and CV-7.8's `Mutex`
    was not a variant in the code at all.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The stated basis contradicts some rules. Item 12 brings CV-7.8 back to the least change; the
    sentence says what happens when neither basis applies.
*   ***Proposed Edit:*** lines 5-7, from "Where the owner left the detail to Claude" to "in phase 3." become:
    "Where the owner left the detail to Claude, the rule is marked **(C)**: it is Claude's choice, made by the Swift API
    Design Guidelines where they speak and otherwise by the variant that changes the least code, and a (C) rule chosen
    for another reason gives it. The mark covers the sentence, row or bullet it ends, or the whole rule when it is in the
    rule's title. A (C) rule applies like any other until the owner changes it; the owner reviews them in phase 3."
    (This also resolves item 27.)

### [3] Rules that change behaviour are not marked [`design`, `structural`] - Severity: Major
*   **Affected Scope:** preamble (after line 18)
*   **Discrepancy Description:** Phase 6 changes no behaviour except where an item is marked, and phase 5 marks
    changes. DESIGN_SYSTEM.md has a "Visible changes" bullet; this document has none.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** This removes a contradiction with the cleanup plan. One bullet, no per-rule markers: phase 5
    does the marking.
*   ***Proposed Edit:*** new preamble bullet after "Examples":
    "- **Changes of behaviour.** Some rules change what a person sees or how Leaf acts once the code follows them:
    CV-5.1 and CV-5.3 (a failure `try?` hides today is shown or logged), CV-6.4, CV-6.5 (alerts move to `presentAlert`),
    CV-7.3's timer (it fires while a menu is open), CV-10.4 (Welcome takes Settings' defaults), CV-11.6, CV-11.9 and
    CV-12.3 to CV-12.5 (new strings to translate). The backlog item that applies one is marked for the owner to look at,
    as DESIGN_SYSTEM.md does for visible changes."

### [4] Renames orphan identifiers other documents name; the journal's keys [`design`, `structural`, `style`] - Severity: Major
*   **Affected Scope:** [Line 19](../standards/CONVENTIONS.md#L19); [CV-3.1, lines 102-104](../standards/CONVENTIONS.md#L102-L104)
*   **Discrepancy Description:** `sheetShown`, `encrypted`, `Backups.isInside`, `GlassSegments`, `Accent` are named by
    CLAUDE.md's or ARCHITECTURE.md's rules. The stored-key list leaves out Codable fields on disk
    (`NoteStore.RecoveryEntry`, `Backups.Manifest`, both checked).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** This keeps a safety rule from losing its target, and keeps a rename from changing the journal's
    format (data safety).
*   ***Proposed Edit:***
    * New preamble bullet after "Changing a rule": "- **Renames.** A rename this document asks for also renames the
      identifier where CLAUDE.md, ARCHITECTURE.md or an ADR names it, in the same commit, so their rules keep pointing at
      the code (`sheetShown`, `encrypted`, `Backups.isInside`, `GlassSegments`, `Accent`)."
    * CV-3.1, "A stored key (user defaults, frontmatter) keeps its string: renaming a property never renames its key."
      → "A stored key (user defaults, frontmatter, a Codable field on disk: the journal's `RecoveryEntry`, a backup's
      `Manifest`) keeps its string: renaming a property never renames its key, and a Codable one keeps it through
      `CodingKeys`."

### [5a] swift-format does not check force unwraps in tests [`design`, `structural`, `style`] - Severity: Major
*   **Affected Scope:** [CV-5.5, lines 258-259](../standards/CONVENTIONS.md#L258-L259)
*   **Discrepancy Description:** "swift-format checks it" covers no test file: they all import `Testing` or `XCTest`
    (checked).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The rule stays as you chose it; only the claim about who checks it is corrected.
*   ***Proposed Edit:*** "swift-format checks it from phase 4 (CV-15)." → "swift-format checks it outside the tests from
    phase 4 (CV-15); it skips every file that imports `Testing` or `XCTest`, so in the tests it is checked by reading."

### [6] CV-2.3 "a protocol conformance is its own extension" has no scope [`design`] - Severity: Major
*   **Affected Scope:** [Lines 90-98](../standards/CONVENTIONS.md#L90-L98)
*   **Discrepancy Description:** Read literally, it covers `View`, `Error`, `Sendable` and raw types, which contradicts
    CV-2.1, CV-5.2 and Swift itself.
*   ***AI Suggestion:*** PROPOSE FIX (reads your rule)
*   ***Justification:*** The variants you chose between were both delegate protocols (inventory line 151).
*   ***Proposed Edit:*** title → "**CV-2.3 A role the type plays for another type is its own extension,** headed by a
    MARK with the protocol's name: a delegate, a data source, `NSMenuItemValidation`. A protocol that says what the type
    is or what its values are (`View`, `ButtonStyle`, `Error`, `Sendable`, `Codable`, a raw type) stays in the
    declaration." The code block and the "Don't" stay.

### [7a] CV-1.4's file names against §3.1 and CV-1.5; declarations with no home [`design`, `structural`] - Severity: Major
*   **Affected Scope:** [CV-1.4, lines 53-54](../standards/CONVENTIONS.md#L53-L54); [CV-1.5, lines 60-61](../standards/CONVENTIONS.md#L60-L61)
*   **Discrepancy Description:** CV-1.4 (C) would name `View+Surfaces.swift` and a `Font+…` file. §3.1 and CV-1.5 (yours)
    name `Surfaces.swift` and `Look.swift`. Some declarations are placed by neither document.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Claude's rule gives way to yours; the leftovers follow the general rules.
*   ***Proposed Edit:***
    * CV-1.4: "…when several files use it, in `Type+Topic.swift` **(C)**." → "…when several files use it, in
      `Type+Topic.swift` **(C)**, unless DESIGN_SYSTEM.md §3.1 or CV-1.5 names its file (`Surfaces.swift`, `Look.swift`)."
    * CV-1.5, append: "What §3.1 does not list (`OutlineColor`, `NoteColor`'s swatches and labels, `ViewAnchor` and
      `AnchorView`, `ChoiceRow`, `Notification.Name.sheetDidHide`, `AnyTransition.menu`) goes by CV-1.1 and CV-1.4."

### [8] CV-11.1 and CV-11.2 ban functions the design system requires [`style`, `design`] - Severity: Major
*   **Affected Scope:** [Lines 482-493](../standards/CONVENTIONS.md#L482-L493)
*   **Discrepancy Description:** "No `func … -> some View`" also bans the three surfaces and `dropdownMenus()`. CV-11.2
    leaves `dropdownMenus()` out, though DS-3.6 requires it.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** This removes a contradiction. CV-11.1's "Don't" examples are all pieces inside a view, so
    scoping the rule to those changes nothing you chose.
*   ***Proposed Edit:***
    * CV-11.1 title: "A piece of a view is…" → "A piece of a view's `body` is…". Its last sentence: "No `func … -> some
      View`." → "No `func … -> some View` for such a piece. A `View` extension follows CV-11.2, and a protocol's own
      requirement (`makeBody`, `body(content:)`) is not a piece."
    * CV-11.2: "a `View` extension only for a surface (…)" → "a `View` extension only for a surface (…) or for the
      overlay that draws dropdown menus (`dropdownMenus()`, DESIGN_SYSTEM.md DS-3.6)".

### [9] A translator comment cannot be written on a `LocalizedStringKey` argument [`design`] - Severity: Major
*   **Affected Scope:** [CV-12.4, lines 561-562](../standards/CONVENTIONS.md#L561-L562)
*   **Discrepancy Description:** `label: "Smaller"` has no place for a `comment:`.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** This says how to follow your rule. A comment in code is checked by the compiler and survives
    re-extraction; a comment kept only in the catalog might not.
*   ***Proposed Edit:*** append to CV-12.4: "A component that takes words also takes `Text`, so the caller writes the
    comment beside them: `SoftTextButton(title: Text("Open", comment: "…"))` **(C)**."

### [10] "The one" test helper cannot be shared between SwiftPM test targets [`design`] - Severity: Major
*   **Affected Scope:** [CV-13.4, lines 596-597](../standards/CONVENTIONS.md#L596-L597); [CV-13.6, line 615](../standards/CONVENTIONS.md#L615)
*   **Discrepancy Description:** Each test target's `TestSupport.swift` is visible only to that target.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** CV-13.6 already says "the module's TestSupport.swift", so one copy per module is what you chose;
    a shared target would change the package layout.
*   ***Proposed Edit:***
    * CV-13.4: "Random input comes from the one seeded generator in TestSupport, with the seed as an argument." →
      "Random input comes from `SeededGenerator` in the module's TestSupport.swift, with the seed as an argument."
    * CV-13.6, after the first sentence: "SwiftPM test targets cannot share code, so a helper two test modules need is
      the same copy in each one's TestSupport.swift (an exception to §14); the UI tests keep theirs in their own target."

### [11] CV-13.5 removes `settle()` and names nothing for checks that something did *not* happen [`design`] - Severity: Major
*   **Affected Scope:** [Lines 603-613](../standards/CONVENTIONS.md#L603-L613)
*   **Discrepancy Description:** Without a wait, a negative check in AutosaverTests (:45, :61, :95) passes before the
    woken task runs.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Your ban on sleeping stays. The new bullet says how a negative check waits without the clock.
*   ***Proposed Edit:*** new bullet after the undo exception: "- A check that something did *not* happen first waits
    through `eventually` for a sign that the code it watches has run (for the autosaver, the count of the `TestClock`'s
    sleepers), so it cannot pass before that code ran **(C)**."

### [12] CV-7.8's `Mutex` cannot be captured by an escaping closure [`design`] - Severity: Major
*   **Affected Scope:** [Lines 365-367](../standards/CONVENTIONS.md#L365-L367)
*   **Discrepancy Description:** `FontLibrary.download` shares its lock with a `@Sendable` helper and CoreText's callback.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** `OSAllocatedUnfairLock` is the variant already in use (2 of 3), works with closures, and gives one
    construct, not two. The rule is (C).
*   ***Proposed Edit:*** replace the first sentence: "State shared between threads is guarded by
    `OSAllocatedUnfairLock`, not `NSLock`: it is the lock the code already uses, and unlike `Mutex` an escaping closure
    can capture it, as CoreText's callbacks need." Add: "- Do: `FontLibrary.download` (:42). - Don't: `NSLock` in
    `TestClock` (`LeafCoreTests/TestSupport.swift:53`)."

### [13] CV-6.5 sends questions through `presentAlert`, which gives no answer back [`design`] - Severity: Major
*   **Affected Scope:** [Lines 296-298](../standards/CONVENTIONS.md#L296-L298)
*   **Discrepancy Description:** The quit alert must call `reply(toApplicationShouldTerminate:)`; the link question needs
    Cancel or Open (checked: `presentAlert` has no handler).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Without it, Leaf can stay unable to quit, or quit without asking about unsaved text.
*   ***Proposed Edit:*** append to the second bullet: "A question gives `presentAlert` a handler that receives the answer
    (`NSApplication.ModalResponse`), on the sheet and on its own alike; the quit question always ends in
    `reply(toApplicationShouldTerminate:)` **(C)**."

### [14] Some "Do" examples are not in the code base [`style`, `design`] - Severity: Major
*   **Affected Scope:** [Lines 17-18](../standards/CONVENTIONS.md#L17-L18)
*   **Discrepancy Description:** `GalleryModel.swift`, `presentAlert` internal, `Preferences.sheetOpening` and
    `isWelcomeShown` are target forms (checked).
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "- **Examples.** "Do" and "Don't" come from this code base." → "- **Examples.** "Do" and
    "Don't" come from this code base. A "Do" shows the rule's form: as the code has it, or, where phase 6 has still to
    bring the code there, the name or file it gets (`GalleryModel.swift`, `presentAlert` internal)."

### [15] CV-3.7 gives the accessor the same name as the key constant [`style`] - Severity: Major
*   **Affected Scope:** [CV-3.7, lines 177-181](../standards/CONVENTIONS.md#L177-L181); CV-10.4 (462); CV-11.5 (506)
*   **Discrepancy Description:** `static let sheetOpening = "sheetOpening"` already exists, so a `Preferences.sheetOpening`
    accessor is a redeclaration. This holds for every setting that is not a Boolean.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The rule is (C). Moving the constants into a nested enum keeps "a search for the key finds both".
*   ***Proposed Edit:***
    * CV-3.7: append "The keys' constants live in `Preferences.Key`, so the two names never clash." Do →
      "`Preferences.sheetOpening`, which reads `Preferences.Key.sheetOpening`; `isWelcomeShown` for `welcomeShown`."
    * CV-10.4: "A key exists only as a `Preferences` constant" → "A key exists only as a `Preferences.Key` constant".
    * CV-11.5: "`@AppStorage(Preferences.key, store: Preferences.store)`" → "`@AppStorage(Preferences.Key.…, store:
      Preferences.store)`".

### [16] CV-11.5 does not say which side owns a key a view and its model both need [`style`] - Severity: Major
*   **Affected Scope:** [Lines 506-510](../standards/CONVENTIONS.md#L506-L510)
*   ***AI Suggestion:*** PROPOSE FIX (reads your rule)
*   ***Justification:*** Your "Don't" (`editorFont`) says the mix is wrong. A model cannot use `@AppStorage`, so the
    model is the side that can always do it.
*   ***Proposed Edit:*** "One key is read and written one way in a feature." → "One key is read and written one way in
    a feature: when a view and its model both need it, through the model, which reads and writes `Preferences`
    **(C)**."

### [17] "Soft UI controls start with `Soft`" against the names §3.1 keeps [`style`, `design`] - Severity: Major
*   **Affected Scope:** [Line 134](../standards/CONVENTIONS.md#L134)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Both rules are yours; the exceptions come from your own design system, so nothing is renamed
    that you chose to keep.
*   ***Proposed Edit:*** after "`GlassSlider` → `SoftSlider`." insert "The names DESIGN_SYSTEM.md §3.1 keeps stay:
    `NumberField`, `TextArea`, `ChoiceDropdown`, `RoundCheck`."

### [18] CV-3.2's heading claims every word is SwiftUI's [`style`] - Severity: Major
*   **Affected Scope:** [Line 111](../standards/CONVENTIONS.md#L111)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "**CV-3.2 One word per idea, the word SwiftUI uses.**" → "**CV-3.2 One word per idea:**
    SwiftUI's word where it has one, otherwise the word in this table."

### [19] CV-3.5's verb rules contradict each other [`style`] - Severity: Major
*   **Affected Scope:** [Lines 151-158](../standards/CONVENTIONS.md#L151-L158)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The rule is (C). The exceptions are written out instead of renaming `showInFinder` or the
    `EditCommands` functions.
*   ***Proposed Edit:***
    * First bullet: "`present…` puts something over it (an alert, a card)" → "`present…` puts an alert or a card over the
      sheet".
    * Second bullet → "`report…Error` presents a failure (through `presentAlert`). Two names keep the verb `show`:
      `show…Alert` for a notice that is not a failure (`showNotificationsOffAlert`), and `showInFinder`, Finder's own
      command."
    * Fourth bullet, append: "`EditCommands` functions are pure but named for the key or command they answer (below)."

### [20] CV-3.8 does not say whether its list is complete [`style`] - Severity: Major
*   **Affected Scope:** [Line 183](../standards/CONVENTIONS.md#L183)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** → "**CV-3.8 No abbreviations** except `url`, `id`, `x`, `y` and acronyms that are words of their
    own (`HTML`, `PNG`, `PDF`, `UTF8`, `UTF16`) **(C)**."

### [21] CV-12.5's product-name exception contradicts its "Apple Notes" Don't [`style`] - Severity: Major
*   **Affected Scope:** [Line 564](../standards/CONVENTIONS.md#L564)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "is only a product name (Leaf, Markdown, iCloud)" → "is only a product name that is the same in
    every language (Leaf, Markdown, iCloud)".

### [22] CV-2.1 and CV-2.2 leave the member order open [`style`, `design`] - Severity: Major
*   **Affected Scope:** [Lines 65-84](../standards/CONVENTIONS.md#L65-L84)
*   **Discrepancy Description:** Whether the lists in parentheses set an order (your `GlassSegments` "Do" has `@Binding`
    before `let`); where private nested types and constants go; how CV-2.2's topic MARKs (your `MarkdownEditor` "Do",
    groups from line 147 on) fit the fixed order.
*   ***AI Suggestion:*** PROPOSE FIX (reads your rule)
*   ***Justification:*** This reading fits all four of your examples. The inputs keep their order because it is the
    memberwise initializer's, so reordering them for style would break callers. Your `HTMLToMarkdown` and `MarkdownEditor`
    "Don't"s put nested types and constants first.
*   ***Proposed Edit:***
    * Step 1 → "nested types, private ones too;". Step 2 → "static constants, private ones too;".
    * Step 3: "then the inputs (`let`, plain `var`, `@Binding`, `@Bindable`), then `@State`, `@FocusState` and
      `@AppStorage`;" → "then the inputs (`let`, plain `var`, `@Binding`, `@Bindable`) in any order, since their order
      is the memberwise initializer's, then `@State`, `@FocusState` and `@AppStorage` in that order;".
    * Step 5 → "`body`, then the rest of the type's API (its non-private members);".
    * "A computed property sits with the members it serves." → "A computed property sits with the members it serves,
      even a private one (the one exception to step 6). In a type with MARK groups (CV-2.2), steps 5 and 6 are grouped by
      topic instead, each group holding its topic's members; steps 1 to 4 stay at the top."
    * CV-2.2: "of a type longer than 150 lines" → "of a type whose body is longer than 150 lines".

### [23a] Vague exceptions in CV-10.1, CV-5.3 and CV-5.5 [`style`] - Severity: Major
*   **Affected Scope:** [Line 446](../standards/CONVENTIONS.md#L446); [line 243](../standards/CONVENTIONS.md#L243); [line 258](../standards/CONVENTIONS.md#L258)
*   ***AI Suggestion:*** PROPOSE FIX (CV-10.1 reads your rule)
*   ***Justification:*** Each phrase gets a test a reader can apply. CV-10.1 also stops conflicting with DS-1.5 (Nit N13's
    second half).
*   ***Proposed Edit:***
    * CV-10.1: "except 0, 1, 2 as in "a half", and plain arithmetic." → "except 0, 1, 2 when it halves or doubles, and
      arithmetic on named values (`width - knob`). Values of the look are tokens instead (CV-10.3)."
    * CV-5.3: "Unless it is plain cleanup, a trailing comment" → "Unless it removes Leaf's own temporary or leftover
      files, a trailing comment".
    * CV-5.5: "a `guard` with a plain outcome" → "a `guard` that returns, throws or reports".

### [23b] The other judgment words [`style`] - Severity: Major
*   **Affected Scope:** "large action" (294), "one short sentence" and "what a check needs" (390), "not plain from its
    name", "not obvious" (408-409), "the best of the copies" (644)
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** Line 16 says a rule is checked by reading the code, and the cleanup plan's phase 4 keeps "rules
    no script can check" in the standards. Whether a comment says something its name does not, or a log line is short,
    takes a reader's judgment by nature, and the document already says so.

### [24a] Cleanup notes inside rules meant to last [`style`, `structural`] - Severity: Major
*   **Affected Scope:** lines 60-61, 251, 259, 267-269, 340, 410, 571-572, 643-644, 671-673
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Marking these notes separates them from the rules without moving a dozen passages.
*   ***Proposed Edit:*** new preamble bullet: "- **Notes for the cleanup.** A sentence that names a phase of the cleanup
    or a count from the inventory (CV-1.5, "Phase 6 reads all 88", "102 places", the note above §14's table) is a note
    for the cleanup, not a rule; it goes when phase 6 ends."

### [24b] Line numbers have gone stale [`design`, `structural`] - Severity: Major
*   **Affected Scope:** every `file:line`
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** Lines 17-18 pin every "don't" to the inventory's commit `b63dfe8` on purpose, so
    `MarkdownEditor.swift:1449` is right at that commit. Item 24a's bullet covers their removal.

### [25] Words with several meanings [`style`] - Severity: Major
*   **Affected Scope:** lines 121, 207, 224, 345, 436, 551-552, 565, 636
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** "The owner" then means only the person. "Field" stays only for text fields (513, 522).
*   ***Proposed Edit:***
    * 121 "a callback the owner passes" → "a callback the caller passes".
    * 345 "removed when its owner goes" → "removed when the object that holds it goes".
    * 207 "a value type's fields may be" → "a value type's stored properties may be".
    * 436 "A field's comment" → "A stored property's comment".
    * 224 "returns nil when the key is not its case" → "returns nil when it does not handle the key pressed".
    * 636 "nil as the "after" means the key is not this command's case" → "nil as the "after" means the command does not
      handle that key".
    * 551-552 "and for key names (`key.*`)" → "and for the names of keyboard keys (`key.*`)".
    * 565 "Key names (Esc, Tab, Return)" → "The names of keyboard keys (Esc, Tab, Return)".

### [26] CV-13.3's "subject" has two senses, and its examples contradict the literal reading [`style`] - Severity: Major
*   **Affected Scope:** [Lines 585-586](../standards/CONVENTIONS.md#L585-L586)
*   ***AI Suggestion:*** PROPOSE FIX (reads your rule)
*   ***Justification:*** The new wording keeps both of your examples as they are.
*   ***Proposed Edit:*** "**CV-13.3 A test's name is a sentence about its subject,** in the present tense, subject first:
    active, or passive when the subject is the thing tested." → "**CV-13.3 A test's name is a sentence in the present
    tense** that starts with what it is about, the code tested or the input it gets: active when that acts
    (`saveKeepsCreationDate`), passive when something is done to it (`invalidUTF8IsRefused`)."

### [27] What a (C) mark covers, and whether (C) rules apply now [`style`, `structural`] - Severity: Major
*   **Affected Scope:** lines 5-7
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** included in item 2a. The two spellings stay: a search for "(C)" finds both, and the scope
    sentence covers the title case.

### [28a] Wrong reference, a rule written twice, the request ticket [`structural`, `style`, `design`] - Severity: Major
*   **Affected Scope:** CV-4.5 (215-216); CV-5.6 (264-265); CV-7.6 (355-356)
*   ***AI Suggestion:*** PROPOSE FIX (CV-7.6 reads your rule)
*   ***Proposed Edit:***
    * CV-4.5 → "**CV-4.5 In tests,** helpers are `private`, except the shared ones of CV-13.6."
    * CV-5.6 → "**CV-5.6 Return values** are documented as CV-9.6 says, never twice: not a summary that says "Returns
      whether…" and a `- Returns:` that says it again **(C)**." CV-9.6, your rule, stays the one statement.
    * CV-7.6: "and after each `await` checks a request ticket or the id before it assigns." → "and after each `await`
      checks before it assigns: `Task.isCancelled` when it cancelled the previous task (CV-7.7), otherwise the id or a
      request ticket (a counter the model raises with each request and compares after the await)."

### [28b] CV-1.3 repeats CV-4.1; CV-5.7 repeats §14 [`style`] - Severity: Major
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** CV-1.3 points to CV-4.1 ("(CV-4.1)", line 46) rather than stating a second rule. §14's table
    has no row for coordinated file operations (lines 646-667), so CV-5.7 repeats nothing.

### [29a] §14's rows have no ids [`structural`, `design`, `style`] - Severity: Major
*   **Affected Scope:** [Lines 646-667](../standards/CONVENTIONS.md#L646-L667)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** add an "Id" column, CV-14.1 to CV-14.20, top to bottom. "CV-14" in CV-4.1 stays (it means the
    section).

### [29b] Rules inside bullets have no id [`structural`] - Severity: Major
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** Each sits inside a numbered rule (CV-5.2, CV-10.4, CV-12.5, CV-13.5), so the drift report can
    cite that id.

### [29c] Rules without a Do or a Don't [`structural`] - Severity: Major
*   ***AI Suggestion:*** PROPOSE FIX, for the four with an example that could be checked in the inventory or the code
*   ***Proposed Edit:***
    * CV-4.3: "- Do: `public private(set)` in `MarkdownEditor` (:18) and `Autosaver` (:11)."
    * CV-6.2: "- Do: a reminder that cannot be shown is logged, nothing more (`ReminderClock.swift:127`)."
    * CV-7.8: in item 12.
    * CV-13.9: "- Do: `EditCommandsTests.run` (:15). - Don't: positions found with `range(of:)` (`TagTests.swift:278`) or
      hard-coded (`EditorTests.swift:407`)."
    * CV-6.1, CV-6.3, CV-11.2: no example found that could be checked; left as they are.

### [29d] Examples are written five ways [`structural`] - Severity: Major
*   ***AI Suggestion:*** CONTEST
*   ***Justification:*** Each form fits its content: a table for renames (CV-3.2), a code block for a pattern (CV-2.3,
    CV-5.3), bullets elsewhere. None of them makes a rule harder to read.

### [N2a] Line 508's "(CLAUDE.md)" does not name what it backs [`structural`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "`notesFolderPath` uses the standard domain on purpose (CLAUDE.md)." → "`notesFolderPath` uses
    the standard domain on purpose: launch arguments land there (CLAUDE.md, "Working on the owner's Mac")."

### [N6a] "Step aside" and "an alert to the app that was in front" [`style`] - Severity: Nit
*   **Affected Scope:** [Lines 299-301](../standards/CONVENTIONS.md#L299-L301)
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "Never step aside with `NSApp.hide`: it hides the notes' own windows. The sheet hands the
    keyboard to `lastOtherApp`, an alert to the app that was in front." → "Never step aside (give the keyboard back to
    another app) with `NSApp.hide`: it hides the notes' own windows. The sheet activates `lastOtherApp`, the last other
    app that was active; an alert activates the app that was in front when it appeared."

### [N7] CV-11.3 "one way" then three; how the accent is written [`style`, `design`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** title "A model reaches a view one way." → "A model reaches a view one way for each case."
    "Screens read the accent through `Look`, never `Accent.shared` **(C)**." → "Views and components read the accent
    through `Look`; only the accent chooser (`GradientSwatches`) reaches the model, to change it **(C)**." Don't, append:
    "`GlassTextButton` (`GlassControls.swift:439`)."

### [N8] Background vs person-started; what "reported" means [`style`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** CV-6.2 "what runs without a click" → "what runs without the person asking (a click, a key, a
    menu item)". CV-6.4 "A change Leaf drops is logged and reported." → "A change Leaf drops is logged and reported as
    CV-6.1 and CV-6.2 say."

### [N9] CV-1.3's "one `extension` per file" against CV-2.3 [`style`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "one `extension` per file" → "one `extension` of the type per file, plus the conformances that
    part needs (CV-2.3)".

### [N13] "A `static let` in the type" does not compile in a generic type [`design`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** CV-10.1 and CV-10.7, after "`static let`" add "(a computed `static var` in a generic type, where
    Swift allows no stored one)".

### [N14] CV-4.1's `fileprivate` condition reads the wrong way round [`design`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "`fileprivate` only where an extension in the same file needs the member" → "`fileprivate` only
    where another declaration in the same file needs the member".

### [N16] EditorTests' isolation; why CV-7.2 writes both words [`design`] - Severity: Nit
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** CV-7.1 "The app target and Editor are main-actor by default" → "The app target, Editor and
    EditorTests are main-actor by default". CV-13.8 "goes on a package suite that needs it" → "goes on a package suite
    that needs it outside EditorTests". CV-7.2, after "both words written" add ": with approachable concurrency, on in the
    app only, a plain `nonisolated async` runs on the caller's actor".

### Declined Nits
| # | Finding | Why declined |
|---|---|---|
| N1 | Rule titles are bold paragraphs, not headings | Format, not a clearer rule; the section anchors that CLAUDE.md and DESIGN_SYSTEM.md link stay as they are |
| N2b | Links to other documents written in different ways | Wording taste |
| N3 | No marker for rules a script can check | Phase 4 decides which rules a script checks; it changes no rule |
| N4 | The arrow → is never defined | Wording taste; each use reads plainly where it is |
| N5 | "Don't" is a label and an imperative | Wording taste |
| N6b | "next pass", "takes the keyboard", "goes", "if it shows", "has one home", "brings it to the rule", "how a button answers", "the owner's ladder" | Wording taste |
| N10 | CV-9.3's list omits forms the code uses | The list is closed on purpose; those comments are phase-6 items, not gaps in the rule |
| N11 | "initialiser" next to "localized" | Wording taste |
| N12 | The zsh `log` tip | Neither clarifies a rule nor removes a contradiction |
| N15 | DESIGN_SYSTEM's `bordered`, `prominent` against CV-3.1 | The fix is in DESIGN_SYSTEM.md; carried to its review |
| N17 | CV-9.2's "same commit" cannot be checked in the code | It can be checked in the diff, which phase 6 reviews per item |

---

## Earlier-stage findings not in this list

Stages 5 and 6 had no resolve step, and these of their findings are not in Stage 7's. None is handled here; say if any
should be.

- **Z5-1 (Major, data):** CV-12.5's LeafCore bullet would let backup and conflict-copy names follow the UI language, but
  `Backups` finds backups by the fixed `"Leaf Backup "` prefix. Names that code reads back or an ADR fixes need an
  exception.
- **Z5-3 (Major):** most of CV-5.7's coordination helpers already exist; only the four `.forDeleting` sites are by hand.
- **Z5-10 (Nit):** CV-7.6 forces a model class for SettingsView's two one-off tasks.
- **C6-8 (Major):** CV-5.3: `try?` cleanup inside an action the person started.
- **C6-10 (Major):** CV-6.5: why `RunLoop.main.perform` frees the main actor where a main-queue block does not (N6a
  covers its terms).
- **C6-12 (Major):** CV-9.1: are `@Test` functions exempt from "every non-private member has a `///`"?
- **C6-14 (Major):** CV-12.1 and CV-12.5: how a model's localized `String` reaches a view.
- **C6-N4, N5, N10, N12 (Nits):** `dismiss` vs `onDismiss`; case-sensitive key search; `pressDepth` and `AnchorView`
  being private; which builds CV-15.2 means; CV-7.5 under a non-isolated `deinit`.
