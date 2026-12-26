# Audit progress

## Cleanup of 2026-10-27

- Branch `cleanup/2026-10-27`, baseline tag `pre-cleanup-2026-10-27` (606a1e8). Plan and phase status:
  `CLEANUP-2026-10-27.md`.
- Phase 0 done (2026-10-27): 406 package tests green, Debug build 0 warnings, lint, headers and translations clean;
  format and lint hooks in `.claude/settings.json`; egm reports go to `docs/egm`.
- Phase 1 done (2026-10-27): `INVENTORY-2026-10-27.md`, read only, no code changed. Largest splits: 236 spacing and
  padding literals with no token, three forms of view pieces, four ways a failure is handled, two styles of boolean
  names. Section 3.1 lists three storage-rule breaks in LeafCore (a dropped journal entry, an overwritable one, a note
  sealed elsewhere written back plain), left for the owner because they are bugs, not style.
- Bugs found on the way (2026-10-28, the owner's rule now in the plan): the three storage bugs and the Copied label
  fixed test-first on `fix/storage-2026-10-28` from `main` (003431a, 5b798f9, ce663bf, 7890087, docs 782f439) and
  merged into this branch. Checks: 411 package tests, the release performance tests, 33 of 33 UI tests, Debug build
  without warnings, lint, headers, translations; installed. Merged into `main` with the owner's permission
  (2026-10-28).
- Three more inventory findings that can lose data, under the same rule, on `fix/data-2026-10-28` (3480303 the gallery
  hands the open note's place to no other note, 839313c nothing typed while the folder changes is lost, 553bed8 the
  last note is held while it opens; changelog 2a5312d). App layer, so no unit test can hold the gaps open (as DS-11);
  411 package tests, 33 of 33 UI tests, the other checks clean; installed; merged into `main` (the owner's
  permission) and into this branch. Not pushed.
- Phase 2 done (2026-10-28): the owner answered 14 rounds of questions (in Russian, with counts and examples from the
  inventory). Written: `docs/standards/CONVENTIONS.md` (code, rules CV-1 to CV-15) and `docs/standards/DESIGN_SYSTEM.md`
  (tokens, components, words, checking a screen; rules DS-1 to DS-5). Details the owner left to Claude are marked (C)
  for review in phase 3. CLAUDE.md's Status history moved verbatim to `docs/HISTORY.md` (the owner's choice); its rules
  went to CLAUDE.md's new sections (product decisions, storage, security, editor, the owner's Mac) or to the standards,
  without duplicates. CLAUDE.md went from 50 KB to 29 KB: the safety rules stay in the file every session loads. Docs
  only, no code changed.
- Phase 3 done (2026-10-29): Goldfish reviews (Stages 5 to 8) of `CONVENTIONS.md` (reports in `docs/egm/`) and
  `DESIGN_SYSTEM.md` (`docs/egm/design-system/`); the owner accepted 38 and 34 fixes, decided the escalations and had
  both Stage 8 reports fixed. The design system's accessibility behaviours, a contrast floor and keyboard focus wait in
  its §6 "After the cleanup"; the literal-to-token mappings moved to phase 5 of the plan; the four swift-format rules
  join when phase 6 ends; CV-7.7 decides a button's awaited work and writes are never cancelled; a declared `T!` counts
  as a force unwrap. No escalation is left open. The design system's Z5-3 and Z5-4 stay as they are at the owner's
  word; its other Stage 5 findings were not taken up. Docs only, no code changed.
- Phase 4 done (2026-10-30): `Look` and `Font` moved into `App/Look.swift` (0345e31) and gained every token
  DESIGN_SYSTEM.md §2 names, with `EditorLook` in the Editor module and `GalleryView.placeWidth` (1a2f680); no view uses
  them yet, so nothing looks different. `scripts/check-design.sh` checks 84 rules a script can (literal visual values
  beside the tokens, code patterns, retired names, and the words of the catalog, the Services strings and the Apple
  Events description) and runs in CI; it reports only until phase 6 ends. First run: 1864 findings, 770 of the design
  system and 1094 of the conventions; the largest are CV-12.4 (no translator comment) 287, DS-2.1 (spacing) 221, DS-2.5
  (colour) 182, CV-3.1 (Boolean names) 151, CV-3.3 (type names) 113 and CV-5.3 (`try?`) 102. A value named as a `static
  let` passes (DS-1.5). Not scripted: CV-4.2, whose own "Do", `FindModel`, kept its state settable; the owner decided
  (2026-10-30) that state a view edits through a binding may be `var` and what a model works out itself is
  `private(set)`, checked by reading, so `FindModel`'s `current`, `total` and `isBroken` become `private(set)` in phase
  6. The owner confirmed that a value named as a `static let` passes.
- Phase 5 done (2026-10-30): the drift report against `docs/standards/` (`docs/egm/2026-10-30_DRIFT_REPORT.md`;
  clean builds of the package and the app have 0 warnings) and `BACKLOG-2026-10-27.md`: 348 items in the plan's order
  (tokens, the shared components, the screens, the words, code patterns by module), 108 marked for the owner to look
  at, 16 marked as bugs. At the owner's word the 74 `try?` and 26 force unwraps outside the tests were read for paths
  that save, move or delete a note or decide whether to overwrite. Those are kept out of the backlog in its section 0.
  - Seven can lose text, move a note against the person's wish or put text in the wrong place: the journal folder
    listing at launch and an unreadable journal entry, whose text the note's next save writes over; a renewal failing
    when a self-deleting note is put back, which trashes it again; the picture walk stopping on an error, found on
    the way, so pictures a note still links to go to the macOS Trash; entries not retargeted when a note moves; the
    order of parked entries; a backup silently leaving a file out.
  - 36 `try?` and 10 force unwraps on such paths keep the data when they fail, by Claude's reading, for the owner to
    decide.
  - The owner's word (2026-10-30), on the cleanup branch:
    - The seven go on `fix/data-2026-10-30` from `main`.
    - The 36 `try?` and 10 force unwraps are backlog items under their modules, a comment or a `do`/`catch` each. The
      backlog now has 355 items, 106 to look at.
    - DS-1.4 (every command has a place in the sheet) moved to DS-6.7 in "After the cleanup": no new UI during the
      cleanup.
    - DS-3.21 now says it is about menus, so the gear of Settings → General stays, and `check-design.sh` checks menus
      only.
- The data bugs of phase 5, under the plan's rule (2026-10-30), on `fix/data-2026-10-30` from `main`, a failing test
  first and one commit per bug. Merged into `main` and into this branch with the owner's word; not pushed.
  - The seven of the backlog's section 0 (0fbee6a, 4a46114, a223b07, a496f65, d218e14, a2c4515, d09110f, docs 8713224).
  - At the owner's request, a move stopped by an unreadable journal entry names the file and says to move it away
    (440f6d5).
  - A code review of the branch in a fresh subagent (correctness only) found one way to lose text, older than the
    branch: a restore that failed partway left the note in view saving into the trash. Fixed (6175986), with two
    smaller ones the fixes had left: older entries winning while a newer one waits (f8287d0), and an entry removed
    since the listing counting as unreadable (a7c8138).
  - Left for the owner (a backlog item): one unreadable folder under the notes now stops every backup, and a failed
    daily backup shows only in Settings.
  - The three storage rules, and the restore rule, carried into the reorganised CLAUDE.md.
  - Checks: on the branch, 421 package tests, the release performance tests, 33 of 33 UI tests (before the review's
    fixes), a Debug build without warnings, lint, headers, translations. After the merge, on this branch: 421 package
    tests, a clean Debug build without warnings, lint. Installed.
