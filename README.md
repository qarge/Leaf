# Leaf

A native macOS notepad that is always one keystroke away. Press a global shortcut and a sheet of paper slides over whatever you are doing, including full-screen apps. Write in Markdown and see it rendered as you type. Press Esc and the sheet disappears. Your notes stay saved even after a crash or a reboot, and everything works offline.

> **Status:** early development. Stages 1 to 3 are done and Stage 4 is under way: a live Markdown editor, notebooks, a gallery with search, a trash, backups, import, `leaf://` links, Shortcuts actions and Spotlight. There is no release yet.

<!-- Screenshots go here:
![The Leaf sheet over a full-screen app](docs/images/sheet.png)
![Notes gallery](docs/images/gallery.png)
-->
_No screenshots yet._

## License: source-available, not open source

Leaf is **source-available**. It is **not open source** in the OSI sense. The code is published under the [PolyForm Noncommercial License 1.0.0](LICENSE).

In short (the [LICENSE](LICENSE) text is what actually applies, and this summary is not legal advice):

| You may | You may not |
|---|---|
| Read, build and run Leaf for any noncommercial purpose | Use Leaf, or code from it, for a commercial purpose without a separate license |
| Use it personally: hobby, study, research, private notes | Sell Leaf or builds of it, or bundle it into a commercial product or service |
| Use it at a charity, school, public research, public health or government organization | Remove the license terms or the `Required Notice` lines when sharing copies |
| Modify it and share copies or changes under the same license, keeping the notices | Sublicense it or transfer your license to someone else |

**Commercial licensing:** if you want to use Leaf commercially, reach the owner at https://github.com/qarge.

## Planned features

Leaf is built in stages. Items marked _(idea from a review of similar apps)_ came from surveying the features of existing notepads.

### Stage 1: foundation ✅
- [x] Repository, CI and legal documents
- [x] Storage layer that never loses data: atomic writes, recovery journal, crash tests
- [x] Floating sheet window toggled by a global shortcut (⌥Space), shown above all Spaces and full-screen apps
- [x] Menu bar icon, optional Dock icon, launch at login
- [x] Universal build for Apple silicon and Intel _(idea from a review of similar apps)_

### Stage 2: MVP
- [x] Live Markdown editor: headings, emphasis, highlights, lists, checklists, code blocks with syntax highlighting, quotes, callouts, links, emoji shortcodes
- [x] Autosave on every change, plus a forced save when the sheet hides, when you switch notes, when the Mac sleeps and when you quit
- [x] Multiple notes: New Note in the sheet (⌘N) or from anywhere (⌃⌥N); a note you emptied is removed when you start a new one
- [x] Notes gallery of tiles (grid or list) with its own shortcut (⌘O), sorting and pinning
- [x] Search over all notes, from the gallery
- [x] Window transparency and vibrancy, built-in fonts, light, dark and system themes, Settings
- [x] Find inside a note (⌘F) with every match highlighted
- [x] Welcome screen on first launch: a short tour of the basics and a chance to set or keep the shortcuts
- [x] Keyboard shortcut cheat sheet _(idea from a review of similar apps)_
- [x] "Archive sheet": ⌘E moves the note into the `Archive` folder with the date in its name and starts a new one; the archive can be switched off _(idea from a review of similar apps)_

