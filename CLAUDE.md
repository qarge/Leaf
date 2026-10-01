# CLAUDE.md

Guidance for Claude Code sessions working on **Leaf**, a native macOS notepad. Leaf is a floating sheet toggled by a global shortcut, with live Markdown rendering, and it never loses text.

## Hard rules (read first)

### Licensing
- Leaf is **source-available** under **PolyForm Noncommercial 1.0.0**. **Never call it "open source"** anywhere: code, docs, commits, UI or release notes.
- Every source file starts with this header (in Swift, YAML, shell and every other format that allows comments):
  ```
  // SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
  // Copyright (c) 2026 qarge
  ```
  The owner is **qarge**, the contact is <https://github.com/qarge> and the bundle ID prefix is `io.github.qarge` (set on 2026-09-21 with `scripts/set-owner.sh`; the placeholders are gone). `Preferences.migrateFromPlaceholderBundleID()` carries settings over from the old `com.example.Leaf` domain once, so never delete it without the owner's word. `scripts/check-headers.sh --release` still guards against new placeholders and ignores lines marked `leaf:old-bundle-id`.
- Dependencies may only use **MIT, Apache-2.0, BSD, ISC, zlib**, or **SIL OFL** for fonts. **GPL, LGPL, AGPL and all other copyleft licenses are forbidden.** Before adding a dependency:
  1. Check its license at the exact version you add.
  2. Add it to the table in `docs/ARCHITECTURE.md#dependencies`.
  3. Add its full notice to `THIRD_PARTY_NOTICES.md`.
- Avoid dependencies: the stdlib, system frameworks or a few lines of our own code come first. The same applies to test data: the CommonMark `spec.txt` is CC-BY-SA, so do not vendor it.

### Clean-room rules for the Wisp reference
`~/projects/wisp` contains a third-party notepad. It exists **only** to learn which features it has.
- Allowed: its README, documentation and CHANGELOG, meaning `.md` files in its root and in `docs/`. Its `ARCHITECTURE.md` was **deliberately not read**, because it describes internals. Do not read it without the owner's explicit permission.
- **Forbidden:**
  - opening, reading, grepping or analyzing any of its source files (`.swift`, `.m`, `.h`, `.js`, `.ts`), project configs or resources;
  - listing its code folder structure.
- Never copy or closely paraphrase Wisp's code, UI text, internal type names or architecture.
- All Leaf code is original, written from scratch in this repository.
- **When unsure whether something breaks these rules, stop and ask the owner.**