- Phase 6, first session (2026-10-30). Before the first item, the UI tests on the restore fix: 33 of 33 (the first 7
  failed on keystrokes that never reached Leaf in the full run and passed run again alone).
  - The backups item first, at the owner's word (38cd047): an exception to CV-6.2, a failed daily backup says so once a
    day as the sheet opens, naming the folder. Its review found a stale failure and a lower-case start, both fixed.
  - Section 1, tokens, done: icon tiles (ad83860), menus' motion (227bc1b), press and hover (d5971e0), the soft states
    drawn once (16edab7), `SheetToolbar` (4ff16a3). Each reviewed (correctness only); `check-design.sh` 1863 → 1813.
  - Checks: 421 package tests, 34 of 34 UI tests, a Debug build without warnings, lint, headers, translations.
    Installed. Next: section 2, the shared components.
- Phase 6, second session (2026-11-03).
  - Section 2.1 done: `GlassControls.swift` split into one file per component of DESIGN_SYSTEM.md §3.1 (55787ab to
    c0d93bf), the `Glass…` controls renamed `Soft…`, `Accent` renamed `AccentModel`. No visible change; each move
    compared line by line with what it removed.
  - From 2.2, the items with no visible change: `staysPressed` (d90a280), `MenuEvents`' Esc and `decide(_:)` (d0ffaf1).
    Each item reviewed (correctness only), no findings; `check-design.sh` 1813 → 1681.
  - Checks: 421 package tests, 34 of 34 UI tests, a Debug build without warnings, lint, headers, translations.
    Installed. Next: the rest of section 2.2, most of it marked for the owner to look at.
- Phase 6, third session (2026-11-03).
  - Section 2.2 done, one item per commit (81665aa to 9559546): `MenuPanel`, `MenuRow`, `SoftField`, `OverlayCard`,
    `ScreenCard`, `SettingRow`, `ShortcutRecorder`, `MessageLine`, `EmptyState`, `TileMark`, and every component's
    tokens. The gallery's and the table's `MenuPanel` items were done with it. Leftovers became section 2.3 (591951c).
  - Each item reviewed (correctness only): two findings, neither taken (see HISTORY.md); `check-design.sh` 1681 → 1461.
  - Checks: 421 package tests, 34 of 34 UI tests, a clean Debug build without warnings, lint, headers, translations.
    Installed. Next: section 2.3, then section 3, the gallery first.
- Phase 6, fourth session (2026-11-03 to 11-04).
  - Section 2.3 done (20e1460 to f8bf09d) and section 3.1, the gallery, done (502ae11 to 7366619), one item per
    commit; LeafCore's day (`TimeInterval.day`) done with it, and a bug a review found fixed (Create and Move).
  - Reviews: `/code-review` (correctness only) on each item until the review agents hit the 5-hour usage limit; the
    last ones checked by reading the diff and, for the view pieces, by the gallery's UI tests. `check-design.sh`
    1461 → 1196.
  - Checks: 421 package tests, 35 of 35 UI tests (the new mode-switch test among them), a Debug build without warnings, lint, headers, translations.
    Installed. Next: section 3.2, the note in the sheet.
- Phase 6, fifth session (2026-11-04).
  - The owner's requests first: a fresh review of 502741d to 7366619 (nothing in the range, one older gap fixed,
    bbd34f2); the place switch made a crossfade, DS-2.15 first (49c9202 to 0013e6d); a data bug found by the second
    review fixed on `fix/gallery-place-2026-11-04`, test first, reviewed, waiting for the owner's word.
  - Section 3.2: the find bar, the outline, the More menu and the table's model (ad64604 to 0cbd469).
  - Checks: 421 package tests, 35 of 35 UI tests in one run, a Debug build without warnings, lint, headers, translations.
    Installed. Next: the rest of section 3.2, from the table menu's strings.
  - Waiting for a review in a fresh subagent (the owner's rule of 2026-11-04: the review agents hit the usage limit,
    and these got no subagent review): 0013e6d (an overtaken opening of the gallery), 69b8fdc and 3b6e439 (the data
    fix branch's last two, merged into `main` with 2e44fb3), b0bfd44 (the find counter's format), 10b8a75 (the find
    fields' focus), 6f62383 (`onDismiss`), 986f579 (`NoteInfoModel` moved), b4fdba5 (the outline on `MenuPanel`,
    `MenuRow`'s `keepsIconRoom` and `indent`), f52428f (the statistics line's format and catalog entry), d62239a (the
    outline's clicks through `MenuEvents`), 4bde3bc (the More menu's place), 8e73005 (the statistics' concurrent
    count), 0cbd469 (`TableControlsModel`). The merge 7a42038 changed only CHANGELOG.md and CLAUDE.md.
  - Reviewed in a fresh subagent at the start of the sixth session (2026-11-04): eleven clean; two findings in
    0013e6d (an opening overtaken by a switch that is not an opening never showed the gallery; an opening still
    reading when another folder opened showed it empty), fixed in 499cbac, which has its own review.
- `fix/gallery-place-2026-11-04` merged into `main` (2e44fb3) and `main` into this branch (7a42038), at the owner's
  word (2026-11-04): 421 package tests, a Debug build without warnings, lint; installed.
- Phase 6, sixth session (2026-11-04). Began with the review of the fifth session's waiting items (two findings,
  fixed in 499cbac and, after its own review, 1e32b62). Then section 3.2: the table menu's strings (022b63d), and the
  encryption views: fields, messages, files, names, the card on `OverlayCard` (a503710 to 80a8e62); then
  `SheetController`'s helper types, its window delegate and `slidingOut` (e794951 to b983c87). Reviewed clean in fresh
  subagents: 022b63d, a503710, 81d8aba, df304c0, b30b120, a42c299, ed4e24e, 80a8e62. A review found an exposure bug
  outside its commit (an unlock still running as the sheet hid opened the note behind it): fixed test first on
  `fix/unlock-after-hide-2026-11-04` (7033f83, in the worktree `../Leaf-fix-unlock`), its UI test failing without
  the fix; it waits for a review and the owner's word before `main`.
  - Stopped at the usage limit (the owner's rule). Waiting for a review in a fresh subagent: 1e32b62 (its review
    stopped at the limit), e794951, 6f2370b, b983c87 and, on its own branch, 7033f83.
  - Checks: 421 package tests, a Debug build without warnings, lint, headers, translations; the UI tests of the
    gallery, the find bar, the outline, the fonts and encryption run per item. Installed.