### Stage 3
- [x] GFM tables with visual editing, images stored next to the note
- [x] Downloadable and custom fonts: any font on the Mac, fonts Apple offers to download, and font files you add
- [x] Trash and merging of external edits (version history was dropped at the owner's request)
- [x] Export to Markdown, HTML, PDF and RTF, and copying a note as rich text
- [x] Tags and wiki links (with find and replace with regular expressions, and the word count)
- [x] Outline panel for jumping between headings _(idea from a review of similar apps)_

### From the 2026-09-22 audit
Left for later on purpose; details in [docs/audit/AUDIT-2026-09-22.md](docs/audit/AUDIT-2026-09-22.md).
- [x] Write pasted and dropped pictures in the background, so a large one never stalls typing (CP-10)
- [x] Segmented controls in Settings reachable from the keyboard (A11Y-3)
- [x] VoiceOver reads shortcut keys by name, not by symbol (A11Y-4)
- [x] The code block's Copy button reachable by keyboard and VoiceOver (A11Y-5)
- [x] One link policy for the editor and the export: both read a link's scheme the same way and agree on the safe ones
- [x] Split the sheet controller into smaller parts: window, note session, gallery actions, export and alerts
- [x] Self-contained exports: pictures inside HTML and rich text, not only in PDF
- [ ] App Sandbox with a security-scoped bookmark for the notes folder, before a Developer ID release
- [x] Remove the Claude session links from the Git history (LIC-2): done on 2026-09-26, see [docs/maintenance/strip-session-links.md](docs/maintenance/strip-session-links.md)

### Stage 4 and later
- [x] Backups into Leaf's own folder or one you choose, by hand or once a day, and a restore that loses nothing
- [x] A macOS Service that makes a note of the text selected in any app (the clipboard captures and the Inbox were removed on 2026-10-06)
- [x] Every command a click away: New Note, Find and a More menu over a note, Format in the right-click menu, New Note and Search in the gallery
- [x] Pictures go to the macOS Trash with the last note that links to them
- [x] Slide-from-edge and centered window modes
- [x] Notebooks (folders you can rename, give an icon and delete), color labels, filters, back and forward between notes
- [x] A trash that keeps each notebook's notes together and puts them back, all at once or the ones you choose
- [x] Notes in their own small windows beside the sheet, several at once, back after a relaunch
- [x] `leaf://` links, Shortcuts actions and notes in Spotlight
- Share Extension (needs a Developer ID signature to load reliably)
- [x] Import from Apple Notes and from Markdown or text files or folders of them (a Bear or Obsidian export), choosing which notes come in
- [x] Daily notes and templates, focus and typewriter modes
- [x] Tables drawn as a grid that scrolls sideways, with a menu for rows, columns and alignment; pictures resized by their corner
- [x] A VoiceOver audit of every screen: each control named, with its state, and reachable ([report](docs/audit/VOICEOVER-2026-10-15.md))
- [x] Self-deleting notes: a note goes to the trash after a day, a week or a month without an edit
- [x] Checklist reminders: `(@2026-10-16 15:00)` in an item, set from Remind Me, shown as a notification
- [x] Encrypted notes: Touch ID (on this Mac) or a password of their own seals the whole note in its file, apart from its title
- Notes tied to an app or a website
- LaTeX math, Mermaid diagrams
- CLI tool and a local MCP server
- Homebrew cask _(idea from a review of similar apps)_

## Requirements

- macOS 15 Sequoia or later
- To build: Xcode 26 or later (Swift 6.2+) and [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Building and running

The quickest way is one command, which builds a Debug copy into `build/` and launches it:

```sh
brew install xcodegen
scripts/run.sh
```

`xcodebuild build` on its own only builds the app; it does not launch it.

**What to expect after launch:** Leaf has no Dock icon and opens no window. It lives in the menu bar (the leaf icon).

- **Show the sheet:** press **⌥Space**, or choose *Show or Hide Leaf* from the menu bar icon. Settings decide whether it opens where you left off, the last note, all notes, a new note or search.
- **New note:** press **⌘N** in the sheet, or click the pencil button at its top.
- **All notes:** press **⌘O** in the sheet. Arrow keys choose a note, Return or a click opens it, **⌘F** searches the gallery, Esc hides the sheet.
- **Archive a note:** press **⌘E**, or choose Archive in the note's More menu (the **…** button); it moves to the `Archive` folder with the date in its name. Settings → Storage can switch the archive off.
- **Encrypt a note:** choose Encrypt… in its More menu. By default Touch ID opens it, on this Mac only; Settings → Encrypted Notes can give each new note its own password (with an optional hint) instead, or both, and Change Password… in the More menu changes it. The note locks again whenever the sheet hides. Only its title stays readable: its text, its own frontmatter and its pictures are sealed, and a forgotten password cannot be recovered.
- **Everything else about a note** is in its More menu, and formatting is at the top of the right-click menu, so no shortcut is needed.
- **All shortcuts:** press **⌘/** in the sheet, and change them there. In every app Leaf takes ⌥Space, and ⌃⌥N, ⌃⌥G and ⌃⌥D for New Note, Show Gallery and Today’s Note.
- **Find and replace in a note:** press **⌘F**, then **⌘G** and **⇧⌘G** to step through the matches. The `.*` switch takes a regular expression, and the replace row changes one match or all of them. **Esc** closes it.
- **Search all notes:** press **⌘P** (or **⌘F** in the gallery) and type part of a title or of the text. Arrow keys choose, Return opens the note on the match, Esc goes back.
- **Hide it:** press **Esc**, or click in another app or on the desktop.
- **Settings** (shortcuts, appearance, text, notes folder, launch at login, Dock icon) open inside the sheet: choose *Settings…* in the menu bar icon's menu, or press **⌘,**.
- **Notes** are saved as Markdown files in `~/Documents/Leaf` unless you choose another folder.

Other ways to run it:

```sh
# Xcode: generate the project, open it, pick the "Leaf" scheme and press ⌘R
xcodegen generate && open Leaf.xcodeproj

# Launch a copy that xcodebuild built into Xcode's default DerivedData folder
xcodebuild -scheme Leaf -destination 'platform=macOS' build
open ~/Library/Developer/Xcode/DerivedData/Leaf-*/Build/Products/Debug/Leaf.app
```

Run the tests and the linter:

```sh
swift test                                         # core logic (no Xcode project needed)
xcodebuild -scheme Leaf -destination 'platform=macOS' test   # app and UI tests
swift format lint --strict --recursive Sources Tests App UITests Package.swift
scripts/check-headers.sh                           # license headers
```

The UI tests type through the active keyboard layout. Before any UI test run, switch the keyboard layout to English (ABC or U.S.), and switch it back to the layout you had once the run ends.

## Getting text back

Leaf is built never to lose what you write. If something still went wrong, this is where to look:

- **Unsaved text after a crash** comes back by itself at the next launch, from the recovery journal in `~/Library/Application Support/Leaf/Recovery`. Text Leaf could not write back yet stays there as `.json` files (the note is in the `text` field), and Leaf tries again at every launch.
- **A note changed in two places** (another Mac, another app) is merged line by line. When both changed the same lines, the other version is kept beside the note as `<name> (conflict YYYY-MM-DD HH.mm).md`.
- **Deleted notes** wait in the trash (the gallery's Show menu) for the time chosen in Settings → Empty the trash after (30 days by default). On disk the trash is the hidden `.trash` folder inside the notes folder.
- **Backups** (Settings → Backups) are plain folders of Markdown files in `~/Library/Application Support/Leaf/Backups`, or in a folder you choose, made with Back Up Now or once a day when that is switched on. Restore… puts every note from the backup back; a note that changed since goes to the trash first, so nothing is lost.
- **Encrypted notes** open only the ways they were encrypted with: their own password, and/or Touch ID on the Mac that encrypted them; nothing can recover a lost password, or a Touch ID note once that Mac is erased or replaced. In the file, the text is the block between `-----BEGIN LEAF ENCRYPTED NOTE-----` and `-----END LEAF ENCRYPTED NOTE-----`; Remove Encryption in the More menu writes it, and its pictures, in plain text again. Copies from an encrypted note are marked as concealed, so clipboard managers that follow nspasteboard.org keep no history of them. Backups and other copies made before a note was encrypted still hold its plain text.
- **Pictures** live in `attachments` inside the notes folder. When the last note that links to a picture is deleted forever, the picture goes to the macOS Trash, from where it can still be put back. An encrypted note's pictures are `.leafpic` files there: each opens only through its link inside the note (the key is in the link), so keep the note to keep them readable, and Remove Encryption turns them back into plain files.

## Removing Leaf

1. In Settings, turn off *Launch at login* and *Show notes in Spotlight* (that takes the notes out of Spotlight).
2. Quit Leaf from its menu bar icon, then delete `/Applications/Leaf.app`.
3. Optionally delete `~/Library/Application Support/Leaf` (the recovery journal, the fonts you added and, unless you chose another folder for them, your backups; look in `Recovery` and `Backups` first) and Leaf's settings with `defaults delete io.github.qarge.Leaf`.

Your notes stay where they are, in `~/Documents/Leaf` or the folder you chose, and so do backups in a folder you chose.

## Installing a development build

Leaf builds are not signed with an Apple Developer ID yet, so Gatekeeper will block the downloaded app. After moving `Leaf.app` to `/Applications`, clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Leaf.app
```

## Contributing

Contributions are welcome. Every contributor must sign the [Contributor License Agreement](CLA.md) before a pull request can be merged. See [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md). To report a vulnerability, follow [SECURITY.md](SECURITY.md).

## Documentation

- [Architecture](docs/ARCHITECTURE.md) and [decision records](docs/adr/)
- [Changelog](CHANGELOG.md)
- [Third-party notices](THIRD_PARTY_NOTICES.md)

## License

Copyright (c) 2026 qarge. Licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE).