### Workflow
- Commit with Conventional Commits (`feat(core): …`, `fix(app): …`, `docs: …`, `test: …`, `ci: …`, `chore: …`), in small atomic steps: one finished step per commit.
- **Never push** without the owner's explicit confirmation.
- **No Claude session links and no Claude attribution** in commit messages or PR descriptions (the owner's rule, audit LIC-2). `.claude/settings.json` turns Claude Code's attribution off (`"attribution": {"commit": "", "pr": "", "sessionUrl": false}`), and the `commit-msg` hook in `scripts/git-hooks/` refuses messages that link to a session: run `scripts/install-git-hooks.sh` once in every clone.
- Priorities, in order: **data safety > responsiveness > features > looks.**
- Ask instead of guessing when a requirement is ambiguous.
- At the end of every stage:
  - all tests pass, the app builds and lint is clean;
  - README (roadmap checkboxes), CHANGELOG and this file are updated;
  - make a commit;
  - write a short report: done, remaining, risks.
- Documentation, comments and commit messages are in English. The app UI is localized in English and Russian.

## Commands

```sh
swift test                                    # LeafCore and other package tests (Swift Testing)
swift test --filter CrashRecoveryTests        # a single suite
swift test -c release -Xswiftc -enable-testing --filter PerformanceTests   # real parser timings
scripts/run.sh                                # build Debug into build/ and launch Leaf (menu bar app, ⌥Space shows the sheet)
scripts/install.sh                            # build Release, replace /Applications/Leaf.app (quitting Leaf gently first) and start it
xcodegen generate                             # regenerate Leaf.xcodeproj from project.yml (never commit .xcodeproj)
xcodebuild -scheme Leaf -destination 'platform=macOS' build
xcodebuild -scheme Leaf -destination 'platform=macOS' test    # includes UI tests
swift format --in-place --recursive Sources Tests App UITests Package.swift
swift format lint --strict --recursive Sources Tests App UITests Package.swift   # the same set CI lints
scripts/check-headers.sh                      # verifies SPDX headers (--release also fails on placeholders)
scripts/check-translations.sh                 # every UI string has a Russian translation
scripts/install-git-hooks.sh                  # once per clone: the commit-msg hook that refuses session links
```

## Architecture (summary)

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and the ADRs in [docs/adr/](docs/adr/).

- `Package.swift` (root) holds the testable logic. Modules are added only when they get code.
  - `LeafCore` — notes on disk, frontmatter, `NoteStore` (safe save, recovery journal, conflict copies), `Autosaver`, `FolderWatcher`. Foundation only.
  - `LeafCrashWriter` — helper executable used only by the crash tests.
  - `MarkdownEngine` — own incremental parser (`MarkdownDocument`), Foundation only. The supported dialect and deviations are listed in `docs/ARCHITECTURE.md#markdown-dialect-markdownengine`. Any change must keep the randomized incremental-vs-fresh equivalence test passing.
  - `Editor` — `MarkdownEditor`: a live-preview NSTextView on TextKit 2 (AppKit, default MainActor isolation). It mirrors storage edits into `MarkdownDocument` and styles for display only. See `docs/ARCHITECTURE.md#live-preview-editor-editor`.
- `project.yml` (XcodeGen) defines the app target `Leaf` (`App/`) and the UI tests `LeafUITests` (`UITests/`). The app is a thin AppKit layer: the sheet panel, hotkeys, menu bar and settings.
- Minimum macOS is 15. Swift 6 language mode with strict concurrency.

Storage invariants (see ADR-0005). Never weaken them:
1. `.md` files in the user's folder are the source of truth. Every index is a cache.
2. A save always goes: recovery journal → coordinated safe write (temp file + `F_FULLFSYNC` + `replaceItemAt`) → delete the journal entry.
3. If the file changed on disk since our last read or write, both sides are merged line by line; when they touched the same lines, the other version is kept as a conflict copy **before** we overwrite. Nothing is ever silently discarded.
4. Frontmatter lines we do not understand, and the note body, round-trip byte for byte.
5. A note file is deleted only when it holds nothing anyone wrote: a whitespace body and only Leaf's own frontmatter keys, checked again on disk under file coordination (`NoteStore.deleteIfBlank`).

## Status

- **Stage 1 (foundation): done** (2026-09-16). Not yet checked by hand:
  - the sheet over a full-screen app and on another Space;
  - a notes folder in iCloud Drive;
  - the emoji picker, IME and VoiceOver inside the non-activating panel.
- **Stage 2 (MVP): done** (2026-09-18). The Stage 1 manual checks above are still open.
  - The TextKit 2 spike passed on 2026-09-17: [report](docs/spikes/0001-textkit2.md), [ADR-0011](docs/adr/0011-live-preview-rendering.md).
  - `MarkdownEngine` done (2026-09-17).
  - `Editor` rendering is in the sheet (2026-09-17): styles, decorations, reveal on the caret line, checkbox clicks, ⌘-click links, source mode.
  - `Editor` input behaviours done (2026-09-17):
    - list, task and quote continuation, Tab/⇧Tab;
    - ⌘B/⌘I/⌘⇧X/⌘⇧H/⌘K;
    - View → Show Markdown Source (⌥⌘U).
  - Code highlighting in fenced blocks (`CodeLexer` in MarkdownEngine, about 17 languages) and the copy button on code blocks done (2026-09-17).
  - Emoji shortcodes with suggestions and auto-replace, and Edit → Emoji & Symbols, done (2026-09-17). The system viewer from the sheet still needs a manual check.
  - Multiple notes done (2026-09-17): New Note (⌃⌥N global, ⌘N in the sheet); emptied notes are deleted when starting a new one. The owner decided against a "last note" shortcut, because the main shortcut already shows the last note.
  - Gallery done (2026-09-17): tiles or list inside the sheet, ⌃⌥G / ⌘O, sorting, pinning, keyboard navigation (see ARCHITECTURE "Gallery").
  - Gallery and sheet refinements done (2026-09-17): glass toolbar (layout switch and sort menu on the left, Settings gear on the right), Settings inside the sheet, outside clicks hide the sheet, the caret is remembered per note, pinning keeps the note's date.
  - Leaf has two searches: the gallery's (⌘F/⌘P there) and ⌘F inside a note. Do not add a third; a separate ⌘P switcher over a SQLite index was tried and removed (ADR-0006).
  - Redesign done (2026-09-18): `Look` tokens and `Font.leaf…` sizes, `SheetToolbar` strip on every screen (window drag handle), coloured `IconTile`s, `KeyCombo` keys; welcome tour in six steps over `WelcomeBackdrop` (MeshGradient); keyboard cheat sheet (⌘/, `ShortcutsView`).
  - Welcome screen done (2026-09-18): `WelcomeView` on first launch, `welcomeShown` in `Preferences.store`; UI tests pass `-welcomeShown YES`.
  - Find in a note done (2026-09-18): `FindMatches` in Editor, `FindBarView` over the text, ⌘F/⌘G/⇧⌘G.
  - Sheet refinements done (2026-09-18): flat sort menu inside the sheet, back-to-gallery button in the editor, no traffic lights, maximize shortcut (⌃⌥M), hover and press feedback everywhere, draggable view switch, ⌘⌫ removes the line break on an empty line.
  - Appearance done (2026-09-17): translucent sheet (blur behind the window plus a paper layer faded by the transparency setting), light/dark/system theme, hide from screen capture, text face and size (`EditorStyle`, `EditorFont`).
  - Archive done (2026-09-18): ⌘E moves the note into `Archive/` as `<name> YYYY-MM-DD.md` (`NoteStore.archive`/`unarchive`), archive view in the gallery. The owner chose a folder over a frontmatter flag.
  - New editing commands go into `EditCommands` as pure functions with before → after tests (`‸` caret, `«…»` selection).
- **Stage 3: done** (2026-09-26). Find and replace with regular expressions done (2026-09-19): `FindMatches.Pattern`, replace row in `FindBarView`. Outline panel and word count done (2026-09-19): `MarkdownDocument.headings`, `TextStats`, `OutlineView` (⇧⌘O). Owner's refinements (2026-09-19): ⌥Space default, soft UI buttons, settings in two shortcut columns with changeable in-sheet shortcuts, main-shortcut target, more settings, ⌘F in the gallery, archive folder setting. Version history was built and then removed at the owner's request (2026-09-19); do not bring it back. Trash done (2026-09-18): `.trash` in the notes folder, `NoteStore.moveToTrash`/`restoreFromTrash`/`deleteForever` (trash only)/`emptyTrash`, gallery Show menu (notes, archive, trash). Three-way merge done (2026-09-18): `TextMerge` in LeafCore, `NoteStore` keeps base texts; `reloadIfChanged` reloads a note changed on disk without moving its base, and `acceptDiskVersion` makes the file the new base. Tags and wiki links done (2026-09-21): `SpanKind.tag`/`.wikiLink` in the parser (`TagSyntax.isNameCharacter` is the one rule both the parser and the editor's suggestions use), `MarkdownDocument.tags`, `CompletionPanel` (the former emoji panel) now suggests shortcodes, note titles after `[[` and tags after `#` from `MarkdownEditor.noteTitles`/`knownTags`, which `SheetController.refreshSuggestionSources()` fills from the note summaries on every note switch (never per keystroke: a full scan is too slow). ⌘-click calls `openWikiLink` (opens or starts the note with that title) or `openTag` (gallery searching `#tag`). Export done (2026-09-21): `MarkdownDocument.htmlPage`/`htmlBody` in MarkdownEngine, `Export` in Editor (Markdown, HTML, PDF via `NSPrintOperation`, RTF and pasteboard rich text), File → Export Note and Edit → Copy with Formatting (⌥⌘C). Tables done (2026-09-21): `TableInfo`/`TableAlignment` in MarkdownEngine (`BlockParser` takes a lazy `nextLine` for the one-line lookahead a header needs), columns aligned in the editor by kerning the hidden pipes (`ParagraphStyler.layOutCells`, widths cached per table in `MarkdownEditor.tableColumns`), `EditCommands.tableTab`/`tableRow`/`insertTable`, Format → Insert Table (⌥⌘T), `<table>` in the HTML export. Images done (2026-09-21): `Attachments` in LeafCore (`attachments/` in the notes folder, names uniqued), paste and drop through `MarkdownTextView.readSelection(from:)` → `MarkdownEditor.insertImage`, inline drawing from a `Decorations.Image` with the room made in `DecoratedLayoutFragment.layoutFragmentFrame`, decoding off the main thread. Fonts done (2026-09-26, [ADR-0012](docs/adr/0012-fonts.md)): `EditorFont.family(name)` (the `editorFont` key keeps its old values, anything else is a family), `FontLibrary` in Editor (installed families, Apple's downloadable catalogue via CoreText, `download`, added files in `Application Support/Leaf/Fonts` registered for the process), `FontChooser` over Settings; `SheetController.fontsDidChange()` restyles on `kCTFontManagerRegisteredFontsChangedNotification`. Nothing is bundled; never add Google Fonts or font files without the owner. Order, data first: trash → three-way merge of external edits → outline panel and word count → find and replace with regular expressions → tags and wiki links → export → tables and images → fonts.
- **Stage 4: in progress** (the owner chose the order on 2026-09-29: reliability first). Backups done (2026-09-29, [ADR-0013](docs/adr/0013-backups.md)): `Backups` in LeafCore (plain dated folders in the folder the owner chose, 30 kept, hidden until complete, refused inside the notes), `BackupModel`/`BackupList` in the app (daily when due, Back Up Now, Restore… with a confirmation), restore that loses nothing (backup first, differing files to `.trash`, reopen the notes folder). CP-10 done (2026-09-29): pasted pictures are claimed at once (`Attachments.reserve`) and read, converted and written off the main thread (`PastedPicture`, `MarkdownEditor.pictureSaved(at:)`). A11Y-3/4/5 done (2026-09-29): `GlassSegments` take keyboard focus with ← →, `KeyCombo.spoken` gives VoiceOver key names, Edit → Copy Code Block (⌃⌘C, not ⇧⌘C: clipboard managers such as the owner's Maccy take it) and a VoiceOver action copy the block at the caret (`MarkdownEditor.codeBlockAtCaret`). UI tests never press global-looking shortcuts that other apps may own. Quick capture done (2026-09-30): ⌃⌥V and ⌃⌥I global shortcuts and two Services (`Config/Info.plist` merged into the generated Info.plist), `SheetController.captureNewNote`/`captureToInbox` copy the pasteboard then go through the editor (paste, `appendBlock`), the Inbox is found by `inboxNoteID`. Writing aids done (2026-09-30): focus and typewriter modes (`MarkdownEditor.focusMode`/`typewriterMode`, View menu, Settings → Writing), `NoteTemplate` (LeafCore) for templates and today's note (⌃⌥D, found by its `2026-09-30` title), templates in Settings → Templates; a started note is not saved until something is typed. Import done (2026-09-30, the owner chose Apple Notes and a folder of Markdown): `Importer`, `HTMLToMarkdown` (LeafCore), `ImportModel`/`AppleNotes` (App); imports only add, into a new notebook; `ImportChooser` lists what was found and only the checked notes come in. Never run the Apple Notes import on the owner's Mac without asking: it reads their Apple Notes. Links, Shortcuts and Spotlight done (2026-09-30, the owner chose these without the Share Extension, and links that open, create and append): `LeafLink`, `LeafIntents`, `SpotlightIndex`, `showInSpotlight`. Never open URLs from UI tests (`XCUIApplication.open`, `open`): LaunchServices starts extra copies of Leaf; use `-testingLinks`. Notes in their own windows done (2026-09-30, the owner chose pinning a note into a small window over several sheets): `StickyNoteWindow`, a note is open in one place only, `stickyNotes` restores them, sheet commands are disabled while one is key. Organisation done (2026-09-30, the owner chose folders and frontmatter): notebooks are folders in the notes folder (`NoteStore.notebooks`, `move(_:toNotebook:)`, `createNote(in:)`, `allSummaries`, `renameNotebook`, `deleteNotebook` sends the notes to the trash and removes the folder only when nothing else is in it), colour labels are the `color` key (`NoteColor`, `setColor`, checked on a copy of the real notes), the gallery filter, ⌘[ / ⌘] history by note id. Slide-from-edge done (2026-09-30): `SheetPlacement.edge`, `SheetEdge.frames`, `slideIn`/`slideOut`; use `sheetShown`, never `panel.isVisible`, to ask whether the sheet is up. Owner's refinements (2026-09-30): the shortcut recorders live on the Keyboard Shortcuts screen (⌘/ and All Shortcuts…; Settings keep only the main one), `SheetOpening.lastPlace` ("Where you left off"), gallery tiles are fixed 160-point squares, Settings are built offscreen after launch (`prepareSettings`) and are lazy, the red button is shaded in red, and the trash keeps a notebook's notes as a stack in `.trash/<Notebook>/` ([ADR-0014](docs/adr/0014-trash-stacks.md)). Owner's refinements (2026-10-01): Settings → Accent color (`Accent.shared`, still the `outlineColor` key) colours every coloured control through `Look.brand`/`Look.accent` (never hard-code `Look.teal` in a control); prominent buttons are painted in it like the red ones, and painted buttons do not glow on hover; Restore All asks first; the stack card is plainer; the grid is fixed columns from the top left; Back returns to the notebook (or archive) the open note lives in; notebooks are renamed in their menu row (pencil, then a small bin that asks), Show in Finder is gone from that menu; the main shortcut's choice is a `ChoiceDropdown`; Choose… is a segment of the font control. Owner's refinements (2026-10-01 evening): the places menu has no checks and a notebook's pencil sits inside its row (`ChoiceRow.accessoryWidth`, `lit`); notes lift a fixed 2 points under the pointer in both layouts (`PressInStyle.hoverGrowth`); toolbar icons morph between a symbol and its filled form (Magic Replace). Owner's refinements (2026-10-02): New Notebook… in the places menu turns into the rename row's field, and the named notebook's row flies up as a raised tile to its place (`matchedGeometryEffect` between the field and the new row; the new notebook stays out of the list until it can fly, `listedBefore`), the menu staying open and the gallery where it was; the card over the gallery only moves a note; a notebook's rename button is `square.and.pencil` (a pencil in a circle was tried and the square kept: it looks better), and the bin that replaces it while renaming sits centre on centre with it; the filter icon's fill spreads from its centre like ink (`GlassIconButton(filled:)`, a growing circle masks the `.fill` symbol over the outline); a shortcut's reset button is inside its recorder, drawn like its × (`WideRecorder`, KeyboardShortcuts' `RecorderCocoa` at 160 points: its SwiftUI view keeps to 130). Stage 4 is done except the items the roadmap still lists.
- **Audit 2026-09-22** (merged into `main`; the tag `pre-audit-baseline` marks the code before it; report in `docs/audit/AUDIT-2026-09-22.md`, progress in `docs/audit/PROGRESS.md`). Rules it left behind:
  - `Autosaver.hasUnsavedChanges` turns false as soon as a save takes the text; check `isIdle` before loading anything into the editor.
  - A note file that exists but cannot be read must stop a write (`NoteStore.existingData`); never `try?` a read that decides whether to overwrite.
  - After any `await` in `SheetController`, check that the note or store in view is still the one the call started with before assigning `self.note`/`self.store`.
  - `NoteStore.summaries` is `@concurrent nonisolated`, so saves never queue behind a folder scan; keep it free of store state.
  - Moves go through `coordinatedMove`, which points leftover journal entries at the new place; never drop a journal entry, it can hold text newer than the file.
  - HTML export escapes by Unicode scalar and allows only http(s), mailto, file, ftp and relative links; AppKit's HTML import (PDF, rich text) gets `webImages: false`.
  - The editor's find matches are recomputed on every edit and on `load()`; per-note caches (table widths, pictures, failed pictures) are reset in `load()`.
  - UI tests launch with `-resetTestingSettings YES` (except a relaunch that checks remembered state) and restore the clipboard.
  - Clean builds have no compiler warnings; keep it so.
  - Recovery takes a note's own entry before its parked `-unrecovered-` ones, and parked ones newest first; a note leaving the trash loses its trash-date attribute.
  - Exported wiki links are `./Name.md`; a `%` followed by two hex digits is kept, any other is encoded.
  - The owner's decisions of 2026-09-26: ⌘-click follows `LinkPolicy` only (http/https/mailto open, `file:` is shown in Finder and never opened, `leaf://` and wiki links open a note, anything else asks with Cancel as the default); ⌘Q while the sheet is open and Leaf inactive hides like Esc (`AppDelegate.quitOrHideSheet`); shortcuts follow `ShortcutRules` and old ones are flagged, never removed; frontmatter is only a `---` block of `key: value` lines (`NoteText.holdsKeyValuePairs`). Deferred items are roadmap tasks in README.
- **Audit 2026-10-01** (branch `audit/2026-10-01`, baseline tag `pre-audit-2026-10-01`; report `docs/audit/AUDIT-2026-10-01.md`, progress in `docs/audit/PROGRESS.md`). Rules it left behind:
  - Nothing may be awaited between `SheetController.settleEdits()` and loading another note into the editor (`display`): a key pressed during an await goes into the text being replaced. New paths that switch notes go through `switchTo`, or call `settleEdits()` right before `display`.
  - `Backups.prune` never deletes a backup that holds the notes folder or the archive in use; each backup run writes its own `.partial` folder, and leftovers are removed only once a day old.
  - Moving a note out of the trash or the archive must not need its text: a file Leaf cannot read as text keeps its own name.
  - A change to Leaf's own keys (pin, colour) of a note open in its own window goes through `StickyNoteWindow.change`, or the window's next save undoes it.
  - Debug runs with `-recoveryFolderPath` share the bundle ID with the installed Leaf: they must not touch anything keyed by it outside their own folders and defaults domain (Spotlight is off in them).
  - Log error descriptions with `privacy: .private`: file names are note titles. Only fixed text is `.public`.
  - "Is inside a folder" is `Backups.isInside` (whole path components, links followed), never a bare `hasPrefix` on paths: `/Export-private` starts with `/Export`. (`lastNote` compares with a trailing `/`, which is safe.)
  - The `commit-msg` hook also refuses `Co-Authored-By:` lines that credit Claude. Those already in history went in the rewrite of 2026-10-02 (LIC-4), which changed every commit id; old ids map through `~/Leaf-backup-20261002.commit-map`.
  - KeyboardShortcuts keeps shortcuts in the standard defaults domain, shared with the installed Leaf even in testing runs: UI tests never record a shortcut. A default, once stored, stays: changing `initial:` in code does not reach Macs that ran the older one.
  - Nothing in the sheet may report a width larger than it is offered: an overflowing child widens the whole screen and NSHostingView centres it, so everything slides past both edges. `SheetToolbar` takes `minWidth: 0`; the gallery measures its columns from a `minWidth: 0` frame (measured from the content, the count never comes down); fixed-width capsules give way through `ViewThatFits`.
  - Menus that drop from a control inside a stack are drawn by `dropdownMenus()` on the stack (anchor preference), never as an overlay of the control: later siblings, and `zIndex` in a lazy stack does not help, are drawn over such a menu and take its clicks, and the control's accessibility label spreads to the menu's rows.
  - A setting's row is a `SettingRow`: the control beside the name while it fits, under it in a narrow sheet. Check new screens at 280 points wide (the sheet's minimum) with a live resize.
  - The gallery's strip holds its four round buttons and the place capsule at any width; what else it shows (the search field, the trash's buttons) moves to a row under it when `GalleryView.toolbarMinimum` and their widths do not fit. A new control in the strip adds to that sum. In `ViewThatFits`, every face but the last must be `fixedSize`: the last is laid out in whatever room is left.
  - Testing runs (`Preferences.isTestingRun`) skip the sheet's frame autosave and Spotlight. UI tests type through the active keyboard layout: switch to ABC with `TISSelectInputSource` before a run that types, and put the owner's back after.
  - In UI tests, Settings are a lazy stack (scroll a card into view before looking for its controls), and a `Text` given an `accessibilityLabel` shows it as the static text's `value`, not its `label`.
  - Text drawn in a gradient (`Look.brand`) inside a group whose other texts change can lose its drawing in SwiftUI once the gradient moves on: give such text a new identity whenever its style flips (`GlassSegments` uses `.id(selected)`). A UI test can catch a blank control by its pixels (`hasInk`).
  - A view that takes the keyboard as it appears (`onAppear`) asks on the next pass (`DispatchQueue.main.async`). Asked at once, the field is not ready and AppKit hands the keyboard to the first key view in the window, which in Settings is the main shortcut's recorder: recording holds every Leaf shortcut off and takes the next ⌘ key as the shortcut.
  - GitHub's CI had been red since 2026-09-21 without anyone noticing: after a push, look at it (`gh run list --branch main`). On its runners the editor's suites hold the main actor for seconds, so a package test never waits on the clock for main-actor work: `eventually` counts polls. UI tests launch Leaf with the Mac's text substitutions off (a new Mac capitalizes "one" to "One") and open the leaf's menu only through `chooseFromStatusMenu` (its items exist while it is closed: wait for `isHittable`, click by coordinate; XCUITest's own menu-item click timed out waiting for the menu to open, CI-7).
  - Every shortcut has a default that follows `ShortcutRules`; the button inside each recorder puts it back (`KeyboardShortcuts.reset`). Manual checks never press it: it writes to the owner's shared defaults. To look at it, show it in a local Debug build (never committed) instead of changing a shortcut.
  - Another program is run through `ExternalProgram` (LeafCore): both of its streams read at once and a time limit (audit PERF-2). `scripts/update-emoji-data.sh` uses gemoji's file only if its SHA-256 matches (CI-6).
- **The owner runs the installed app** (2026-09-28): `scripts/install.sh` builds Release into `build/Install`, asks every running Leaf to quit (never kills it; it stops if Leaf is still running after 20 s), replaces `/Applications/Leaf.app` and starts it. Run it at the end of every batch of changes, so the owner always has the newest build running. XCUITest ends a running app with the same bundle ID before its own launch, and not gently: before `xcodebuild test`, quit the installed Leaf (`osascript -e 'tell application id "io.github.qarge.Leaf" to quit'`) and run `scripts/install.sh` afterwards. No app icon yet (the owner's word).
- **Scrolling is Leaf's own** (the owner's request, 2026-09-29): `SheetPanel.sendEvent` hands every scroll-wheel event to `DirectScrolling` (Editor) and never to the views. It moves the innermost scroll view under the pointer that has room, exactly by the event's delta, clamped to the clip view's travel (its own `contentInsets` included), and ignores sideways deltas. Momentum is applied the same way (the owner wants the glide), so a swipe glides and stops dead at an end, like hitting a wall; a gesture and its momentum stay with the scroll view they began in. Do not bring back elasticity tweaks, KVO or clip view subclasses: they fought AppKit's concurrent scrolling and drew the text twice.
- **Gallery menus** are overlays of the gallery, never children of its stack (a child placed by alignment guides widened the gallery and shifted it). The status menu hides `NSMenuItem.image`, so `showImageInTitle` puts each icon into the title. Gallery menus close like Mac menus through a local event monitor (`MenuEvents`), not a SwiftUI backdrop: a right-click elsewhere closes the menu and goes on (so another note opens its menu), a scroll closes it, a plain click beside it only closes it.
- **Visual checks:** run them once at the end of a batch of UI work, not after every edit. The owner checks the looks themselves.
- **UI rules (owner's request):** custom UI built from `App/GlassControls.swift`, not stock pickers, forms, switches or separate windows. Buttons, segments, switches and fields are soft UI (`softSurface`/`softInset`, matte and lightly shaded); cards stay glass. Everything stays inside the sheet. A button that opens a menu stays pressed in while it is open, and the other buttons keep working.
- **Editor rules from the spike:**
  - Live-preview styling is display-only, via `NSTextContentStorageDelegate`. Never write styling into `NSTextStorage`.
  - Widgets are drawn by `nonisolated` `NSTextLayoutFragment` subclasses, not attachments.
  - Never touch `NSTextView.layoutManager`: it silently switches the view to TextKit 1.
  - Never use `NSIntersectionRange` to clamp a caret: it turns an empty range at the end of the text into `{0, 0}`.
  - For on-screen geometry use `MarkdownEditor.containerRect(of:)`, which lays out the viewport first. `enumerateTextSegments` and `firstRect(forCharacterRange:)` report wrong y positions for just-edited lines.
  - `Spikes/TextKit2` is a throwaway benchmark harness. Keep it until the Editor has its own benchmarks.
- The roadmap is in [README.md](README.md#planned-features).
- CI runs on GitHub (`macos-26`) on every push to `main` and passed on the first push (2026-09-17). The owner pushes; Claude never pushes without confirmation.
- **Never type non-ASCII from XCUITest** (`typeText`): it switches on the "Unicode Hex Input" keyboard layout and leaves it in the owner's input sources. Put the text on `NSPasteboard` and press ⌘V instead.
- Profiling: never `xctrace record --launch` (it starts `/Applications/Leaf.app`, not the build); launch the build yourself and `--attach`. Release builds carry no `get-task-allow` (audit SEC-9): profile a Debug build, or build Release with `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=YES` to attach.
- Never start a Release build by hand for a check: `-recoveryFolderPath`, `-testingLinks` and `-resetTestingSettings` work in Debug only, so a Release build runs as the owner's Leaf (their settings domain, recovery folder and Spotlight index) whatever folders it is given. On 2026-10-02 one did, for a few seconds: it pointed `lastNotePath` at a temporary note and may have emptied Leaf's notes from Spotlight; the installed Leaf's gentle quit and restart put both back. Check a Release build with `codesign -d --entitlements -` and `scripts/install.sh` only. Frame autosave (`NSWindow Frame Sheet`) writes to the standard domain even in testing runs: a check that resizes the sheet calls `setFrameAutosaveName("")` first. Glass effects that nearly touch run into one another; draw layered decorations (a stack's cards) matte.
- Manual checks: take the window's frame from CGWindowList right before every click (the sheet is movable by its background, so it drifts), or the click lands in the owner's apps or flips a setting.
- XCUITest and System Events type through the active keyboard layout: switch to ABC first when the owner's Russian layout is active, or the typed text comes out garbled. System Events `click at` is an Accessibility press, not a mouse event; post a `CGEvent` to test mouse monitors.
- UI tests on the owner's Mac need the owner to authenticate Automation Mode. When that times out, check flows by hand with System Events (see memory notes).
- Debug builds started with `-recoveryFolderPath` (UI tests, manual checks) keep the settings, the last note, carets and gallery choices in the `io.github.qarge.Leaf.testing` defaults domain (`Preferences.store`), so they never touch the owner's values. The notes folder stays in the standard domain, where launch arguments land. XCUITest queries for menu bar items must be scoped to the status item: main-menu items get identifiers from their selector names.