- Phase 6, seventh session (2026-12-03 to 12-04). Began with the review of the sixth session's waiting items in fresh
  subagents: e794951, 6f2370b and b983c87 clean; 1e32b62 two findings, fixed in c517687 (Back from Settings gives way
  to a hide) and eb6de08 (`NoteStore.holdsNotebook`, nested notes folders); 7033f83 three findings, fixed on its branch
  in 1dbe78a, whose own review found two more, fixed in 40561e4 (test first) and e7c2e27. Then the rest of section 3.2,
  one item per commit: `SheetController` (aa2f211 to dcdba2c), the alerts (eabcdb7 to 850f14f), Export and Links
  (ca19f7b to 7dab8d9), the notes part (91e4f6d to 8817a1e), Gallery, Encryption and SelfDelete (480f9b4 to
  ce66d49). Section 3.2 is done.
  - Every item reviewed in a fresh subagent (six reviews, correctness only); nothing waits. Findings fixed: two minors of
    the fourth review (d5f2a4e, the notice's style; 7249c9a, the missing note's reason named the archive wrongly).
    Deferred minors: with no last app known, the Finder fallback raises a Finder window over one in use (e9c2b0a); a
    pin landing during an unlock makes it quietly not open (e7c2e27, no data risk); after a save panel left Leaf
    active, `hide()`'s handover can race the app a link opened (older than this session).
  - Looks: the slide's speed checked by the owner (made faster, then "Right speed"); at the owner's word ("you can
    check") Claude checked the link alerts (09de231), the `file:` link (ada8bf3) and the missing-note alert (532322e)
    in a Debug build on a temporary folder, by screenshots and posted ⌘-clicks.
  - `fix/unlock-after-hide-2026-11-04` (7033f83, 1dbe78a, 40561e4, e7c2e27; worktree `../Leaf-fix-unlock`): reviewed
    clean, 424 package tests; waits for the owner's word before `main`. Merged into this branch, its `sheetShown`
    becomes `isSheetShown` and `lockModel.busy`/`problem` become `isWorking`/`showProblem`.
  - Checks: 423 package tests, a Debug build without warnings, lint, headers, translations. UI tests not run this
    session. Installed.
- Known issues, before section 3.3 (2026-12-04, the owner's request). On this branch: the end of a slide out turned
  round (98a1980); the keyboard to the app with the frontmost window rather than the Finder (866b06d); an opened
  link's app keeping the keyboard (9f5c6ce); a gallery read that overlapped the replay of unsaved text (b4038da,
  c812237; the backlog item of 2026-11-04). On `fix/unlock-after-hide-2026-11-04`: a pin crossing an unlock, in both
  orders (69522e2, ae990dc, 4936ea5), and an unlock counting a note written plain since as sealed (ef11397).
  - Reviewed in fresh subagents (reviews 7 to 9), nothing waits. Fixed from them: ae990dc (important: in the other
    order, what was typed went unsaved), c812237, ef11397 (its test failing first), 4936ea5.
  - Store tests: `anUnlockRedoneOnAPinnedVersionKeepsThePin` (fails when the older version opens) and
    `aLateUnlockLeavesAPlainNoteSaveable`. The app-layer fixes have no unit test, since the package tests cannot reach
    `SheetController`: built, reviewed, and `appInFront` run on its own. UI tests not run.
  - Deferred minors: an invisible or 1×1 window of a regular app above the front window would take the keyboard
    (866b06d); with Leaf active after a save panel, a link handler that opens in the background, or Show in Finder of
    a file deleted since the gallery listed it, leaves Leaf active with no window (9f5c6ce).
  - Found, older: own keys lost when they cross a save, a rename or the lock after hiding, and a lock after hiding
    that the sheet's return leaves half done. Both in the backlog's section 0, for their own fix branch.
  - The fix branch merged into `main` (51d00b8) and `main` into this branch, at the owner's word (2026-12-04): its
    `sheetShown` became `isSheetShown` and `lockModel`'s `problem` became `showProblem`; 427 package tests, the app
    and the UI tests build. Its UI test (an unlock still running as the sheet hides) not run since the merge.
  - Checks: 423 package tests, a Debug build without warnings, lint, headers, translations. Installed. Next: section
    3.3, Settings.
- Known issues, second pass (2026-12-04, the owner's request "first fix any known issues"). On this branch (51847ff):
  the keyboard skips clear windows and ones under 50 points, and Show in Finder of a file gone beeps and keeps the
  sheet. On `fix/own-keys-2026-12-04`, from `main` (fba52ba..3f0b26d; merged at the owner's word, d66f883), the two older bugs of section 0: Leaf's own
  keys lost when their change crossed a save, a rename or the lock after hiding, and the lock after hiding left half
  done. The writes of a note now take turns (`Autosaver.inTurn`): the own keys' changes in the sheet and in a note's
  window, the lock after hiding (`Note.locked()`, shown with no await after its checks), Encrypt and Remove
  Encryption; a rename takes only the place, a reload only an unchanged note.
  - Reviewed in fresh subagents (reviews 10 to 15). Fixed from them: Remove Encryption overtaken by the lock after
    hiding (a regression of the branch) and reloads that assigned after checking only the id (ca79789); a window's
    `settle` that could spin on a failed save, a dropped reload never read again (8005c65); a closed window still
    taking an outside edit as the base (9497548; set as it starts closing, 9cbe77f; closes counted, 3f0b26d).
  - Tests first: `Autosaver` (a save waits for another write, a write waits for the save, a failed write is no failed
    save) and `aNoteLockedInTheSheetLeavesNoPlainTextInTheStore`, each seen failing. The app-layer changes have no
    unit test (the package tests cannot reach `SheetController`): built, reviewed.
  - Left: a link handler that opens in the background still leaves Leaf active with no window, after a save panel
    (no signal tells it from an app still launching, and a timed hand-back brings back the race of 9f5c6ce). Deferred
    minors: after a failed save, Open as Sticky Note may skip the rename (the window renames it when it closes); the
    lock's `!hasUnsavedChanges` cannot see a save queued behind its own turn (unreachable today: the sheet is hidden).
    Older, found by reviews 13 and 15, in the backlog's section 0: a gallery pin of a note still opening, `open`
    leaving `pendingDisk`, and Open in the Sheet dropping a window whose last save fails.
  - Merged `main` into this branch (the lock after hiding takes `isSheetShown`; a reload's read error stays logged).
  - Checks: 430 package tests (431 here after the merge), Debug builds of both branches without warnings,
    lint, headers; the UI tests of the lock after hiding (both) and of the labels passed on the fix branch.
- Encrypted notes redone (2026-12-04/05, the owner's request: Leaf showed a password and a hint they never set). The
  cleanup's freeze on features is lifted for this work only. Design and plan approved by the owner
  ([spec](../superpowers/specs/2026-12-04-encrypted-notes-unlock-methods-design.md),
  [plan](../superpowers/plans/2026-12-04-encrypted-notes-unlock-methods.md), [ADR-0019](../adr/0019-encrypted-notes-touch-id-and-own-passwords.md)).
  On `feature/encrypted-notes-2026-12-04`, from this branch: a key per note with its openings in the block (version 2),
  `NoteStore.changeLock`, `NoteEnclave` (an enclave key per Touch ID note), the lock showing only the ways a note
  opens, the one-time Touch ID card, Change Password…, Settings → Encrypted Notes.
  - Tests first: the version 2 block (16 cipher tests, a software P256 key standing in for the enclave), the store
    (4 new), the UI tests `testAHintShowsOnlyAfterAWrongPassword` and `testChangingThePasswordLocksOutTheOldOne`,
    each seen failing; the two older encryption UI tests pass unchanged.
  - The owner checked Touch ID by hand (2026-12-05): the default path, Both and Change Password, "all as described";
    the file and the log confirmed it (version 2, a password and an enclave opening, a cancel as `LAError` −2).
  - Reviewed in a fresh subagent (2026-12-05): ready with fixes, no critical findings. Fixed, each test seen failing:
    a Touch ID key the reader would skip is refused before anything is sealed (a31749e,
    `anEnclaveKeyTheReaderWouldSkipIsRefusedBeforeAnythingIsSealed`); Change Password finishes when the sheet hides
    meanwhile, and the note locks after it (15d408f, `testAPasswordChangeRunningAsTheSheetHidesIsStillWritten`;
    `-testingUnlockDelay` is now `-testingPasswordDelay`). Deferred minors: the enclave key made on the main thread;
    a damaged version 2 block shows a lock with no word why; a Both note on another Mac says it opens only on the
    first; Settings on a Mac without a sensor still say "Touch ID notes"; the reader takes only the first enclave
    opening; no fixed version 1 block from ADR-0018's code in the tests; the spec and plan still describe a random Mac
    identifier; the one-time Touch ID card is marked shown before the encryption succeeds.
  - Checks: 443 package tests, the 39 UI tests, Debug build without warnings, lint, headers, translations.
  - Merged into this branch at the owner's word (2026-12-05, ae8a7dd); 443 package tests and the build pass here.
- Phase 6, the backlog's section 0 (2026-12-05): its three open data bugs, under the plan's rule for bugs, on
  `fix/data-2026-12-05` from `main`. A gallery pin, colour or Delete When Unused of a note still opening waits for it
  to show (0ea3ea6, d87d5d1, e85d939); Open in the Sheet waits for the window to close, saved, and keeps the note held
  (141db19, 50680bb); a reader takes only the version it was answered with as the base (4d70f67, fca7ead; 8ca768f
  undone). The first review found a note opened in the sheet while it opened into its own window, fixed too
  (7146027). Changelog and CLAUDE.md 46f26bc.
  - Tests first, each seen failing: `anOpenBetweenAReadAndItsAcceptLeavesTheReadVersionTheBase`,
    `aReaderTakesOnlyTheVersionItRead`, and the UI tests `testAPinOfANoteStillOpeningKeepsAnEditMadeElsewhere`,
    `testOpenInTheSheetWaitsForTheWindowToClose`, `testANoteOpenedInAWindowWhileItOpensIntoTheSheetStaysThere`
    (`-testingOpenDelay`, `-testingCloseDelay`, `Preferences.testingPause`).
  - Reviewed twice in fresh subagents: the branch (R1 to R5, fixed), then the fixes (no regression). Two older bugs it
    found are in the backlog's section 0: a file without an `id` opened in the sheet and a window at once, and an
    open that is not shown moving the base of the editor that shows the note. Deferred minors: the hold in
    `moveToSheet` names the path before the window's rename; `switchTo`'s window check compares paths only; a pending
    version's plain text outlives `lock` and `forgetUnlock` in memory.
  - Checks: 432 package tests, 37 of 37 UI tests, Debug build without warnings, lint, headers, translations.
  - Merged into `main` at the owner's word (1eac257) and into this branch (1457fc1; CLAUDE.md's new rule moved into
    "Storage and data rules"): 445 package tests, 42 of 42 UI tests, Debug build without warnings, lint, headers,
    translations; installed. Not pushed.
- Known issues, third pass (2026-12-05, the owner's request "go through all remaining bugs and issues, fix them one by
  one in the correct order, and verify each fix"). Scope as in the first two passes: section 0's bugs, the deferred
  minors of the reviews, and the backlog's `[bug]` items; the style items of sections 1 to 5 stay for phase 6. Order:
  data, then security, then bugs, then looks. Data items on a fix branch from `main`, the rest here. Ticked when
  committed and checked; reviewed in fresh subagents by group.
  - [x] 1. A `store.open` that is not shown moves the base of the editor that shows the note (section 0).
  - [x] 2. A note without an `id` opened in the sheet and in its window at once (section 0).
  - [x] 3. `switchTo`'s window check compares paths only: a window that renamed its file; New Note reusing the name
    of a window's file deleted outside, and `captureNewNote` dropping the text.
  - [x] 4. `moveToSheet` holds the path from before the window's rename.
    Items 1-4 on `fix/one-place-2026-12-05` (cceead1, 655d2bf, 5471f9e): every reader waits while the note is held,
    finds it where it shows, then holds it. UI tests first for 1 and 2 (`checkOneReaderAtATime`, with and without an
    id). Rulings: no test for 3 (New Note in the same minute as a window's file deleted outside: a test on the clock)
    or 4 (the gap cannot be reached from a UI test). Reviewed in a fresh subagent: nothing Critical or Important, no
    deadlock, one hold released on every path. Re-graded by effect, three of its minors could drop an edit and were
    fixed test first (99c1391): Open in the Sheet pressed twice (`testOpenInTheSheetPressedTwiceKeepsWhatIsTyped`, it
    lost what was typed), a pin from the gallery as the note opens (`testAPinMadeAsTheNoteOpensStays`, the pin was
    lost; `-testingChangeDelay`), and Sticky Note chosen twice while the note opens (no test: the two reads land
    milliseconds apart; it stops when the note is held). The gallery's archive holds the note too. Deferred minors:
    `openInWindow(summary)` does not check `self.store === store` after its wait (Stickies :45); `openHeld` does not
    wait (a folder switch plus a link); `settleNotes` waits only for windows (a notebook deleted while one of its
    notes opens into the sheet); `checkOneReaderAtATime` passes either way if the Sticky Note click misses, and the
    no-id "one place" check runs only on the window branch. Checks: 41 of 41 UI tests, package tests, lint, headers,
    translations. Merged into `main` at the owner's word (e5a5d19) and into this branch (3431c33).
  - [x] 5. Unmatched backtick runs scan to the line's end once each (backlog 5, `InlineParser`). The runs are read
    once per line, by length (`BacktickRuns`); `backtickRunsOfEveryLength` failed first (65 times for a line 16 times
    as long), now 11 times in debug, 0.13 ms in release.
  - [x] 6. A link's scheme read by `LinkScheme.of` alone (backlog 5, Editor). `pictureURL` and `insertLink`; tests
    first (`aPictureSourceNamesAFileOnlyWithoutASchemeOrThroughFile`, a case in `links`). A `file:` picture needs a
    full path; `data:` and `https:host` are no longer looked for in the notes folder.
  - [x] 7. A pending version's plain text outlives `lock` and `forgetUnlock` in memory. Both drop the note's
    `pendingDisk` entry; the base stays, so the next `reloadIfChanged` reads the file again. Test first
    (`aNoteLockedAgainKeepsNoPlainTextOfAVersionReadMeanwhile`, both paths, reads the store's memory with `dump`).
  - [x] 8. A picture load for the previous note writes after `load()` (backlog 5, Editor). Each read has a token in
    `imagesBeingLoaded`; `load()`, another folder and `pictureSaved` forget the reads under way. Tests first:
    `aPictureReadForTheFolderBeforeIsNotShown` (it showed the old folder's file), `aPictureReadForTheNoteBeforeIsNotKept`
    and `aPictureSavedWhileItIsBeingReadIsReadAgain` (found on the way). Ruling: `images` stays filtered, not reset,
    against the backlog's wording; a reset made a note read again after an outside edit jump while its pictures came
    back. Rule in `.claude/rules/editor.md` reworded to match.
  - [x] 9. Picture frames and the copy button's hit test without `containerRect(of:)` (backlog 5, Editor). A probe
    showed `pictureFrames` right after an edit reads the old place (y 32 for 184), but every hit test finds the line
    with `characterIndexForInsertion(at:)` first, which lays the viewport out, so the clicks were right. Ruling: no
    layout pass of their own (0.26 ms each in debug, up to five per pointer move); the dependency is in their docs
    and the editor rule, guarded by `aResizeStartsOnlyWhereThePictureIsAfterAnEditAboveIt` (passed from the start).
  - Items 5-14 reviewed in a fresh subagent (2026-12-05): seven commits clean, three Important findings. Fixed, each
  test seen failing: with a notes folder chosen through a link (reachable since item 10) a note has two spellings, so
  `open` gave it a new id when read through the other one (`isSameFile`,
  `aNoteOpenedThroughTheOtherSpellingOfALinkedFolderKeepsItsID`), and the gallery took the sheet's note for another,
  writing a pin beside the editor that its next save undid (paths compared through links,
  `testAPinOfTheSheetsNoteStaysInALinkedNotesFolder`). With the sheet up, the quit question was attached to it, and
  an outside click hid it with the sheet while Leaf waited: it now always comes on its own (`presentAlert(onSheet:
  false)`); no test, since a UI test cannot ask Leaf to quit with the sheet up without ⌘Q or AppleScript, and the
  path it now takes is `testTheQuitQuestionLetsSavesGoOn`'s. Deferred minors: in a linked folder, the gallery does not
  select a note it moved (`GalleryModel.update` compares with `==`) and `lastNote`'s prefix test falls back to its
  search by id; Sticky Note still opens the old name when the first line is typed on while it runs, and a key typed
  during its first save makes it do nothing.
  - [x] 10. A notes folder whose own path is a symlink lists nothing (backlog 5, LeafCore). `NoteStore.items(in:)`
    lists through the resolved path, for `notebooks()` and `noteFiles(in:)`; tests first
    (`aNotesFolderThatIsALinkListsItsNotes`). Found on the way: a backup of such a folder always failed as unreadable
    (`aNotesFolderThatIsALinkIsBackedUpWithItsNotes`); the backup's walk starts from the resolved path too.
  - [x] 11. The quit alert runs `runModal()` inside a `Task` (backlog 3, AppDelegate). It goes through
    `presentAlert`, whose waiting alerts now run in the modal panel mode too (the only mode while Leaf waits to quit);
    test first (`testTheQuitQuestionLetsSavesGoOn`: no save ran while it asked). The full UI suite passed after the
    merge of `main` (47 of 47).
  - [x] 12. After a failed save, Open as Sticky Note may skip the rename. Worse than noted: once a save tried again
    went through, the new note's flush renamed the file after its place was taken, and the window failed to open it
    ("Leaf could not open the note"). A failed save now stops the command, as in New Note; test first
    (`testStickyNoteAfterAFailedSaveOpensTheNote`, `-testingSettleDelay`).
  - [x] 13. The lock's `!hasUnsavedChanges` cannot see a save queued behind its own turn. `Autosaver.hasTextToSave`
    counts a save that has not read the text yet; the lock lets such a save go first, then locks. Test first
    (`aSaveWaitingBehindAWriteStillHasTextToSave`); the app path needs an edit while the sheet is hidden, so no UI
    test: the five lock and encryption UI tests pass.
  - [x] 14. The one-time Touch ID card is marked shown before the encryption succeeds. `encrypt` answers whether it
    sealed the note, and the card is marked shown only then. No test: testing runs never use Touch ID
    (`NoteEnclave.isAvailable`); the five encryption UI tests pass.
  - [x] 15. A damaged version 2 block shows a lock with no word why. `NoteCipher.isDamaged` (a known version that
    does not parse, or holds no opening this Leaf reads); the lock says "This note’s encrypted text is damaged, so
    Leaf cannot open it." Tests first (`aDamagedVersion2BlockStaysSealedAndNeverOpens`,
    `testADamagedEncryptedNoteSaysSo`).
  - [x] 16. The reader takes only the first enclave opening. `NoteCipher.enclaveOpenings(of:)` reads them all; the
    lock offers Touch ID when one is this Mac's, and `lock(opening:agreeing:)` skips another Mac's (`agreeing`
    answers nil). Test first (`thisMacsTouchIDOpeningOpensWhereverItIsInTheBlock`); the six lock UI tests pass. Left
    as it is: Leaf writes one Touch ID opening, so Change Password keeps one of several (a newer Leaf's note).
  - [x] 17. A Both note on another Mac says it opens only on the first. The lock says so only when no password opens
    the note; test first with a fixed block for a password and another Mac's Touch ID
    (`testANoteForBothWaysFromAnotherMacOpensWithItsPassword`).
  - [x] 18. The enclave key is made on the main thread. `NoteEnclave.newRecipient` is `@concurrent`; `encrypt`
    awaits it (`isWorking` already keeps a second press out). No test: testing runs never make an enclave key.
  - [x] 19. No fixed version 1 block from ADR-0018's code in the tests. Sealed by 0e3a09e's own code in a temporary
    worktree, kept in `aVersion1BlockFromTheFirstEncryptedNotesStillOpens` (passes: a guard, nothing was broken).
  - [x] 20. Settings on a Mac without a sensor still say "Touch ID notes". Settings' line and the lock's "cannot open"
    line name the Mac's password there (`NoteEnclave.usesTouchID`), as the segment and the Unlock button did. No test
    and no look: testing runs show the row for a Mac without an enclave, and the owner's Mac has a sensor.
  - [x] 21. The four "Choose…" buttons in Settings are named for what a press does (backlog 3.3). Five, with the
    archive folder's: VoiceOver hears Choose Notes Folder, Choose Archive Folder, Choose Font, Choose Backup Folder
    and Choose Folder to Import; the buttons still read Choose… (`testSettingsChooseButtonsSayWhatTheyChoose`, seen
    failing). Nothing changes on screen, so no look.
  - [x] 22. Welcome: focus asked on the next pass (backlog 3). Asked on the next pass, as CV-11.6 says. The new
    `testWelcomeTurnsAPageWithTheArrowKey` passed before the change too, at launch and after a hide and show:
    `present(.welcome)` hands the keyboard to Welcome's view itself. It stays as a guard; the tour no longer needs
    checking by hand for its keys (`launchLeaf` skips it unless a test passes `-welcomeShown`).
  - [x] 23. Welcome: the decorative art hidden from VoiceOver (backlog 3). The first page's leaf was read as "Leaf"; the last
    page's check was already hidden, and icon tiles hide themselves (`testWelcomeShowsVoiceOverNoPictures`, seen failing
    on the first page only; the sheet is a dialog to XCUI, so `app.windows` finds nothing in it).
  - [x] 24. Welcome: the recorder is a `ShortcutRecorder`, so a rule's warning shows (backlog 3). Welcome's rows are Settings' `ShortcutRecorderRow`s:
    the rules' mark and the reset button show there too (`testWelcomeFlagsAShortcutTheRulesFlag`, seen failing; the
    main shortcut is set for the run in the argument domain, as a quoted plist string, so nothing is recorded or
    written). Found on the way: item 27.
    - The owner's look of Welcome (2026-12-05) asked for the whole tour to be finished:
      - [x] The step mark stays in the middle (it moved with the buttons beside it) and VoiceOver reads it; Back's
        name shows: `SoftTextButton`'s text took the hierarchical `.primary`, Welcome's white
        (`testWelcomeFooterKeepsItsPlace`, seen failing).
      - [x] Every page fits the sheet: the fifth was taller and pushed Skip and the footer past its edges. A page
        that does not fit leaves its art out, then scrolls (`testWelcomePagesFitTheSheet`, seen failing on it).
      - [x] The look page offers Settings' choices in `SettingRow`s: the accent colour, and all five fonts with the
        chooser over the tour (`EditorFontPicker`, Settings' and Welcome's; `testWelcomeLookOffersSettingsChoices`,
        seen failing). Arrows and Return never turn the page under the chooser.
      - [x] The last page shows the notes folder with Choose…, Settings' row (`FolderRow`, now one view with the open
        panel for both; `testWelcomeOffersTheNotesFolder`, seen failing).
      - [x] The transparency shows in the tour: its backdrop takes the paper's place and its see-through, and the
        paper hides under it. No test: XCUI cannot judge it; screenshots at 0 and 0.9 were compared by hand.
      - [x] A setting's control that would grow taller beside its name goes under it (`SettingRowLayout`): the five
        fonts stood in a column beside "Font" and the look page scrolled (`testWelcomeLookOffersSettingsChoices`'s
        row check, seen failing). Settings at the default size looked the same in screenshots.
      - [x] The design system's pass over the tour (backlog 3.4): its toolbar is a `SheetToolbar` with Skip a
        `SoftTextButton`; its cards are `ScreenCard`s; the step is `slow`, rising 12 with ease out as the last page
        fades at `quick`; the hero circles take `Shadow.card`; every value is a token or a named constant; the theme
        row is Settings' (`ThemePicker`). No new test: a look change; the Welcome tests stayed green and the pages
        were checked in screenshots.
      - [x] The theme did not change in a testing run (the owner's second look, 2026-12-05): `Preferences.store` made a
        new defaults instance at every read there, and the app listened to one Settings never wrote to. It is one
        instance now (`testTheThemeFollowsTheSetting`, seen failing). The installed Leaf uses `.standard` and was not
        touched.
      - [x] The owner's second look (2026-12-05): Back painted like Next, Skip plain text again, the top row clear (no
        strip), the tour opaque with no transparency row (the default stays 0.35), the fonts beside their name, and
        the pictures back on the look and keys pages (`testWelcomeLookOffersSettingsChoices`,
        `testWelcomePagesShowTheirPictures`, both seen failing). DS-3.3 and DS-3.16 changed first.
  - [x] 25. The encrypted notes spec and plan still describe a random Mac identifier. They now say what
    `NoteEnclave.macID` and ADR-0019 do: the hardware UUID hashed, and the random value as what was planned first.
  - [x] 26. A link handler that opens in the background leaves Leaf active with no window: left in the second pass
    (no signal tells it from an app still launching); looked at again last. The signal is the handler's own
    Info.plist: one that says `LSBackgroundOnly` never comes forward, so the sheet hands the keyboard back as it
    steps aside (`AppBundle.isBackgroundOnly`, `AppBundleTests`, seen failing on a stub; `openElsewhere`). A menu bar
    handler (`LSUIElement`) keeps the keyboard as before: it may show a window of its own. No UI test: it would need
    a background-only handler installed on the Mac.
  - [x] 27. A global shortcut that repeats another global one is not flagged when an in-sheet action has the other's
    title ("New note", "All notes", "Today's note"): `issues(for:taken:)` keys the others by title, and the in-sheet
    entry replaces the global one. Found with item 24. [bug] `ShortcutRules.issues` takes the others as a list of
    titles and keys now (`actionsWithOneTitleAllCount`; `testAShortcutRepeatingAnotherGlobalOneIsFlagged`, seen
    failing). The recorder refused nothing there either: it asks the same rules.
  - Items 15-27, F1-F3 and the Welcome rework reviewed in two fresh subagents (2026-12-05): nothing Critical or
    Important. Fixed: a doc comment `topBrightness` took from `hasInk` in the UI tests (abe3d18). Deferred minors:
    `NoteEnclave.usesTouchID` reads `biometryType` without `canEvaluatePolicy`'s answer, so a sensor with no
    finger enrolled is still named Touch ID while macOS asks for the password; the right password over a body
    damaged in sync is told "Wrong password" (item 15 covers only blocks that do not parse); item 16's guards
    (`isThisMacs` in `NoteEnclave.lock`, `canOpen` in the lock's offer) have no test, since testing runs use no
    enclave; Change Password keeps the last Touch ID opening, not this Mac's (a newer Leaf's block); a
    background-only handler that passes a link on (`AddressBookUrlForwarder` for `twitter:`) gets the hand-back
    while the app it starts comes forward, the race of 9f5c6ce in a rare form; `testWelcomeTurnsAPageWithTheArrowKey`
    is a guard, not proof of item 22.
  - Checks at the end of the pass (2026-12-06): 461 package tests, lint, headers, translations (551 strings) and a
    Debug build with no warnings. UI tests 62 of 62: 54 in the full run, then the last 8 again once the Mac's display,
    which turned off at 23:58 during the run (black failure screenshots, `pmset -g log`), was on.
  - The six deferred minors (2026-12-06, the owner's "fix all the issues"):
    - [x] `usesTouchID` honours `canEvaluatePolicy` (b077317). No test: LAContext's state is the hardware's.
    - [x] The right password or Touch ID over a damaged body shows the lock's "damaged" line, not "Wrong password."
      (`NoteCipherError.damaged`, 90e25d4; `theRightKeyOverADamagedBodySaysDamaged` and
      `testTheRightPasswordOverADamagedNoteSaysItIsDamaged`, both seen failing).
    - [x] Item 16's guards moved into LeafCore (`lock(opening:on:agreeing:)`, `opensWithTouchID(_:on:)`, 90e25d4):
      `thisMacsTouchIDOpeningOpensWhereverItIsInTheBlock` puts another Mac's opening first with an agreement that
      throws, seen failing. A cancel inside the enclave is thrown as it is (`whatTheEnclaveThrowsIsThrownAsItIs`,
      seen failing: a `try?` would have swallowed it).
    - [x] Change Password keeps every Touch ID opening (90e25d4;
      `changingThePasswordKeepsEveryMacsTouchID`, seen failing).
    - [x] Ruling, no change: the forwarder's race. The hand-back runs only while Leaf is active and asks with
      `activate(from: .current)`, which carries Leaf's own activation: an app that came forward first is not pushed
      back, and one that comes after wins. `NSApp.deactivate()` would act the same. Not checked on the Mac: it needs a
      forwarded link opened in the owner's apps.
    - [x] Ruling, no change: `testWelcomeTurnsAPageWithTheArrowKey` stays a guard. Item 22's change had no effect a
      test can see; the test holds the arrow key's turn if it ever breaks.
    - Review of b077317 and 90e25d4 (fresh subagent): nothing Critical or Important; four minors, handled in the
      next commit. [x] "Damaged" is said only of the version tried, when it is still the one in view
      (`testADamagedVersionReplacedDuringAnUnlockDoesNotHideTheNewLock`, seen failing). [x] `changingPassword`'s cap
      and "this Mac's first" never acted (Change Password needs a password, so at most three Touch ID openings
      come with it): removed, the precondition guards the limit. [x] ADR-0019 names the damaged line and every
      Mac's Touch ID kept; CHANGELOG and HISTORY carry the fixes. [x] A test's header pulled into a `let`.
    - [x] Ruling, no change: the mirror case after the key, where `store.unlock` meets a damaged version that came
      in the moment after the key was found, says "Wrong password." once; the next try reads the version in view
      and says "damaged". `NoteCipher.open` would need a third error for a window of a few milliseconds.
    - Checks: 464 package tests, lint, headers; UI: the eight encrypted notes' tests and the new race test passed.
    - Review of 62ea874 (fresh subagent): nothing Critical or Important; two wording minors (`changePassword`'s
      comment, a broken line in ADR-0019), fixed in the next commit.
- Phase 6, eighth session (2026-12-14 to 12-15): section 3.3, Settings, on `cleanup/settings-2026-12-14` (from
  `main`), one item per commit. Section 3.3 is done.
  - SettingsView (16c19d6 to 3484014), BackupsView (e887911 to d0eefee), ImportView (25efa92 to 93c61d7), FontChooser
    (1ddf7e6 to cc879fe), ShortcutsView (c0bf186 to aa8e86d). The owner's request on the way: the import takes Markdown
    or text files, not only a folder (9499886, with ce9dcdf and 45436d8).
  - Reviews in fresh subagents (correctness only), eight; every finding fixed or ruled on (HISTORY.md): db8b6ae,
    1a932a8, ce9dcdf, 611cd8d (the owner's choice: plain Заметки), ab94c06, 177dd3e, 45436d8, 854d866, c5d4108,
    51c24b7, 4c2d82a.
  - The seven issues left (the owner's request of 2026-12-15, "fix all 7"): the two archive-switch races (a8eba62,
    f8535a8), same-named folders in the import's list (3e69782, test first), a Font segment during a download
    (f9e0bf6, 6c84bec), a field or a recording under a card that comes on its own (0798f26, UI test first with
    `-testingCountDelay`), a sticky note's menu under the sheet (2e10477). Their review (the ninth) found one Important,
    fixed in f3f8560 (the archive's question waits for a card already open), and minors.
  - Then the ninth review's minors and two more reviews (the tenth, the eleventh): import headings inside a chosen
    folder (dede38b, test first), a half-typed size dropped when something else takes the keyboard (23da837, UI test
    first), a size of nan (524b8bd, a09782d), the gallery's keyboard back after a card (ede2eea, then ceb5b97 with a
    UI test that failed first: SwiftUI still says the grid is focused as the card closes), only a restore holding the
    archive switch and its question (f21cf24, a470e1d), the folder choices waiting for a restore (642612b, the
    twelfth review's own suggested line; waiting for its review). Ruled (HISTORY.md): a size prefix within the range ("9" of
    "96") is kept; the gallery gives the keyboard to the grid, not the search field (a menu row's click moves it to
    the grid before any card, shown by a diagnostic run); the archive question in the moment between a restore's end
    and its new store (same folder, each move takes `self.store`). Left open, older than these fixes: a backup
    walks the notes folder, then the archive, so a note moved between the two walks (⌘E, Unarchive) is left out of
    it, against ADR-0013 (Backups.swift:69-71; a [bug] for the bug branch, not this cleanup's kind of item); a size of NaN stored by a build before
    524b8bd stays until a number is typed.
  - The owner checked every [look] item as it was installed: the cards, the templates, the archive question and
    switch, the last backup's line, the panels and paths, the backup list and its question, the import's panel and the
    file import, the Fonts panel, the shortcut screen.
  - Checks: `swift test` 87/378/155, lint, headers, translations, the design check clean for the section's files, a
    build with no warnings, the UI tests each fix touches (13, then 7 gallery tests, then 3 Settings tests), the new
    ones failing first without their fixes. Next: section 3.5, Sticky notes (3.4 is done).
- [x] Whole-note encryption (2026-12-06, plan `docs/superpowers/plans/2026-12-06-whole-note-encryption.md`; merged
  into `main` by the owner through pull request #1 on 2026-12-09):
  Tasks 1-10 done, each reviewed by a fresh subagent. Final whole-branch review (2026-12-07): one Critical (older
  version 3 notes trusted as linking nothing) and two Important (typing during a queued encryption step, originals
  removed before they were listed), fixed with the re-graded minors in 35fcc38..4b5f326; the re-review found them
  addressed. Checks: `swift test` 87/330/154, 19 encryption UI tests, build with no warnings. Waiting for the owner:
  - [x] Residual (Important, rare): a held-back list that cannot be written or read leaves the originals plain and
    unlisted; Encrypt says "Leaf tries again later" (false then) and an unlock's upgrade says nothing. Fixed
    2026-12-08 (f311a4c, 6a7eda0): the pictures stay plain and linked, Encrypt says so, the next lock seals them.
  - [x] Residual (rare): entries a failed sealed save added stay listed, so a picture whose link the person then
    deletes can be removed for good by a retry (ADR-0015 never sweeps pictures orphaned by editing). Fixed 2026-12-08
    (ac4d6fa): the save lists them only once its text is on disk.
  - [x] Unchecked by hand: the editor turned off inside every encryption turn has no automated test. Done 2026-12-09
    (6399455): `-testingTurnDelay` holds a turn open with editing off; two UI tests type during it and fail without
    the lines that turn editing off.
  - Follow-up of 2026-12-08/09 (the owner's request to fix the remaining bugs and issues, then push and open a pull
    request): ac4d6fa..ac04274, in four groups with fresh reviews of A and of B to D, every finding fixed or ruled on
    (HISTORY.md). Checks: `swift test` 87/359/155, lint, headers, translations, design 1131, a build with no warnings,
    the UI suite with 0 failures (101 test runs over two sessions). Installed.
  - [x] Open item of 2026-12-08: a note that gains a link to a plain picture while the sweep reads the notes. Done
    2026-12-09 on `fix/encryption-2026-12-09` (389b2f7, fd5c141 and the commits after them): file stamps around the
    walk, a count of journal writes up to the second read of the open texts, and a retry at every unlock, switch or
    hide; only the newest store of a recovery folder removes them. Four fresh Opus reviews; their Important points
    fixed with tests that failed first (HFS+ one-second times only by the reviewer's probe), minors in the ledger.
    Merged into `main` by the owner through pull request #2 on 2026-12-09.
  - [x] Found by the fourth review (older than the branch): notes left in an archive folder chosen before are read by
    no picture check. Fixed on `fix/past-archives-2026-12-09` (Settings remembers earlier archive folders, the store
    reads them by the rules of the one in use; a folder that holds nothing is not remembered; a notes folder or
    archive reached through a link is read where it leads). Four fresh reviews, their points fixed with tests that
    failed first. Merged into `main` by the owner through pull request #3 on 2026-12-14.
  - Housekeeping of 2026-12-13 and 14 (the owner's requests; HISTORY.md) on `chore/housekeeping-2026-12-13`: c4826c2 (the
    Wisp line in CLAUDE.md), 1b96e7e (the UI tests remove their folders whole, also after a failure or a stopped run),
    7aa53cc (KeyboardShortcuts pinned by its commit). Reviewed in a fresh subagent
    (`/code-review high` on pull request #4, 2026-12-14): no findings.

- Phase 6, session of 2026-12-24, on `cleanup/2026-12-24` (not pushed, not merged). Stopped by the usage limit inside
  section 5.3.
  - Done: sections 3.5, 3.6, 3.7, 4, 5.1 and 5.2 of the backlog. Of 5.3: `Sendable` error enums, `ExternalProgram`,
    `FolderWatcher` and `TextMerge` (c11da40), and a bug found on the way (76442ed: on a Mac set to another calendar
    a reminder never showed, and a self-deleting note from another Mac went to the trash at once; tests failed first).
  - Reviewed in the session of 2026-12-25 (both reviews were first stopped by the limit): 60cfab2, d9626ac,
    d7b3c35, c3fcc19, 8628f0e, 69199cc, f089f58 (5.2); 95d92be, a2806c4 (5.1), 6437794 and the merge 537f058 (backups);
    c11da40, 76442ed (5.3).
  - Waiting for the owner: `fix/backups-2026-12-24` (82b0c2a to 6437794, worktree `../Leaf-fix-backups`), whose merge
    into `main` needs the owner's word. It is merged into the cleanup branch.
  - Checks: `swift test` 88/397/166 at 76442ed. The last app build with its tests was before f089f58's final amend. Not
    run: the UI tests of this session's changes, and the visual pass over the `[look]` items (3.7, 4, the lock view's
    spacing, the bolder table header in Serif, Rounded and Monospaced).
  - Next: those reviews; then the rest of 5.3, from one `DateStamp` (CV-14.4) and `NoteNaming.availableURL` for every
    free name (CV-14.3; `Attachments.stamp` still follows the Mac's calendar) to the shared coordination and listing
    helpers, NoteStore's file splits and its `try?` comments; then 5.4 to 5.7 and the end of phase 6.

- Phase 6, sessions of 2026-12-25 and 2026-12-26, on `cleanup/2026-12-24` (not pushed, not merged).
  - Done: the rest of the backlog, 5.3 to 5.7 (its end is 6cd6ca7), and the last review of each item. Held-back pictures
    took most of the reviews: a picture another notes folder may show stays, and an entry follows its picture and its
    notes folder wherever they go (be3f710 to e097142).
  - Three drift checks by fresh agents after the backlog, one of the look and two of the code. The look's findings are
    fixed or written into DESIGN_SYSTEM.md as they stand (b37a90c, 5fae553, 76a08b9). Of the code's, the bugs are fixed;
    what is left are names, order and access, listed under "Open" below.
  - Bugs found on the way, each with a test that failed first where a package test can hold it: imported pictures with a
    space in the name never showed (d468063), exported numbered lists lost their numbers (ce0efc3), a note was not found
    by an id in small letters (95ee7df), an import left folders and pictures out without a word (ee35d77), quick presses
    of Back (43c0b31, a43cb69), ⌘W and ⌘Q in a note's window on another layout (4861033), failures shown as plain
    messages (288251a, 24eaa5e), a code block's background over the empty last line (f669a3b).
  - Accepted limits of the held-back list, all on the side of keeping a picture: an entry an earlier build wrote is
    judged by its path; a copy made by a tool that does not keep dates waits; two disks that take turns under one path
    with copies of the same notes share one entry; a picture renamed by hand in `attachments` stays; a disk that cannot
    find a file by its number, or has no identifier (exFAT, servers).
  - The names, member order, access and comments of the two code checks, on three branches by fresh agents and merged
    here: Sources (105921c), Tests (30f8fb7), App and the UI tests (7949af2). Three more agents read the merges line by
    line: no behaviour changed but what the commits name. What they and the look at the app found is fixed: the end of
    an open code block (f10522c, e7033cd), a link to a title from before its marks were kept (9844698), Tab in the
    Encrypt card and the find bar (8a853ea), an old error under the backups (486af81), and which copy of a held-back
    picture is taken for it (c169b33, 5fd9bd4: only between two disks that both have an identifier).
  - Left on purpose: `SpanKind.image` (Markdown's own word); errors with the system's own words where no caller tells
    them apart (`SealedPicture.seal`, `PastedPicture.data()`); drawing numbers used once; `(any Error).self` in the
    ten tests where a denied permission makes the error.
  - The UI tests, once Automation Mode was allowed: the whole suite, 83 of 83 (one failed while the Mac was under load
    and passed in three runs alone). Their repeated steps are one helper each now (`menuItem(_:in:)`,
    `encryptNote(in:)`, b644f4a), and the 38 tests that use them pass: 17 of them failed first under a system password
    dialog a reviewer's `lldb` had left over the sheet, so a review agent never runs a debugger.
  - Found with them: ⌘Q over another app quit Leaf instead of hiding the sheet or closing a note's window (AP-3, AP-10),
    since `NSApp.isActive` is true while a panel of Leaf's has the keyboard. Fixed (f641490) and checked in a Debug copy.
  - Checks: `swift test` 91/466/185, the release performance tests, lint, headers, translations (550, all in Russian),
    `check-design.sh` 0 findings, a build without warnings.
  - Waiting for the owner: the merge of `fix/backups-2026-12-24` (82b0c2a to 3666402, already in this branch) and of
    this branch into `main`, and the push.

## Audit of 2026-10-01

- Branch `audit/2026-10-01`, baseline tag `pre-audit-2026-10-01` (4968cc4). Findings and statuses: `AUDIT-2026-10-01.md`.
- Done: baseline and read-only audit (20 findings: 2 critical, 1 high, 2 medium, the rest low or info).
- Fixed: DS-11, DS-12, DS-13, DS-14, DS-16, SEC-6, SEC-7, SEC-8, AP-9, LIC-3, QA-11, DOC-1: every finding that needs no decision.
- Deferred: PERF-1, PERF-2, AP-9 (reverted after the review), AP-11 (found by the review). Accepted: CI-6. Waiting for the owner: DS-15, SEC-9, ED-15, AP-10, LIC-4, RV-18.
- Final check: clean Debug and Release builds with 0 warnings, all package tests green, lint clean, performance in the baseline's band. Code review of the diff done; RV-11 to RV-20 handled (see the audit).
- Final check after the review fixes (2026-10-01): clean builds 0 warnings, 319 tests green, lint clean; UI tests run once the owner authenticated Automation Mode: two tests broken since 2026-09-30 fixed (QA-12), the rest pass, with a status-menu flake (CI-7); the owner's stored Copy Code Block shortcut is ⇧⌘C (AP-12). The branch's Release build is installed. Waiting for the owner: the decisions, the manual checklist (items 20–25), merge and push.
- The owner's decisions (2026-10-01) applied: DS-15, ED-15, AP-10, RV-18 fixed; SEC-9 and LIC-4 left; AP-12 is the owner's to record. The owner's report of UI bugs: UI-1 to UI-7 fixed (UI-4 not reproduced, asked about).
- The owner's screenshot (2026-10-01 evening): UI-4 reproduced (a SwiftUI loss of gradient text) and fixed; UI-8 (the font chooser handed the keyboard to the main shortcut's recorder) found and fixed; the owner's requests done (reset button beside every shortcut, pencil inside the notebook row, no checks in the places menu, the same hover lift in list and grid, the filter icon's fill). Checks: 323 package tests, 28 UI tests in one run, lint, headers, translations, 0 warnings. The owner allowed merge and push once every bug is fixed. Before the merge: UI-9 (the narrow gallery toolbar, the last known limit) and UI-10 (the empty state behind a search) fixed; 29 UI tests pass (three on a rerun after the status-menu timeout, CI-7).
- Merged into `main` and pushed (2026-10-01, the owner's permission). GitHub's CI turned out red since 2026-09-21 (missed by the audit): CI-8 (a package test waiting on the clock while other suites held the main actor) and CI-9 (UI tests typing on a Mac that capitalizes) fixed, and CI-7 (the status-menu timeout) fixed with them. Two full UI runs: 29 of 29. On the runner two more turned up and were fixed: CI-10 (the slide-in test measured the note, which scroll bars narrow there) and CI-11 (Xcode 26.6 crashed compiling the Intel slice of a generic hosting view). CI is green on `a9200d5`, every step, for the first time since 2026-09-17.
- The owner's requests of 2026-10-02, on branch `refinements/2026-10-02`: PERF-2 (osascript with a 5-minute limit, both streams read at once), SEC-9 (no get-task-allow in Release) and CI-6 (gemoji's file checked against its SHA-256) fixed; LIC-4 prepared (the rewrite script drops Claude co-author lines too; a dry run changed 242 messages and nothing else), its rewrite and force-push waiting for the owner. New Notebook… named inside the places menu, flying to its place; the rename button a pencil in a square; the filter icon filling like ink; the shortcut's reset button inside its recorder. Checks: 325 package tests, 29 of 29 UI tests in one run, lint, headers, translations, 0 warnings. A slip, put right: a Release build started by hand for a check ran as the owner's Leaf for a few seconds (testing arguments are Debug only), pointed `lastNotePath` at a temporary note and may have emptied Leaf's notes from Spotlight; the installed Leaf's gentle quit wrote its own note back, and its restart re-indexed. CLAUDE.md now forbids such runs.
- Merged into `main` and LIC-4 done (2026-10-02, the owner's permission): history rewritten (242 messages, 365 of 365 commit ids, trees unchanged, no Claude co-author line or session link left) and force-pushed with `--force-with-lease`; commit ids in the audits updated. Backups: `~/Leaf-backup-20261002.git` and `.bundle` (GitHub before the push), `~/Leaf-local-20261002.bundle` (this clone before the rewrite), old → new ids in `~/Leaf-backup-20261002.commit-map` (all since deleted, at the owner's request on 2026-10-17). Other clones must be cloned again. CI on the rewritten `main` failed one UI test: it clicked the new notebook's row while the row was still flying to its place (slower runner), so the click hit another row; the test now waits for the row to settle and checks the place shown.
- PERF-1 fixed on 2026-10-15 (17eae6f): every pathological line measured parses in linear time, and `PerformanceTests.pathologicalLine` holds it.
- AP-9 and AP-11 fixed on 2026-10-15 (7b7c289): nothing deferred by this audit is left.

## Audit of 2026-09-22

- Branch `audit/opus-5.5`, baseline tag `pre-audit-baseline`. Statuses live in `AUDIT-2026-09-22.md`.
- Done: all critical and high findings; medium ED-8, ED-4, ED-5, ED-6, ED-7, ED-9, DS-8, CP-3, CP-4, CP-5, CP-6, AP-1, AP-2, QA-5, CI-1. All medium findings are closed; low: DS-10, CP-7, CP-8, CP-9, CP-12, CP-13, CP-15, CP-16, W-1, W-2, SEC-4, SEC-5, AP-4, AP-5, AP-6, AP-8, ED-10, ED-11, ED-12, ED-14, QA-1, QA-2, QA-3, QA-4, QA-6, QA-8, QA-10, QA-7, QA-9, LIC-1, L10N-1, L10N-3, A11Y-1, A11Y-2, CI-2, CI-3, CI-4, CI-5.
- Final check done (2026-09-24). Owner's decisions received on 2026-09-26: SEC-1 (link policy), AP-3 (⌘Q hides while Leaf is inactive), AP-7 (shortcut rules), DS-9 (strict frontmatter, checked on a copy of the real notes), LIC-2 (prepare, do not rewrite history).
- Done 2026-09-26: SEC-1, AP-3, AP-7, DS-9 fixed; LIC-2 prepared; deferred items in the roadmap; checks green (0 warnings, 254 tests). Waiting for the owner: manual checklist, the history rewrite, merge and push.
- Done 2026-09-26, with the owner's permission: `audit/opus-5.5` merged into `main`; LIC-2 history rewrite force-pushed (72 messages changed, 228 of 249 commit ids, file trees identical, no session link left; backups `~/Leaf-backup-20260926.git` and `.bundle`, since deleted at the owner's request on 2026-10-17); commit ids in this audit updated. Still open: the owner's manual checklist.
