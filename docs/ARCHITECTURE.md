# Leaf Architecture

This document describes how Leaf is built. The reasoning behind each key decision is in the [ADRs](adr/).

## Goals, in priority order

1. **Data safety.** Typed text survives crashes, power loss, sync conflicts and full disks.
2. **Responsiveness.** The sheet appears in under 100 ms, a keystroke takes under 16 ms even in 10,000-line notes, and a note opens in under 200 ms.
3. **Features.**
4. **Looks.**

## Repository layout

```
Package.swift          SwiftPM package: all testable logic
Sources/
  LeafCore/            notes on disk: NoteText (frontmatter), NoteNaming, NoteStore, Autosaver, FolderWatcher
  LeafCrashWriter/     helper executable for crash tests (not shipped)
Tests/
  LeafCoreTests/       Swift Testing suites
project.yml            XcodeGen spec for the app and UI tests (Leaf.xcodeproj is generated, not committed)
App/                   macOS app target: AppKit shell, sheet panel, hotkeys, menu bar, settings, localization
UITests/               XCUITest end-to-end tests
docs/                  this file and the ADRs
scripts/               repository checks (license headers, placeholders)
```

Stage 2 adds these package targets:

| Target | Purpose | Depends on |
|---|---|---|
| `MarkdownEngine` | own incremental Markdown parser producing semantic spans with UTF-16 ranges | Foundation |
| `Editor` | NSTextView (TextKit 2) live-preview editor that turns spans into attributes | MarkdownEngine, AppKit |
| `Search` | SQLite FTS5 (trigram) index and fuzzy matching for ⌘P | LeafCore, MarkdownEngine |

The dependency graph flows one way: `App → Editor, Search, LeafCore`, `Editor → MarkdownEngine`, `Search → LeafCore, MarkdownEngine`. Package targets never import the app.

## Concurrency model

- Swift 6 language mode with strict concurrency checking.
- `NoteStore` is an `actor` backed by its own serial dispatch queue. File coordination and `F_FULLFSYNC` are blocking calls, so they run on that queue rather than on the shared cooperative thread pool.
- `Autosaver` and all UI code are `@MainActor`.
- Values that cross actors (`Note`, `NoteText`, `RecoveryOutcome`) are `Sendable` structs.

## Storage

### On-disk format
- Each note is a UTF-8 `.md` file in the notes folder chosen by the user. Subfolders will become notebooks.
- Each note starts with YAML frontmatter:
  ```markdown
  ---
  id: 2F1C0E7A-6B7B-4E43-9A51-3C1B8D6E0F42
  created: 2026-09-16T21:14:05Z
  ---
  # Shopping list
  ```
  Leaf reads and writes only simple `key: value` lines. Every other frontmatter line, and the body, is preserved byte for byte. A file without frontmatter gets it on its first edit in Leaf. Opening or indexing a file never modifies it.
- **File name = note title.** The title is the first non-empty line with Markdown markers stripped.
  - A note without a title is named `Untitled YYYY-MM-DD HH.mm`, localized.
  - Renames happen only when the sheet hides or the user switches notes, never while typing.
  - Names are sanitized: `/` and `:` are replaced, a leading `.` is removed, the name is NFC-normalized and truncated to 255 UTF-8 bytes.
  - If a name is taken, ` 2`, ` 3` and so on is appended.

### Save pipeline (see [ADR-0005](adr/0005-storage.md))

```
keystroke ─▶ Autosaver (debounce 300 ms, at most 2 s under continuous typing)
          ─▶ NoteStore.save
               1. write a recovery journal entry   ~/Library/Application Support/Leaf/Recovery/<id>.json
               2. NSFileCoordinator (.forReplacing):
                    if the disk content differs from our last known base → copy the disk version to "<name> (conflict …).md"
                    write a temp file in the item-replacement directory, F_FULLFSYNC, FileManager.replaceItemAt
               3. remember the new base (SHA-256), delete the journal entry
```

A forced flush (`Autosaver.flush`) happens when the sheet hides (Esc), before switching notes, on system sleep and when the app quits (`applicationShouldTerminate` waits for it). Sudden termination is disabled while unsaved changes exist.

`replaceItemAt` is used instead of `Data.write(options: .atomic)` because it keeps the file's creation date, Finder tags and extended attributes.

### Recovery on launch
Entries left in the journal are replayed:
- if the file already holds the journaled text, the entry is deleted;
- if the file is unchanged since the journaled base, or is missing, the text is written back;
- otherwise the file changed elsewhere, so the journaled text is saved as a conflict copy.

### External changes
`FolderWatcher` (FSEvents) reports changed paths. For the open note:
- no unsaved edits → reload from disk, keeping the caret position;
- unsaved edits → save immediately, so the conflict check in step 2 keeps the external version as a copy.

Stage 3 adds a three-way merge.

## The sheet window

- `SheetPanel` is a non-activating `NSPanel` with level `.floating` and `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`. It is created once at launch and hidden with `orderOut`, never closed, so showing it only takes `orderFrontRegardless` + `makeKey`.
- The show time is logged with an `OSSignposter` interval named `ShowSheet`.
- The app never activates, so the panel forwards unhandled key equivalents (⌘C, ⌘V, ⌘Z, …) to the main menu itself.
- The global shortcut uses KeyboardShortcuts (Carbon `RegisterEventHotKey`, which needs no Accessibility permission). The default is ⇧⌘Space and can be changed in Settings.
- Menu bar: `NSStatusItem`. Dock icon: `NSApp.setActivationPolicy`. Launch at login: `SMAppService.mainApp`.

## Testing

| Layer | Tool | Notable tests |
|---|---|---|
| LeafCore | Swift Testing (`swift test`) | frontmatter round-trips byte for byte (emoji, Cyrillic, CRLF, BOM); **SIGKILL crash test** with a real writer process; journal recovery; read-only folder; concurrent saves; external writes during saves |
| App | XCUITest (`xcodebuild test`) | show the sheet from the menu bar → type → Esc → relaunch → text persisted |
| Manual | checklist in the stage report | real global hotkey over a full-screen app and on another Space |

XCUITest cannot reliably press a Carbon global hotkey, so the UI tests trigger the same action from the menu bar.

## Dependencies

| Component | Used for | License | Shipped | Since |
|---|---|---|---|---|
| [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 3.1.0 | global hotkeys and the shortcut recorder | MIT | yes | Stage 1 |
| SQLite (system `libsqlite3`) | FTS5 search index | public domain, part of macOS | no | Stage 2 |
| [gemoji](https://github.com/github/gemoji) data | emoji shortcodes | MIT | yes (data) | Stage 2 |
| [Sparkle](https://sparkle-project.org) 2 | automatic updates | MIT (+ BSD and zlib components) | yes | once a Developer ID exists |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | generates the Xcode project | MIT | no (dev tool) | Stage 1 |
| swift-format | formatting and lint (bundled with the toolchain) | Apache-2.0 | no (dev tool) | Stage 1 |
| [actions/checkout](https://github.com/actions/checkout) | CI | MIT | no | Stage 1 |
| [CLA Assistant Lite](https://github.com/contributor-assistant/github-action) | CLA signatures on pull requests | Apache-2.0 | no | Stage 1 |

Rejected: swift-markdown and cmark-gfm ([ADR-0004](adr/0004-markdown-parser.md)); GRDB, because the system SQLite is enough ([ADR-0006](adr/0006-search.md)); Highlightr and highlight.js, because they need JavaScriptCore; Yams, because flat frontmatter is a few lines of our own code.
