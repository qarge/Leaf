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
- **No Claude session links and no Claude attribution** in commit messages or PR descriptions (the owner's rule, audit LIC-2). `.claude/settings.json` turns Claude Code's attribution off (`"attribution": {"commit": "", "pr": "", "sessionUrl": false}`); keep it, it travels with the repository to sessions that are not on the owner's Mac. Commit messages are checked by the owner's Mac-wide git hooks (`hook.no-claude-attribution-*` in `~/.gitconfig`, running `~/.config/git/hooks/no-claude-attribution` on commit-msg and pre-push in every repository), not by a hook in this repository: `scripts/git-hooks/commit-msg` and `scripts/install-git-hooks.sh` were retired on purpose on 2026-10-10 ([ADR-0016](docs/adr/0016-commit-message-check.md)). Never recreate them or set `core.hooksPath` for this. If `git hook list commit-msg` does not list `no-claude-attribution-msg`, tell the owner. `Co-Authored-By:` lines that credit Claude are refused too. When the hook refuses a commit, remove the lines it names; never skip it (`--no-verify`).
- Priorities, in order: **data safety > responsiveness > features > looks.**
- Ask instead of guessing when a requirement is ambiguous.
- A cleanup is in progress ([docs/audit/CLEANUP-2026-10-27.md](docs/audit/CLEANUP-2026-10-27.md)): one code style and one look across the app; no new features until it is done.
- Code follows [docs/standards/CONVENTIONS.md](docs/standards/CONVENTIONS.md); the look, the components and the UI's words follow [docs/standards/DESIGN_SYSTEM.md](docs/standards/DESIGN_SYSTEM.md). Read the one you need before you change anything.
- EGM artifact directory: docs/egm
- At the end of every stage:
  - all tests pass, the app builds and lint is clean;
  - README (roadmap checkboxes), CHANGELOG and [docs/HISTORY.md](docs/HISTORY.md) are updated, and this file or `docs/standards/` when a rule changed;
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
scripts/check-design.sh                       # the rules of docs/standards/ a script can check (reports only until cleanup phase 6)
git hook list commit-msg                      # lists no-claude-attribution-msg: the owner's global commit check is on (ADR-0016)
```

## Architecture (summary)

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and the ADRs in [docs/adr/](docs/adr/).

- `Package.swift` (root) holds the testable logic. Modules are added only when they get code.
  - `LeafCore` — notes on disk, frontmatter, `NoteStore` (safe save, recovery journal, conflict copies), `Autosaver`, `FolderWatcher`. Foundation only.
  - `LeafCrashWriter` — helper executable used only by the crash tests.
  - `MarkdownEngine` — own incremental parser (`MarkdownDocument`), Foundation only. The supported dialect and deviations are listed in `docs/ARCHITECTURE.md#markdown-dialect-markdownengine`. Any change must keep the randomized incremental-vs-fresh equivalence test passing.
  - `Editor` — `MarkdownEditor`: a live-preview NSTextView on TextKit 2 (AppKit, default MainActor isolation). It mirrors storage edits into `MarkdownDocument` and styles for display only. See `docs/ARCHITECTURE.md#live-preview-editor-editor`.
- `project.yml` (XcodeGen) defines the app target `Leaf` (`App/`) and the UI tests `LeafUITests` (`UITests/`). The app is a thin AppKit layer: the sheet panel, hotkeys, menu bar and settings. `SheetController` is split by part into `App/SheetController+….swift` extensions; their stored properties live in the class body in `SheetController.swift`, and a member another part uses is internal, the rest private.
- Minimum macOS is 15. Swift 6 language mode with strict concurrency.

Storage invariants (see ADR-0005). Never weaken them:
1. `.md` files in the user's folder are the source of truth. Every index is a cache.
2. A save always goes: recovery journal → coordinated safe write (temp file + `F_FULLFSYNC` + `replaceItemAt`) → delete the journal entry.
3. If the file changed on disk since our last read or write, both sides are merged line by line; when they touched the same lines, the other version is kept as a conflict copy **before** we overwrite. Nothing is ever silently discarded.
4. Frontmatter lines we do not understand, and the note body, round-trip byte for byte.
5. A note file is deleted only when it holds nothing anyone wrote: a whitespace body and only Leaf's own frontmatter keys, checked again on disk under file coordination (`NoteStore.deleteIfBlank`).

## Status

- **Stages.** Stage 1 (foundation) was done on 2026-09-16, Stage 2 (MVP) on 2026-09-18, Stage 3 on 2026-09-26. Stage 4 is in progress (the owner chose the order on 2026-09-29: reliability first); what it still lacks is on the roadmap in [README.md](README.md#planned-features).
- **History.** What was built, decided and fixed, stage by stage and request by request, is in [docs/HISTORY.md](docs/HISTORY.md) (the owner moved it out of this file on 2026-10-28). Add to it at the end of every batch of work.
- **Not yet checked by hand** (since Stage 1): the sheet over a full-screen app and on another Space; a notes folder in iCloud Drive; the emoji picker (the system viewer from the sheet too), IME and VoiceOver inside the non-activating panel.
- **Encrypted notes** ([ADR-0018](docs/adr/0018-encrypted-notes.md); the owner skipped the questions, so every choice there is Claude's, for the owner to review). Not built yet: changing the password, forgetting the kept one, notes tied to an app or a website.
- **Audits** are in `docs/audit/` (reports, `PROGRESS.md`); the tags `pre-audit-baseline`, `pre-audit-2026-10-01` and `pre-cleanup-2026-10-27` mark the code before each.

## Standards

- **Code:** [docs/standards/CONVENTIONS.md](docs/standards/CONVENTIONS.md). Read it before writing or changing Swift.
- **Look, components and the UI's words:** [docs/standards/DESIGN_SYSTEM.md](docs/standards/DESIGN_SYSTEM.md). Read it before changing anything a person sees or reads.
- A rule changes in those documents first, then in the code. The sections below hold what they do not: product decisions, storage, safety and the editor's architecture, and working on the owner's Mac.

## Product decisions (the owner's; never undo them)

- Leaf has two searches: the gallery's (⌘F/⌘P there) and ⌘F inside a note. Do not add a third; a separate ⌘P switcher over a SQLite index was tried and removed (ADR-0006).
- Version history was built and then removed at the owner's request (2026-09-19); do not bring it back. Quick capture and the Inbox were removed on 2026-10-06 (shortcuts, menu items, the Add to Leaf Inbox service, `leaf://append`, the Shortcuts action); the New Leaf Note service remains (`Config/Info.plist` merged into the generated Info.plist, `SheetController.captureNewNote`).
- Shortcuts. The main shortcut already shows the last note, so there is no "last note" shortcut. The global ones are ⌥Space, ⌃⌥N, ⌃⌥G and ⌃⌥D; a new command never gets a global default: what is used with the sheet in front is an in-sheet shortcut. Shortcuts follow `ShortcutRules`; one saved before the rules is flagged, never removed. Every shortcut has a default that follows `ShortcutRules`, and the button inside each recorder puts it back (`KeyboardShortcuts.reset`). `dropOldGlobalDefaults` removes the old stored ⌃⌥ defaults once (never in testing runs). A default, once stored, stays: changing `initial:` in code does not reach Macs that ran the older one. Copy Code Block is ⌃⌘C, not ⇧⌘C: clipboard managers such as the owner's Maccy take it.
- ⌘Q while the sheet is open and Leaf inactive hides like Esc (`AppDelegate.quitOrHideSheet`). ⌘-click follows `LinkPolicy` only: http/https/mailto open, `file:` is shown in Finder and never opened, `leaf://` and wiki links open a note, anything else asks with Cancel as the default.
- Frontmatter is only a `---` block of `key: value` lines (`NoteText.holdsKeyValuePairs`).
- The archive is a folder, not a frontmatter flag: ⌘E moves the note into `Archive/` as `<name> YYYY-MM-DD.md` (`NoteStore.archive`/`unarchive`). It can be off (`archiveEnabled`): `KeyboardShortcuts.Name.inSheet` drops `.sheetArchive`, `validateMenuItem` hides File's item, the gallery and the More menu leave it out; switching it off with archived notes asks (`archivedNotes`, `moveArchivedBack`).
- The trash is `.trash` in the notes folder; `deleteForever` works only there, and a notebook's notes stay together as a stack in `.trash/<Notebook>/` ([ADR-0014](docs/adr/0014-trash-stacks.md)). Pictures go to the macOS Trash with the last note that links to them, only when a note is deleted forever ([ADR-0015](docs/adr/0015-attachments.md): links read from the files, no index; `Attachments.stillNamed` keeps everything when a note or a folder cannot be read or is an iCloud placeholder); pictures orphaned by editing are not swept.
- Notebooks are folders in the notes folder, colour labels the `color` key. `deleteNotebook` sends the notes to the trash and removes the folder only when nothing else is in it. A notebook's icon is `notebookIcons` (folder name → SF Symbol), moved on rename and dropped when the folder goes. Back returns to the notebook (or the archive) the open note lives in.
- A picture's width is written `![alt|300](file)` (Obsidian's form). In a table, Return goes down the column (`EditCommands.tableRow`); ⇧Return puts an empty line under the row, above it at the row's start, above the table from the header or delimiter row (`EditCommands.tableSplit`: the rows under it become plain text, nothing is copied); a row emptied in the middle goes, as one undo (`removeEmptiedTableRow`). The owner asked to redesign only the tables, not the rest of the rendering, beyond the values DESIGN_SYSTEM.md sets (DS-3.23, DS-3.24; the owner's choice of 2026-10-28).
- Templates and today's note come from `NoteTemplate`; today's note is found by its title (`2026-09-30`). A started note is not saved until something is typed.
- Fonts: nothing is bundled; never add Google Fonts or font files without the owner ([ADR-0012](docs/adr/0012-fonts.md)).
- Imports only add, into a new notebook, and only the checked notes come in. Never run the Apple Notes import on the owner's Mac without asking: it reads their Apple Notes.
- A note is open in one place only, the sheet or its own window (`StickyNoteWindow`, restored from `stickyNotes`); sheet commands are disabled while a note's window is key. Encrypted notes never open in their own windows.
- Every copy Leaf makes carries `org.nspasteboard.source` (`NSPasteboard.markAsCopiedHere`); a new copy path must call it.
- Settings close what floats over them when the sheet hides (`Notification.Name.sheetDidHide`); Show in Finder anywhere goes through `SheetController.showInFinder`, which hides the sheet when that setting is on. To ask whether the sheet is up, use `sheetShown`, never `panel.isVisible`.
- Settings are built offscreen after launch (`prepareSettings`) and are lazy, so they open at once.
- No app icon yet (the owner's word).

## Storage and data rules

Each of these guards against a loss an audit or a review found. Never weaken one.

- `Autosaver.hasUnsavedChanges` turns false as soon as a save takes the text; check `isIdle` before loading anything into the editor.
- A note file that exists but cannot be read must stop a write (`NoteStore.existingData`); never `try?` a read that decides whether to overwrite.
- After any `await` in `SheetController`, check that the note or store in view is still the one the call started with before assigning `self.note`/`self.store`.
- Nothing may be awaited between `SheetController.settleEdits()` and loading another note into the editor (`display`): a key pressed during an await goes into the text being replaced. New paths that switch notes go through `switchTo`, or call `settleEdits()` right before `display`.
- A new path that opens a note into the sheet or a window calls `holdOpening` before its first await: until `note` or a window names it, the self-delete check could move it to the trash under the editor, and every later save would go into `.trash`.
- `NoteStore.summaries` is `@concurrent nonisolated`, so saves never queue behind a folder scan; keep it free of store state.
- Moves go through `coordinatedMove`, which moves only a file inside the store's notes folder or archive (`NoteStoreError.notInStore`) and points leftover journal entries at the new place before it moves the file. A note whose entry cannot follow it does not move; an entry that stays unreadable is named in the error (`NoteStoreError.unreadableJournalEntry`) for the person to move away. Never drop a journal entry, it can hold text newer than the file. `deleteIfBlank` removes only an entry of Leaf's own blank text; an entry recovery could not read or move aside is moved before the note's next journal write (`unparked`). Recovery takes a note's own entry before its parked `-unrecovered-` ones, and parked ones newest first; once one of a note's entries is not recovered, its older ones wait with it. When the journal cannot be listed, or a parked entry's date cannot be read, recovery throws and takes nothing on a guess; until the store has written a note's entry itself, it moves one found under the note's name aside first (`recoveryIncomplete`). A note leaving the trash loses its trash-date attribute.
- Moving a note out of the trash or the archive must not need its text: a file Leaf cannot read as text keeps its own name.
- A change to Leaf's own keys (pin, colour) of a note open in its own window goes through `StickyNoteWindow.change`, or the window's next save undoes it.
- A new own frontmatter key joins `NoteStore.ownKeys`, or a note holding only Leaf's keys stops counting as blank. Self-deleting notes (`delete-after`/`deletes`, `SelfDelete`, [ADR-0017](docs/adr/0017-self-deleting-notes-and-reminders.md)): only the editors' saves renew the day, own-key changes (pins, colours) never do; conflict copies drop both keys; a period over `SelfDelete.longestPeriod` is malformed, and malformed keeps the note.
- Encrypted notes (the body is one `-----BEGIN LEAF ENCRYPTED NOTE-----` block, `NoteCipher`; frontmatter, the title and pictures stay plain):
  - A locked note's block never goes into an editor: `display` loads an empty, read-only text and shows `lockView` (`noteContent`). Code that copies `editor.text` into the note must skip a locked one (`note.isLocked`), as `flush`, `saveCurrentText`, `rememberCaret` and `change` do.
  - `NoteStore.save` refuses plain text for a note sealed on disk (`encrypted`, `NoteStoreError.locked`), also for one sealed on another Mac since the last read: the write checks the file it finds. Only `removeEncryption` writes it plain. Two sealed bodies are never merged line by line.
  - Only the sheet's note is ever unlocked; it locks again when the sheet hides (`lockNoteAfterHiding`).
  - Touch ID is a Secure Enclave key holding the password (`NotesPassword`, in `Preferences.store`): an ad-hoc build cannot use the data protection keychain (-34018). Testing runs keep no password, so UI tests type it and Touch ID never asks; never trigger Touch ID from a test.
- Backups ([ADR-0013](docs/adr/0013-backups.md)): `Backups.prune` never deletes a backup that holds the notes folder or the archive in use; each backup run writes its own `.partial` folder, and leftovers are removed only once a day old. A file or a folder a backup cannot read fails it, never leaves notes out. A restore loses nothing: a backup first, differing files to `.trash`, then the notes folder opens again, also when the restore fails partway.
- Pasted pictures are claimed at once (`Attachments.reserve`) and read, converted and written off the main thread (`PastedPicture`).
- "Is inside a folder" is `Backups.isInside` (whole path components, links followed), never a bare `hasPrefix` on paths: `/Export-private` starts with `/Export`. (`lastNote` compares with a trailing `/`, which is safe.)
- Reminders (`ReminderClock`) are read from the note summaries at folder open and a second after any change in the folder, with one `Timer` and `remindersCheckedUpTo`, so missed ones show at the next start and none twice (`Reminder.isDue`). A `Timer` stands still while the Mac sleeps: the reminders are refreshed on wake and on clock or time-zone changes. A notification click waits in `pendingLinks` until the folder is open and selects the item's line by its whole text (`FindMatches.line`; `FindMatches.first` matches any one word).

## Security rules

- What another program hands Leaf (a Service's pasteboard, a `leaf:` link, a Shortcuts action) is text only, put in through a private pasteboard (`SheetController.pasteboard(holding:)`); a file it names is never read.
- A file name made from outside input is checked where the path is made: `Attachments.reserve` refuses an extension that is not ASCII letters and digits, and `data:` pictures come in only as `HTMLToMarkdown.pictureExtensions`.
- The `leaf:` link a ⌘-click follows without asking is the one `LeafLink` carries out (both read `URLComponents`); `LinkPolicyTests.aLinkThatDoesNotAskNeverWrites` holds crafted delimiters.
- HTML export escapes by Unicode scalar and allows only `LinkScheme.safe` (http(s), mailto), file, ftp and relative links; a link's scheme is read by `LinkScheme.of` alone, in the editor and the export; AppKit's HTML import (PDF, rich text) gets `webImages: false`. Exported wiki links are `./Name.md`; a `%` followed by two hex digits is kept, any other is encoded.
- Exports carry their pictures: found by `MarkdownEditor.pictureURL`, the editor's own rule; HTML holds stored ones as `data:` addresses (`pictureAddress`, never a scheme the note wrote), copied rich text includes RTFD, and rich text of a note with stored pictures is saved as `.rtfd` (the owner's choice; `Export.write` decides by the name's extension).
- Another program is run through `ExternalProgram` (LeafCore): both of its streams read at once and a time limit. `scripts/update-emoji-data.sh` uses gemoji's file only if its SHA-256 matches.
- Inline parsing stays linear on hostile lines: nothing in `InlineParser` may scan to the line's end once per marker or remove from the middle of an array; a new inline construct gets a case in `PerformanceTests.pathologicalLine`.

## Editor rules

- Live-preview styling is display-only, via `NSTextContentStorageDelegate`. Never write styling into `NSTextStorage`.
- Widgets are drawn by `nonisolated` `NSTextLayoutFragment` subclasses, not attachments.
- Never touch `NSTextView.layoutManager`: it silently switches the view to TextKit 1.
- Never use `NSIntersectionRange` to clamp a caret: it turns an empty range at the end of the text into `{0, 0}`.
- For on-screen geometry use `MarkdownEditor.containerRect(of:)`, which lays out the viewport first. `enumerateTextSegments` and `firstRect(forCharacterRange:)` report wrong y positions for just-edited lines.
- TextKit 2 reuses layout fragments on `invalidateLayout`: anything a fragment draws from `Decorations` (offsets, widths, hover) changes only through `invalidateDisplay`, which makes the paragraphs and fragments again.
- The editor's find matches are recomputed on every edit and on `load()`; per-note caches (table widths, pictures, failed pictures) are reset in `load()`.
- Tags and wiki links: `TagSyntax.isNameCharacter` is the one rule both the parser and the editor's suggestions use. `SheetController.refreshSuggestionSources()` fills `MarkdownEditor.noteTitles` and `knownTags` from the note summaries on every note switch, never per keystroke: a full scan is too slow.
- New editing commands go into `EditCommands` as pure functions with before → after tests ([CONVENTIONS.md CV-13.9](docs/standards/CONVENTIONS.md#13-tests)).
- Wide blocks: a table row off the caret is one line (`.byClipping`) drawn moved by its table's sideways offset; the row at the caret is raw Markdown and wraps, never moved, because the caret and selection are drawn where TextKit laid the text out. A click on a moved row places the caret itself (`sidewaysShift(at:)`), since AppKit's drag tracking would select towards the unmoved pointer. The caret's cell is counted by the pipes (`TableLine.cellIndex`), never by the parser's trimmed cell ranges: an empty cell's range lies after its spaces. A picture's room under its line is paragraph spacing (`ParagraphStyler`, `DecoratedLayoutFragment.room`); its frame starts under the fragment's last line of text.
- Scrolling is Leaf's own (the owner's request, 2026-09-29): `SheetPanel.sendEvent` hands every scroll-wheel event to `DirectScrolling` (Editor) and never to the views. It moves the innermost scroll view under the pointer that has room, exactly by the event's delta, clamped to the clip view's travel (its own `contentInsets` included); sideways deltas move only a table or a picture wider than the text. Momentum is applied the same way (the owner wants the glide), so a swipe glides and stops dead at an end, like hitting a wall; a gesture and its momentum stay with the scroll view they began in. Do not bring back elasticity tweaks, KVO or clip view subclasses: they fought AppKit's concurrent scrolling and drew the text twice.
- `Spikes/TextKit2` is a throwaway benchmark harness. Keep it until the Editor has its own benchmarks.

## Working on the owner's Mac

- **The owner runs the installed app** (2026-09-28): `scripts/install.sh` builds Release into `build/Install`, asks every running Leaf to quit (never kills it; it stops if Leaf is still running after 20 s), replaces `/Applications/Leaf.app` and starts it. Run it at the end of every batch of changes, so the owner always has the newest build running. XCUITest ends a running app with the same bundle ID before its own launch, and not gently: before `xcodebuild test`, quit the installed Leaf (`osascript -e 'tell application id "io.github.qarge.Leaf" to quit'`) and run `scripts/install.sh` afterwards.
- Never start a Release build by hand for a check: `-recoveryFolderPath`, `-testingLinks` and `-resetTestingSettings` work in Debug only, so a Release build runs as the owner's Leaf (their settings domain, recovery folder and Spotlight index) whatever folders it is given. Check a Release build with `codesign -d --entitlements -` and `scripts/install.sh` only.
- Debug builds started with `-recoveryFolderPath` (UI tests, manual checks) keep the settings, the last note, carets and gallery choices in the `io.github.qarge.Leaf.testing` defaults domain (`Preferences.store`), so they never touch the owner's values; the notes folder stays in the standard domain, where launch arguments land. They share the bundle ID with the installed Leaf, so they must not touch anything keyed by it outside their own folders and defaults domain. Testing runs (`Preferences.isTestingRun`) skip the sheet's frame autosave and Spotlight, and never call `UNUserNotificationCenter` (the notification settings belong to the bundle ID); they log "Reminder due (testing run, not shown)" instead.
- KeyboardShortcuts keeps shortcuts in the standard defaults domain, shared with the installed Leaf even in testing runs: UI tests never record a shortcut, and manual checks never press a recorder's reset button (it writes to the owner's defaults); to look at it, show it in a local Debug build that is never committed. Frame autosave (`NSWindow Frame Sheet`) also writes to the standard domain in testing runs: a check that resizes the sheet calls `setFrameAutosaveName("")` first.
- An ad-hoc Leaf gets no notification prompt: macOS refuses until notifications are turned on for Leaf in System Settings, and Leaf says so once per run (`showNotificationsOffAlert`).
- UI tests:
  - launch with `-resetTestingSettings YES` (except a relaunch that checks remembered state) and `-welcomeShown YES`, with the Mac's text substitutions off, and restore the clipboard;
  - never press global-looking shortcuts that other apps may own, and never open URLs (`XCUIApplication.open`, `open`): LaunchServices starts extra copies of Leaf; use `-testingLinks`;
  - never type non-ASCII (`typeText`): it switches on the "Unicode Hex Input" layout and leaves it in the owner's input sources; put the text on `NSPasteboard` and press ⌘V. Typing goes through the active keyboard layout: switch to ABC with `TISSelectInputSource` before a run that types, and put the owner's back after;
  - open the leaf's menu only through `chooseFromStatusMenu` (its items exist while it is closed: wait for `isHittable`, click by coordinate); scope queries for menu bar items to the status item, since main-menu items get identifiers from their selector names;
  - Settings are a lazy stack (scroll a card into view before looking for its controls), and a `Text` given an `accessibilityLabel` shows it as the static text's `value`, not its `label`;
  - they need the owner to authenticate Automation Mode; when that times out, check flows by hand with System Events (see memory notes).
- Manual checks: take the window's frame from CGWindowList right before every click (the sheet is movable by its background, so it drifts), or the click lands in the owner's apps or flips a setting. System Events types through the active layout too, and its `click at` is an Accessibility press, not a mouse event; post a `CGEvent` to test mouse monitors.
- Profiling: never `xctrace record --launch` (it starts `/Applications/Leaf.app`, not the build); launch the build yourself and `--attach`. Release builds carry no `get-task-allow` (audit SEC-9): profile a Debug build, or build Release with `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=YES` to attach.
- CI runs on GitHub (`macos-26`) on every push to `main`. It was red from 2026-09-21 without anyone noticing: after a push, look at it (`gh run list --branch main`). The owner pushes; Claude never pushes without confirmation.
