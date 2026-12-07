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
  MarkdownEngine/      incremental Markdown parser: MarkdownDocument, BlockParser, InlineParser
  Editor/              live-preview editor: MarkdownEditor, MarkdownTextView, EditCommands, ParagraphStyler, DecoratedLayoutFragment
Tests/
  LeafCoreTests/       Swift Testing suites
  MarkdownEngineTests/ block, inline, incremental-equivalence and performance tests
  EditorTests/         styling, reveal, parser mirroring under random edits with undo, performance
project.yml            XcodeGen spec for the app and UI tests (Leaf.xcodeproj is generated, not committed)
App/                   macOS app target: AppKit shell, sheet panel, hotkeys, menu bar, settings, localization
UITests/               XCUITest end-to-end tests
docs/                  this file and the ADRs
scripts/               repository checks (license headers, placeholders)
```

Stage 2 adds these package targets:

| Target | Purpose | Depends on |
|---|---|---|
| `MarkdownEngine` (done) | own incremental Markdown parser producing semantic spans with UTF-16 ranges | Foundation |
| `LeafCore` | notes on disk; `PictureSealing` reads a note's picture links through `MarkdownDocument` | MarkdownEngine |
| `Editor` (done for Stage 2) | NSTextView (TextKit 2) live-preview editor with display-only styling from spans (ADR-0011) | MarkdownEngine, LeafCore, AppKit |

The dependency graph flows one way: `App → Editor, LeafCore`, `Editor → MarkdownEngine, LeafCore`, `LeafCore → MarkdownEngine`. Package targets never import the app.

## Markdown dialect (MarkdownEngine)

`MarkdownDocument` mirrors the editor's text. Every edit goes through `replaceCharacters(in:with:)`, which re-parses the edited lines, one line on each side, and following lines only while the block state carried between lines differs. That state is "inside a fenced block" and "inside a callout". The call returns the line indices to restyle. Spans have UTF-16 ranges relative to their line and are computed lazily per line.

**Supported:**
- ATX headings `#`–`######`, with an optional closing `#` sequence;
- thematic breaks `---`, `***`, `___`;
- fenced code with ```` ``` ```` or `~~~` and a language;
- block quotes, nested;
- callouts `> [!type]`, with an optional `+`/`-` fold marker and title;
- bullet, ordered (`1.`, `1)`) and task (`[ ]`, `[x]`) list items;
- emphasis and strong with `*` and `_`, following CommonMark delimiter-run rules, including flanking, intraword `_` and the rule of 3;
- `~~strikethrough~~` and `==highlight==`, exactly two characters each;
- code spans and backslash escapes;
- inline links and images `[text](url "title")`; an image's alt text may end with its width in points, `![alt|300](file)` or `![alt|300x200](file)` as Obsidian writes it (only the width is kept: the height follows the picture's proportions). The `|300` is a syntax span, out of the alt text, and the HTML export gives the `<img>` that `width`;
- autolinks `<scheme:…>` and bare `http(s)://` / `www.` URLs;
- GFM tables: a header row, a delimiter row (`|---|:--:|`, which sets the alignments) and rows below it, until a blank line or a line without a pipe. A line is a header only when a delimiter row with the same number of columns follows it, which is the one place the parser looks at the next line (`BlockParser.parse(_:state:nextLine:)`, read lazily);
- `#tags`: after a boundary, never starting with a digit, made of anything but whitespace, punctuation and symbols plus `_`, `-` and `/`, so `#дом/кухня` works; the `#` belongs to the tag span, so it stays visible;
- `[[wiki links]]`: a name with no line break and no other bracket inside; `MarkdownDocument.tags` lists a note's tags in order, without repeats;
- reminders ([ADR-0017](adr/0017-self-deleting-notes-and-reminders.md)): `(@YYYY-MM-DD HH:mm)` or `(@YYYY-MM-DD)` (9:00), Obsidian Reminder's form, the first one in an unticked task item and outside inline code (`ReminderSyntax`, a pass after the inline parse, each `(@` looked at once). The whole `(@…)` is one `SpanKind.reminder(ReminderTime)` span, not syntax, so exports keep it as written; the editor draws it as an orange pill (red once due) and hides its parentheses off the caret line. `MarkdownDocument.reminders` lists them with each item's words and line as written. A minute the clocks skip moves on with them; a day that does not exist never fires;
- **syntax highlighting inside fenced code** with `CodeLexer`:
  - a table-driven lexer for Swift, Python, JavaScript, TypeScript, JSON, shell, Go, Rust, C/C++/Objective-C, C#, Java, Kotlin, Ruby, SQL, YAML, HTML/XML and CSS, including common aliases;
  - it recognizes comments, strings, numbers, keywords, capitalized types, function calls and keys;
  - its state (inside a block comment or a multi-line string) is part of the block state carried between lines, so typing `/*` re-highlights exactly the lines below until the state matches again.

**Deliberate deviations from CommonMark and GFM**, chosen for a line-based live preview:
- **Inline syntax** never crosses a line break, and a code fence can be indented by any amount. In a table row it is parsed over the whole line, so emphasis opened in one cell can close in the next.
- **Tables** are read outside block quotes only, and every row is one line.
- **Headings and code:** no setext headings (`---` under text is always a break) and no indented code blocks.
- **Not yet supported:**
  - HTML blocks and inline HTML;
  - reference links and definitions;
  - GFM tables (Stage 3);
  - `#hashtag`, `[[wiki link]]` and `(@reminder)` are Leaf's own extensions, not CommonMark.
- **Lazy continuation** of quotes and list items is not modelled: each line is classified from its own prefix.
- **Link destinations** nest parentheses at most 32 deep, a limit CommonMark allows and cmark also sets.

**Guarantee:** randomized tests apply thousands of edits and check after each one that the incremental parse equals a fresh parse of the text.

**Performance, release build, 10,000 lines:** a full parse takes 11 ms, a keystroke with its spans takes 36 µs at p95, and opening a fence at the top takes under 0.1 ms. Inline parsing is linear in the line's length, also on hostile lines (audit PERF-1): a 32,000-character line of `[a](`, `*a` or `==a` parses in about 2 ms. `PerformanceTests.pathologicalLine` compares each such line with one a quarter as long, so a quadratic parse fails on any machine.

## Export (MarkdownEngine, Editor)

- `MarkdownDocument.htmlPage(title:)` renders the note as a standalone HTML page, `htmlBody` just its markup. Blocks come from the line facts and inline markup from each line's spans, so an export shows what the editor shows: headings, lists (including task checkboxes), quotes and callouts, fenced code with its language, highlights, links, images, tags and wiki links (as `Name.md`). Markers (`#`, `**`, `>`, `- [x]`) are spans, and the renderer drops them, so nothing has to be re-parsed.
- Deviations, both from the line-based parser: a list item is one line (a wrapped continuation line becomes a `<br>`), and a blank line closes lists and quotes.
- `Export` (Editor) turns that into files: Markdown is the body as written, HTML the page, and PDF and RTF go through `NSAttributedString(data:options:)` on the HTML. PDF is paginated by `NSPrintOperation` printing an off-screen `NSTextView` to a temporary file. `copyAsRichText` puts RTFD, RTF and the Markdown as plain text on the pasteboard.
- **Pictures inside.** Every export finds a picture by the editor's rule (`MarkdownEditor.pictureURL`). HTML carries a picture stored on the Mac (an image type, at most `largestPicture`) as a `data:` address through `htmlPage`'s `pictureAddress`; pictures from the web, missing files and other files keep their address. PDF and copied RTFD embed what AppKit's HTML import loads. RTF cannot hold pictures, so a note with stored pictures (`Export.hasStoredPictures`) is named `.rtfd` in the save panel, and `Export.write` makes an RTFD package for a name ending in `.rtfd` (the owner's choice of 2026-10-15).
- The app saves through an `NSSavePanel` (File → Export Note), which needs Leaf active, like the folder picker in Settings. Export… in the note's More menu puts a Format menu in the panel (`ExportFormatChooser`), which changes the name's extension as it changes.

## Live-preview editor (Editor)

- **Fonts** ([ADR-0012](adr/0012-fonts.md)).
  - `EditorStyle` holds the text face and the size. `EditorFont` is one of four system designs (via `NSFontDescriptor.withDesign`) or `.family(name)`. The `editorFont` setting stores the design names as before and any other value as a family name. A family resolves through `NSFontManager.font(withFamily:…)` on every use (about 3 µs); its bold member draws headings. A missing family draws in the system face.
  - Setting `MarkdownEditor.style` restyles the loaded text; code blocks stay monospaced. The editor draws no background, so the sheet shows through.
  - `FontLibrary` lists the installed families and the ones Apple offers to download (`kCTFontDownloadableAttribute`, read off the main thread). `download` has the system fetch a family, and gives up after two minutes of stalling. Added font files are copied into `~/Library/Application Support/Leaf/Fonts/` and registered for the process only: at launch (`registerAddedFonts`) and when added.
  - `kCTFontManagerRegisteredFontsChangedNotification` makes `SheetController.fontsDidChange()` restyle the note when a family is chosen, because the setting itself did not change.
  - The chooser (`FontChooser`, the Choose… segment of Settings → Font, which then names the family) is a card over Settings. Each name is drawn in its own face unless the face cannot spell it (symbol fonts, scripts without Latin letters).
- **Plain storage.** `MarkdownEditor` wraps a TextKit 2 `MarkdownTextView`, and `NSTextStorage` only ever holds the plain Markdown.
- **Mirroring.** Every character edit (typing, paste, undo, checkbox clicks, programmatic changes) reaches `NSTextStorageDelegate.didProcessEditing`, which mirrors it into `MarkdownDocument`. A randomized test with undo and redo checks that the mirror always equals a fresh parse. Lines whose block structure changed are refreshed after the edit completes, via `edited(.editedAttributes)`.
- **Display.** `NSTextContentStorageDelegate` returns each paragraph styled by `ParagraphStyler` (ADR-0011). Syntax is hidden with a 0.01 pt clear font, except on lines touched by the selection. When the selection moves, only the lines that were or become revealed are refreshed.
- **Decorations.** `DecoratedLayoutFragment` (`nonisolated`) draws:
  - code block and callout backgrounds;
  - quote and callout bars;
  - bullets, checkboxes and horizontal rules;
  - the copy button of a code block: a label at the right of the opening fence. `copyLabelFrame` is shared by drawing and click hit-testing. A click copies the block without quote markers and shows "Copied" for 1.5 s. The labels are localized by the app.

  Colors are resolved on the main thread for the view's appearance. An appearance change refreshes everything.
- **Find and replace (⌘F).** `FindMatches.Pattern` holds the query, as plain text (case, accents and width ignored) or as a regular expression (`NSRegularExpression`, case ignored; a broken pattern matches nothing and says so). `MarkdownEditor.find(_:isRegularExpression:)` keeps the matches, selects the current one and paints them in `textParagraphWith:` (yellow, orange for the current one). `replaceCurrentMatch` and `replaceAllMatches` write through `shouldChangeText`, each as its own undo step (`breakUndoCoalescing`); `$1` in a replacement fills in a captured group. The app draws the bar; the editor knows nothing about it.
- **Deleting.** ⌘⌫ clears the line; on an already empty line it removes the line break, so holding it keeps deleting upwards.
- **Interaction:**
  - clicking a drawn checkbox toggles it as an undoable edit;
  - ⌘-click follows links through `LinkPolicy` (the owner's rules, audit SEC-1): `http`, `https` and `mailto` open at once (any case); `file:` links are only shown in Finder, never opened or run, and a missing file is reported; `leaf://Note%20name` (or `leaf:Note name`) and `[[wiki links]]` open a note in the sheet; every other scheme asks first, showing the full address, with Cancel as the default; links without a scheme are not followed. The scheme is read by `LinkScheme` (MarkdownEngine), which the HTML export shares: an exported page keeps `LinkScheme.safe`, `file` and `ftp` links and makes every other scheme a dead link;
  - Esc is forwarded to the sheet.
- **Undo.** Each editor has its own undo manager, cleared on `load`.
- **Input commands.** `EditCommands` are pure functions of the text, its parse and the selection, and return one `TextEdit`. The editor applies it as a single undoable change through `shouldChangeText`/`didChangeText`. A command returns `nil` when it does not apply, and the text view then does its default thing. Commands are skipped while an input method is composing.
  - **Return:**
    - continues bullet, ordered (number + 1) and task items (a new task starts unchecked) and quotes, keeping quote and indentation prefixes;
    - on an empty item, outdents it if it is nested, otherwise removes the marker; on an empty quote line, removes the `>`;
    - inside fenced code, keeps the line's indentation.
  - **Tab / Shift-Tab** indent or outdent every list item touched by the selection by one tab (a tab counts as 4 columns). Outside lists they behave normally.
  - **Formatting:** ⌘B `**`, ⌘I `*`, ⌘⇧X `~~`, ⌘⇧H `==` wrap or unwrap the selection. An empty selection inserts a pair with the caret inside, and `*` respects `**` and `***` runs. ⌘K inserts `[text]()` or `[](url)`.
  - **Suggestions** (`CompletionPanel`, a non-activating child panel under the text) offer up to 8 rows for the three things typing can complete: `:shortcode`, `[[note name` and `#tag`. Arrows move the selection, Return or Tab insert, Esc closes the suggestions (not the sheet), and a click picks one. Each row carries the text it types, so accepting one is a single replacement.
  - **Emoji shortcodes.**
    - Typing `:` plus two or more letters outside code shows suggestions (shortcode prefix matches first, then substrings and tags).
    - A complete `:shortcode:` is replaced by its emoji as soon as the closing colon is typed; undo brings the shortcode back.
    - Emoji are stored as characters, so notes stay portable.
  - **Tables.** Columns are measured once per table (the widest cell, plus room on both sides) and kept until the text changes; a cell that grows re-aligns every row, so the whole table is redrawn. The alignment itself is kerning on the hidden characters between cells (the pipes and the spaces around them), so the text on disk is never touched. Off the caret, a row is laid out on one line however wide (`lineBreakMode = .byClipping`, `EditorStyle.tableRowStyle`), with the cell's room above and below and at least a line's height, and `DecoratedLayoutFragment` draws its grid (`Decorations.TableGrid`): each row the line above it and the lines between its cells, the header tinted, the outline's round corners at the header and the last row; a row whose neighbour below shows its Markdown closes itself. The delimiter row takes no room: the line under the header stands for it. On the caret's own row the raw Markdown shows, wrapped, on a tint across the text, as code is. Tab and ⇧Tab walk the cells (stepping over the delimiter row) and add a row past the last cell; Return goes down to the same column of the next row, as in a spreadsheet, and from the last row into a new one (same column); on an empty last row it ends the table. ⇧Return (`EditCommands.tableSplit`, told apart from Return by the key press in `MarkdownTextView.insertNewline`) puts an empty line under the caret's row instead, which splits the table: the rows under it are plain text until they get a header of their own (the owner's choice, 2026-10-14). At the start of a row (before its first cell's text) the line goes above the row, and in the header or the delimiter row above the whole table, which moves down a line; the caret goes to the new line. Tab, ⇧Tab and Return select the cell's text, or put the caret in an empty cell after its first space; an edit that empties a row between two others (select and delete, Backspace through it) takes the row's line break too (`MarkdownEditor.emptiedTableRow`, noted in `shouldChangeTextIn` and removed in `textDidChange`, in the same key press, so one Undo restores it), since a blank line would end the table and turn the rows under it into plain text; Format → Insert Table (⌥⌘T) inserts one.
  - **Wider than the text.** A table or a picture wider than the text is drawn moved left by its own offset and cut at the text's edges (`Decorations.Sideways`), with a thin bar under it saying how far along it is. The offsets live in `MarkdownEditor.sidewaysOffsets`, keyed by the block's first character and moved with edits before it; an edit that cuts into a block resets it. A sideways scroll over such a block moves it (`DirectScrolling` asks the text view under the pointer, `MarkdownEditor.sidewaysBlock(at:)` and `scrollSideways(block:by:)`), and its paragraphs are made again with the new offset; a trackpad gesture picks its direction from its first movement and keeps it, momentum included. A click on a row drawn in its grid puts the caret into the cell under the pointer (`MarkdownEditor.tableCaret(at:)`, from `MarkdownTextView.mouseDown`): the column comes from the column edges, the table's sideways offset allowed for (`sidewaysShift(at:)`), then the nearest character within that cell's text, or, in an empty cell, between its pipes after the first space. AppKit's nearest character lay across a hidden pipe, since the kerning that lines the cells up puts most of a column into one hidden character's advance, so a click in an empty cell landed in the next one; and on a moved table its drag-tracking selected towards the pointer. A resize draws the tables and pictures again for the new width.
  - **Table commands.** `EditCommands.table(_:…)` makes every change to the table at the caret one edit of the whole table: a row above or below, a column before or after, a row or column deleted, a column lined up, the table deleted. Lines it has no reason to touch keep every character; a column added or removed gives each line a pipe at both ends, so an empty first or last cell stays a cell. There is no row above the header, and a table keeps its header and one column (`MarkdownEditor.tableAtCaret.available`). The app's `TableControls` hands the editor a round glass button (the text view leaves the pointer to it, as to the panels over the text: the I-beam it set fought the button's arrow), which `MarkdownEditor` lays at the table's top right corner while the caret is in it (a subview of the text view, so it scrolls with the text), and draws the menu over the editor: under the button, above it, or beside it when the sheet is too short. The menu names the cell it acts on, "Row 2 · Column 3" (`TableAtCaret.row`, `.column`). Format → Table and the top of the right-click menu inside a table hold the same commands, through the responder chain (`MarkdownTextView.performTableAction(_:)`, the item's tag being its place in `TableAction.all`).
  - **Pictures.** A line that holds nothing but `![alt](file)` shows the picture under it: the file is read and decoded off the main thread (`CGImageSourceCreateThumbnailAtIndex`, at most 2000 px), kept per source, and the line is redrawn when it arrives. Its room is the line's paragraph spacing (`imageRoom`, `DecoratedLayoutFragment.room(for:in:)`), so TextKit itself lays out what follows under the picture: the next line, and the empty line it adds after a line break at the very end, where the caret goes after Return (it used to be drawn just under the hidden markup, inside the picture). TextKit leaves out the spacing after the text's last paragraph, so there `layoutFragmentFrame` still reaches the picture's bottom. The picture hangs under the last line that holds text, so markup that wraps on the caret's line is never covered. A picture with a width, `![alt|300](file)`, is drawn exactly that wide in its own proportions, and scrolls sideways when wider than the text; one without is scaled to the text width, never enlarged, and never taller than 520 pt. On the caret's own line the markup shows above it. Under the pointer a picture shows its outline and a knob in its lower right corner (`Decorations.imageHovered`); dragging the knob (`MarkdownTextView.mouseDown` follows the drag) resizes the picture along its diagonal only, so it keeps its proportions, drawing it at the new size as it goes, and on release `EditCommands.imageWidth` writes the width into the markup as one undoable edit, without scrolling to the caret. Only local files are read — nothing is fetched from the web.
  - **Pasting and dropping** an image (⌘V, or a file from Finder) goes through `readSelection(from:)`. The editor only notes where the picture is (`PastedPicture`: a file, PNG bytes, or TIFF bytes taken from the pasteboard at once); `Attachments.reserve` claims a free name in `attachments` inside the notes folder with an empty file (`O_EXCL`, so no second paste or other app gets it), and the note gets its relative link at once. Reading the file, turning TIFF into PNG and the fsynced write run off the main thread, so a large picture never stalls typing (audit CP-10); `pictureSaved(at:)` then drops a failed load of the still-empty file and redraws. A write that fails removes the claim and says so. A note and its pictures travel together, and a picture goes to the macOS Trash with the last note that names it when that note is deleted forever (`NoteStore.remove`, `Attachments.stillNamed`, [ADR-0015](adr/0015-attachments.md)); trashing or archiving a note touches nothing. The PDF export passes the notes folder as the base URL, so those pictures are embedded; RTF and Copy with Formatting drop pictures (`rtf(from:)` has no attachments), and HTML keeps the relative links. Pictures from the web become links in PDF and rich text, because AppKit's HTML import would download them on the main thread. Self-contained exports are proposed in the audit (docs/audit).
  - **Tags and wiki links.**
    - Typing `[[` suggests note titles and inserts `[[Title]]`; typing `#` plus a character suggests tags already used in the notes. Both lists come from the app (`noteTitles`, `knownTags`), refreshed from the note summaries whenever a note opens: scanning every note on each keystroke would cost too much.
    - ⌘-click on a wiki link goes through `openLink(.openNote(name))`, on a tag through `openTag`. The sheet opens the note with that title (matched ignoring case), or starts one with `# Name`; a tag opens the gallery searching for `#tag`.
  - **Emoji & Symbols (⌃⌘Space).** The system viewer inserts into the active app, and the sheet never activates Leaf. So Edit → Emoji & Symbols activates Leaf just for the viewer (AppKit's own item is disabled), and hiding the sheet gives the keyboard back to the app the user was in (`lastOtherApp`, the last other app that became active), so the notes in their own windows stay on screen. Save panels activate Leaf too and end the same way.
  - **Screen geometry** (suggestion anchor, checkbox hit-testing) is computed from layout fragments after laying out the viewport. Right after an edit, `enumerateTextSegments` and `firstRect(forCharacterRange:)` report the line as if it were the first in the container.
  - **Code token colours** use semantic system colours (keyword pink, type teal, string red, number purple, comment secondary, function blue, key orange), so they follow light and dark appearance.
  - **Menus.** The app's Format and View menus send these actions through the responder chain. View → Show Markdown Source (⌥⌘U) toggles source mode. The non-activating sheet forwards key equivalents to the main menu, so the shortcuts work there too.
- **Performance, release build, 10,000 lines, layout without display:** opening takes 50 ms, typing p95 is 3.4 ms, a caret move p95 is 5.8 ms.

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
- **What counts as frontmatter** (the owner's decision, audit DS-9): a `---` first line, a closing `---`, and between them only `key: value` lines (the colon followed by a space or the end of the line; quoted keys allowed), with indented or `- ` lines under a key, `#` comments and blank lines. Empty frontmatter (`---` twice) counts. Anything else — a sentence, a link between two rules — is body text, so a note that starts with a horizontal rule shows it, and Leaf's own frontmatter goes above it on the first edit.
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

### Removing emptied notes
When the user starts a new note, the previous one is deleted with `NoteStore.deleteIfBlank`, but only if it holds nothing anyone wrote. Both conditions must hold in memory and in the file on disk, checked inside file coordination:
- the body is only whitespace;
- the frontmatter has no keys besides Leaf's own (`id`, `created`, `pinned`, `color`, `archived`, `delete-after`,
  `deletes`, `password-hint`, `plain-links`).

A note that was never saved has no file, so the sheet simply reuses it.

### Encrypted notes ([ADR-0018](adr/0018-encrypted-notes.md), [ADR-0019](adr/0019-encrypted-notes-touch-id-and-own-passwords.md))
- **On disk.** The body becomes one block between `-----BEGIN LEAF ENCRYPTED NOTE-----` and `-----END LEAF ENCRYPTED NOTE-----`: base64 of version · PBKDF2 rounds · salt · nonce · ciphertext · tag (`NoteCipher`, LeafCore). AES-256-GCM, its key PBKDF2-HMAC-SHA256 of the password in NFC, 600,000 rounds; version, rounds and salt are authenticated, a round count past `roundsLimit` is not a block. Each save draws a new nonce and keeps the salt. The frontmatter stays plain, with the hint as `password-hint`; the file name is the title.
- **In the store.** An unlocked `Note` carries its key (`lock`), and `save` seals the body, so the journal holds only the sealed text. `open` gives a locked note (`isLocked`: a sealed body and no key); `unlock(_:with:)`, `lock`, `encrypt(_:with:hint:)` and `changeLock` and `removeEncryption` change its state; `NoteCipher` seals the body with a note key whose openings (a password, this Mac's enclave) are in the block's header, and reads version 1 blocks too. A save that meets an outside change opens the other version with the note's key and merges plain text; an unopenable version is a conflict copy, still sealed, and two sealed bodies are merged only where ours left the body as it was (a pin on a locked note). The store remembers which notes are sealed on disk (`encrypted`), and `save` refuses to write one of them in plain text (`NoteStoreError.locked`): only `removeEncryption` does. A locked note keeps its name on rename and when put back; its summary has the file name for a title and an empty body (`NoteSummary.encrypted`), so search, Spotlight, tags and reminders see nothing of it. `Attachments.stillNamed` keeps every picture while a sealed note could name one.
- **In the sheet** (`SheetController+Encryption`). `display` never loads a locked note's block into the editor: the editor gets an empty text, read-only, and `lockView` (`LockedNoteView`) stands in its place (`noteContent`), showing only the ways the block opens (`prepareLock`): Touch ID, Use Password…, the field, or a word that the note is another Mac's or a newer Leaf's. Code that copies the editor's text into the note skips a locked one. The note locks again when the sheet hides (`lockNoteAfterHiding`, after the save; shown and typed into meanwhile, it stays open). Encrypt… (More, File) follows `Preferences.effectiveEncryptionMethod`: Touch ID seals at once (a one-time card first), Password and Both ask in `EncryptCard`; Change Password… seals the note anew (`changeLock`); typing waits while the note is sealed. Encrypted notes never open in their own windows, and a window whose note is sealed elsewhere closes.
- **Touch ID** (`NoteEnclave`). Each Touch ID note has a Secure Enclave P256 key of its own (`.privateKeyUsage`, `.userPresence`), its blob in the note's block, named with this Mac's identifier (its hardware UUID, hashed); the note key is sealed for its public half through an ephemeral key agreement and HKDF, so sealing asks nothing and opening asks for Touch ID or the Mac's password, off the main thread. An ad-hoc build cannot use the data protection keychain (-34018, the spike of 2026-10-17). `NotesPassword` keeps only what opens version 1 notes: the password an earlier Leaf kept. Testing runs make and use no enclave opening.

### Archive
- ⌘E (File → Move Note to Archive) moves the note in the sheet into `Archive/` inside the notes folder, named `<name> YYYY-MM-DD.md` (a ` 2` suffix on a clash), and starts a new note. The note is saved and renamed first; a note with nothing saved has nothing to archive (a beep).
- `NoteStore.archive(_:)` and `unarchive(_:)` move the file as it is, byte for byte, with the same coordinated move as a rename (`coordinatedMove`). Unarchiving names the file after its title again.
- `renameToMatchTitle` only renames notes in the notes folder, so archived notes keep their dated names even when edited.
- The gallery's "Show" menu switches between the notes, the archive and the trash (`summaries(in:)`); archived notes offer "Move Back to Notes". The gallery opens on the notes, except that going back from a note that lives in the notebook or the archive in view keeps that place (`SheetController.galleryPlaceOfOpenNote`); a search always opens on the notes.

### Trash
- Deleting a note (the note's right-click menu, ⌘⌫ in the gallery, File → Move Note to Trash) moves it into the hidden `.trash` folder inside the notes folder, so it syncs with the notes (ADR-0005). The name stays, with a number on a clash. A note from a notebook goes into `.trash/<Notebook>/`, its **stack** (ADR-0014); any other note lies loose in `.trash`.
- Restore moves a loose note into the notes folder under its title. A stacked note goes back into its notebook, made again when it is gone, or into the notes folder (`restoreFromTrash(_:intoNotebook:untitledPrefix:)`); `restoreStack` and `restoreAll` build on it, and a stack left empty is removed. Notes in the trash are not opened for editing.
- The gallery shows stacks first (`GalleryModel.Stack`, `StackTile` and `StackRow`, a file each); a click opens `StackCard`, which puts back or deletes the checked notes (Select All checks all, some or none; where they go is a `SoftSegments` of Its notebook and All Notes). Restore All asks first, in the same card as a deletion, with the accent button. Deleting a notebook asks whether its notes move to All Notes or go to the trash with it (`deleteNotebook(_:keepingNotes:)`).
- `deleteForever` refuses anything outside `.trash` and its stacks: no code path deletes a note for good without passing through the trash. Delete Forever, a stack's deletion and Empty Trash ask first, in a card inside the sheet.
- When a notes folder opens, notes that have been in the trash for the chosen number of days are deleted, in stacks too (`emptyTrash(trashedBefore:)`, by the stamped trash date, else the date the file was added to the folder, or its modification date where the volume keeps neither).
- Emptied notes are still deleted directly, not trashed: they hold nothing anyone wrote (storage invariant 5).

### Where the sheet appears
- `SheetPlacement`: where it was left, centred on the screen with the pointer, or `.edge`. `SheetEdge.frames(for:in:)` gives the frame against the chosen edge of the pointer's screen (the size kept as far as the working area allows, centred along the edge, 8 points in) and the frame just past it; `slideIn`/`slideOut` animate between them (`Look.Motion.quick`, 0.15 s, both ways, frame and alpha), and Reduce Motion skips the animation. While it slides out the window is still visible, so `isSheetShown` (not `panel.isVisible`) says whether the sheet is up; showing again turns a slide out round. After it, the frame is put back at the edge, so the remembered frame never lies on another display.

### Import
- `Importer` (LeafCore) only adds: every import makes a new notebook (`Name`, `Name 2`…), each note is claimed under a free name with `O_EXCL` and then written by `NoteStore.safeWrite`, so an existing file is never overwritten, and the file gets the note's creation and modification dates. A folder import copies `.md`, `.markdown` and `.txt` files byte for byte (non-UTF-8 files are reported, not copied); only `![…](relative path)` links to pictures inside the source folder are rewritten, to copies in `attachments/`. The notes keep no Leaf frontmatter until Leaf first edits them, like any file put into the folder.
- Apple Notes are read by a JXA script through `/usr/bin/osascript` (`AppleNotes.read`): bodies (HTML) and dates in bulk per folder, locked notes and Recently Deleted (by its English and Russian names) left out. The app has the `automation.apple-events` entitlement (the hardened runtime needs it) and an `NSAppleEventsUsageDescription`. `HTMLToMarkdown` (LeafCore) is a small tokenizer for the HTML Notes writes; `data:` pictures are saved through `Importer.savePicture`.

### Links, Shortcuts and Spotlight
- `LeafLink` (LeafCore) parses `leaf:` URLs: `open` (`title` or `id`), `new` (`text`), `search` (`q`); anything else is the older `leaf://Title`. Any page can open these, so none deletes or overwrites. `AppDelegate.application(_:open:)` and the Shortcuts actions (`LeafIntents`, App Intents in the app target) hand them to `SheetController.perform`, which queues them until the folder is open and runs them one at a time (`linkInProgress`); text goes through the same capture path as the New Leaf Note service.
- `SpotlightIndex` rebuilds the CoreSpotlight index of every note (keyed by path) 3 s after the folder last changed, and empties it when `showInSpotlight` is off; a choice comes back as a `CSSearchableItemActionType` activity and opens only a path that is still one of the notes.
- UI tests pass links as `-testingLinks` (Debug only): opening a URL through LaunchServices from XCUITest starts extra copies of Leaf.

### Notes in their own windows
- `StickyNoteWindow` (App) holds one note in a small floating `StickyPanel` (a `SheetPanel`, so scrolling is Leaf's own) with its own `MarkdownEditor`, `Autosaver` and `FolderWatcher`, and saves and reloads by the sheet's rules: journal first, merge on a save that met an outside edit, never load over unsaved text. `flush` renames the file after its title.
- A note is open in one place: `SheetController.open(_:)` brings the note's window forward instead of opening it; the sheet's own note moves out only when it holds text and its file exists (so `deleteIfBlank` can never take it), and the sheet starts a new note. Before the gallery archives, trashes, returns or moves a note, its window is saved and closed; a pin or a label saves the window first, and its watcher reads the change back.
- The windows are remembered in `stickyNotes` (`[["id", "frame"]]`) on every open, close, move and resize, and reopened after the last note at launch (a frame no longer on any screen is centred). Changing the notes folder closes them. Quitting and sleep save every window (`flushEverything`).
- The main menu serves the windows too (their panel routes keys to it), but `validateMenuItem` disables the sheet's own commands while a window is key, so ⌘E there never archives the sheet's hidden note; the editing commands go along the responder chain.

### Notebooks, labels, filters, history
- **Notebooks** are the folders directly inside the notes folder (`NoteStore.notebooks`), leaving out hidden ones, `attachments` and the archive. `createNotebook` makes one; `move(_:toNotebook:)` moves a note with the coordinated move (never into the archive or the trash); `createNote(in:)` starts one inside; notes there are renamed after their titles; `url(forNoteID:)` and `allSummaries` look in every notebook, so wiki links, suggestions and today's note find them. The gallery's `.notes` source is every note; `.notebook(URL)` one notebook. A notebook can show one of a set of icons instead of a folder (`GalleryModel.notebookIcons`, kept in `Preferences.store` as `notebookIcons` by the notebook's name, so nothing is written into the notes folder; a rename carries it over, a delete drops it); its pencil in the places menu opens the name field with the icons under it.
- **Self-deleting notes** ([ADR-0017](adr/0017-self-deleting-notes-and-reminders.md)): `delete-after: N` (days) and `deletes: YYYY-MM-DD`, rules in `SelfDelete` (LeafCore; anything malformed keeps the note). Chosen through `NoteStore.setSelfDelete` (the modification date kept, like a pin); the editors' saves move the day (`Note.renewSelfDelete`); `NoteStore.trashIfDue` reads the file again and moves a due note with `moveToTrash`; `moveOut` renews the day of a note put back. `SheetController.trashSelfDeletedNotes` runs at folder open, on the 30-minute timer and on wake, and skips pinned notes and notes open in the sheet or a note's own window, or being opened into either (`holdOpening`, set before the open's first await). Conflict copies drop both keys. The menus' Delete When Unused is an `ActionMenu.Item` whose `unfolds` show under it, its `detail` the day.
- **Colour labels**: `NoteColor` (Finder's seven), the `color` key in the frontmatter, written by `NoteStore.setColor` like `setPinned` (one line, the modification date kept); a value Leaf does not know is left alone. Checked on a copy of the owner's notes: set and cleared, the files came back byte for byte.
- **Filter**: `GalleryModel.Filter` (all, pinned, one colour) narrows the notes after the search.
- **Back and forward**: `SheetController` records the id of every note displayed (at most 100) and ⌘[ / ⌘] open the one before or after through `url(forNoteID:)`; ids missing since are dropped.
- **Cards over the gallery** (a confirmation, the notebook picker) take the keyboard: Return, the arrows and ⌘⌫ are theirs while they show, and Esc closes them first.

### Writing aids
- **Focus mode** (`MarkdownEditor.focusMode`): the paragraph delegate fades every line outside the selection (its colours keep 30 % of their alpha, clear hidden syntax stays clear) and `Decorations.dimmed` makes the layout fragment draw its bullets, boxes and pictures at the same alpha.
- **Typewriter mode** (`typewriterMode`): half a view of `textContainerInset` above and below the text, and after every selection change (so every edit) the caret's line is scrolled to the middle, once per run of the event loop. A caret far away is shown first so its line is laid out; at the very end of the text the last line of the last fragment is used.
- **Templates and today's note**: `NoteTemplate` in LeafCore fills in `{{date}}`, `{{weekday}}`, `{{time}}` and names today's note by the local date (`2026-09-30`). Today's note is the note with that title, so one made by hand counts. A note Leaf starts (new, today's) shows its starting text without saving it; a file is written on the first keystroke, and ⌘N reuses a note that still holds only its starting text (`pristineText`).

### Quick capture
- The Services menu's New Leaf Note turns the text selected in any app into a note (`NSServices` in `Config/Info.plist`, its name in `App/Services/*.lproj/ServicesMenu.strings`, `AppDelegate` is the services provider), and so does `leaf://new?text=`. The clipboard commands and the Inbox were removed on 2026-10-06 at the owner's request.
- `SheetController.captureNewNote(from:)` copies the pasteboard at once (a service's pasteboard is only valid during the call), then works through the editor like typing: a new note gets a paste. Saving, the journal and merging are the same as for any edit, and pictures take the paste path (`Attachments.reserve`).

### Backups (ADR-0013)
- `Backups` in LeafCore. A backup is a plain folder `Leaf Backup YYYY-MM-DD HH.mm.ss` in `~/Library/Application Support/Leaf/Backups` (`Preferences.defaultBackupFolder`; a testing run keeps its own beside its recovery folder) or the folder chosen in Settings (`backupFolderPath`): `Notes/` (the notes folder without hidden files and the trash), `Archive/` (only when the archive lies outside the notes folder) and `Backup.json` (date, reason, note count). Files are read under coordination and copied with `copyItem` (a clone on APFS). It is written as a hidden `.partial` folder of its own (a UUID in the name) and renamed when complete; leftovers are removed once a day old, since a younger one may be another Leaf's backup in progress. The 30 newest are kept, only folders with Leaf's manifest are ever deleted, and never a backup that holds the notes folder or the archive in use. A backups folder inside the notes folder or the archive is refused.
- `BackupModel` (App) makes the daily backup, when `dailyBackups` is on (off by default), when the newest is a day old: when a notes folder opens and every 30 minutes. `SheetController` saves the note being written first. A daily backup that fails is said once a day, as the sheet opens (`failureToShow`, the exception in CONVENTIONS.md CV-6.2). On its first run after 2026-10-06 it moves the backups of a folder chosen earlier into Leaf's own (`Backups.move`: a rename on one volume, never out of iCloud or off another disk). Show in Finder, from the folder row or a backup in the list, hides the sheet like any other trip to another app.
- Restore: the note being written is saved (and a restore never starts over unsaved text), the current notes are backed up ("before restore"), then `Backups.restore` writes back missing files, moves a differing current file into `.trash` before writing the backed-up one (safe write under coordination), and leaves the rest. A file that cannot be read stops it. The notes folder is then opened again, so the note in view reads its file anew.

### Recovery on launch
Entries left in the journal are replayed:
- if the file already holds the journaled text, the entry is deleted;
- if the file is unchanged since the journaled base, or is missing, the text is written back;
- otherwise the file changed elsewhere, so the journaled text is saved as a conflict copy.

### External changes
`FolderWatcher` (FSEvents) reports changed paths. For the open note:
- no unsaved edits → reload from disk, keep the caret next to the same text (`TextMerge.position`), then `acceptDiskVersion` makes the file the new base. `reloadIfChanged` does not move the base by itself, so a reload the editor could not take (the user typed meanwhile) still merges correctly on the next save;
- unsaved edits → save immediately; the save merges.

**Three-way merge.** `NoteStore` keeps the text of the last version it read or wrote (`baseTexts`) next to its hash. When a save finds the file changed outside Leaf, `TextMerge.merge(base:ours:theirs:)` merges line by line: diffs of both sides against the base (`CollectionDifference`), the base lines both sides kept as anchors, and between anchors the side that changed wins; if both changed the same region differently, the merge fails. A merged text is written and returned, and the sheet shows it (merging again if the user typed during the save; if that fails, `setBase` puts back the text that was sent, so the next save keeps the merged file as a conflict copy). A failed merge falls back to the conflict copy, as before. Lines are split with Foundation, so `\r\n` and every byte survive.

## Welcome

- On first launch the sheet opens `WelcomeView` instead of a note, a tour in six steps: hello, the key that summons the sheet (drawn as keys, with a recorder), the other global shortcuts, the look (theme, font, transparency), the keys inside the sheet, and "Start writing". ← → or Back/Next move between steps, Return goes on, Esc or Skip ends the tour.
- `WelcomeBackdrop` is the wallpaper: a 3×3 `MeshGradient` whose inner points drift, three blurred colour blobs and two faint sine lines, redrawn by a `TimelineView` only while the tour is on screen. Each step shifts the hues, and the change animates.
- "Start writing" writes `welcomeShown` and shows the editor; until then every `show()` returns to the tour. UI tests pass `-welcomeShown YES` (read from the standard domain too, where launch arguments land); pass `-welcomeShown NO` to see the tour again in a manual check.

## Keyboard cheat sheet

- ⌘/ (Help → Keyboard Shortcuts, or "All Shortcuts…" in Settings) shows `ShortcutsView` as a mode of the sheet: cards per group (anywhere, notes, writing, find, gallery), each shortcut drawn by `KeyCombo`. The global ones are read from KeyboardShortcuts every time the sheet shows it, so recorded changes appear.
- Back returns to where it was opened from, Settings included.
- VoiceOver hears each `KeyCombo` by key names (`KeyCombo.spoken`: "Command Shift O"), localized, not the symbols (audit A11Y-4).

## Keyboard and VoiceOver reach

- `SoftSegments` take focus when keyboard navigation is on (`.focusable(interactions: .activate)`, so a click never shows the ring), ← → choose, and a ring shows the focus (audit A11Y-3).
- The code block's Copy button is drawn inside the text, so the editor offers the same thing two other ways: Edit → Copy Code Block (⌃⌘C, validated by `MarkdownEditor.codeBlockAtCaret`) and a VoiceOver custom action of the text view while the caret is in a block (audit A11Y-5).

## Gallery

- **Where it lives.** The sheet shows either the editor or the gallery, in the same `SheetPanel`: `SheetController` swaps the content view between them.
- **Right-click menu.** No system menu: an `AnchorView` with `onSecondaryClick` over each note takes only right-clicks and Control-clicks (its `hitTest` answers nil for every other event), and the gallery draws `ActionMenu` at the pointer, placed by alignment guides so it opens left or up where there is no room. The same actions are the note's VoiceOver actions. While the menu is open its note is outlined, read from the open menu (`GalleryView.outline`, `ItemMenu.target`) rather than set on the selection, so the outline goes however the menu closes; the outlined note is selected for VoiceOver. Its actions are a word or two each — Open, Sticky Note, Pin, Move to…, Archive, Show in Finder, Delete; Unarchive in the archive; Restore and Delete Forever… in the trash, Restore and Restore Some… on a stack — while the File menu keeps the longer names. The menu's Archive is the key `note-menu.archive`, since Russian says the place (Архив) and the action (В архив) differently.
- **While a menu is open** (a note's, Sort or Show), a local event monitor (`MenuEvents`) decides before any view sees the event: clicks inside the menu go to it; a right-click or Control-click elsewhere closes it and goes on, so the note under it opens its own menu; a scroll closes it and scrolls; a plain click on the notes only closes it, as on the Mac. The toolbar closes the menu itself, or the menu's button toggles it. The menu's frame is computed from its measured size by the same rules that place it.
- **Scrolling** is done by Leaf, not by AppKit (`DirectScrolling` in Editor). `SheetPanel.sendEvent` hands it every scroll-wheel event, so AppKit's scroll tracking never starts. It hit-tests the pointer, takes the innermost scroll view whose document is taller than its clip view, and moves the clip view by exactly `scrollingDeltaY` (lines times 16 points for a classic wheel), clamped to the travel AppKit itself allows (the clip view's `contentInsets` included, so the scroller reaches 1). Momentum events are applied like the others, so a swipe glides on and, clamped to the travel, stops dead at an end as if it hit a wall: no rubber band, never past the end. A trackpad gesture and its momentum stay with the scroll view they began in, even when the pointer drifts over another. Sideways deltas move only a table or a picture wider than the text, when the gesture starts on one (see the editor's "Wider than the text"); elsewhere they are ignored. Overlay scrollers flash while the view moves. AppKit's own path added momentum and a rubber band that no setting removes, and fighting them from outside (elasticity, KVO, a clamping clip view) made the text jerk and draw twice.
- **Places menu** (`PlacesMenu`): All Notes, the notebooks, the archive and the trash as `MenuRow`s, then New Notebook… below a line in the same stack, so the line is as wide as the widest row. A notebook's row ends in a pencil (the others keep its room, so the checks line up); it turns the row into a field for the new name with a small red bin that asks, as Delete Notebook did. The trash's row ends in a … button in the pencil's place: it unfolds Restore and Empty under the row (in Russian Restore is "Вернуть", so the pair fits the menu), each asking first in the card over the gallery, wherever the gallery is. They stood in the strip until 2026-10-14; measured only once they were there, they crowded it for a frame as the trash opened. While a menu is open the gallery's own keys (arrows, Return, ⌘⌫) wait, so they reach the field.
- **Places.** Choosing the archive or the trash (or the notes again) reads that folder first and switches `source` together with its notes, so the gallery never shows one place's notes, or its "empty" card, under another's name. A read that ends after the gallery moved on is dropped. The switch is one animated step (`.animation(_, value: model.source)` over the strip and the notes): the notes area has the place as its identity, so the last place's notes fade out quickly and the new ones rise in, overlapping in a `ZStack`, while the capsule's name morphs and its icon plays its motion.
- **Notebook icons.** A notebook's pencil puts its name field in the row's place at once (on an unseen row, so exactly as tall); the 28 icons unfold under it on the next pass, fading in once the rows below have moved, and go at once when it closes. The rename row is as wide as the menu was before (`rowWidth`), and the icons spread over that width, seven to a row or fewer: neither opening it nor picking an icon changes the menu's width. Icons in menu rows are 16 points high, under the text's line, so a tall symbol (a bulb, a hammer) never makes its row taller.
- **Tiles and rows** are buttons in `PressInStyle`: they lift a little under the pointer and press in, with an inner shadow, when clicked. Both are measured in points, not as a share of the width (2 points wider under the pointer, 5.6 narrower while pressed), so a wide row of the list moves as much as a tile of the grid. A list row keeps its preview line, empty for a note with nothing under its title, so every row is as tall as the others.
- **Data.**
  - `NoteStore.summaries()` reads the notes folder (top level, no hidden files) into `NoteSummary` values: title, a Markdown-free preview, created and modified dates, pinned. It reads every file each time; the Stage 2 search index will serve large folders.
  - `NoteSortOrder` sorts with pinned notes first.
  - Pinning writes `pinned: true` into the frontmatter and then puts back the file's modification date, so pinning does not move a note in "Date Modified" order. For the note open in the editor, the editor's text is saved at the same time.
- **Opening a note** flushes the current note (save and rename), opens the chosen one and deletes the previous one if it is blank (`switchTo`, shared with New Note).
- **UI.** `GalleryView` is SwiftUI in an `NSHostingView`, with tiles in a `LazyVGrid` or rows in a `LazyVStack`. The grid has as many fixed 160-point columns as fit (`GalleryModel.columns`, measured inside the scroll view) and sits at the left, so a wider sheet adds a column instead of spreading the tiles. A filter change is animated: hidden notes fade and shrink, the others move.
  - Toolbar: one layout button (its icon shows the current layout; a click switches), the sort button (the order's icon), the filter button (the filter's icon alone, in its label's colour) and the place capsule on the left; Search and New Note (in the notebook in view) on the right. Settings have no button in the sheet (the owner's request of 2026-10-14): the app menu and the leaf's menu open them, with a hex nut drawn by Leaf (`NSImage.settingsNut`) for an icon. The sort button opens a `ChoiceMenu` drawn inside the sheet (a plain panel under the button, closed by a click anywhere else), not a system popover with an arrow; a menu dropping from the strip starts at its button's left edge and moves left as far as it must to stay inside the gallery (`GalleryView.dropdownX`). The menu closes whenever the gallery is shown again.
  - `GalleryView.toolbarMinimum` (490 points: the strip with its six round buttons and the place capsule at its usual 222 points, name and all; since Settings left the strip it has five, and 38 points to spare) is the sheet's narrowest (`panel.minSize`; a narrower saved frame is widened at launch), so no button in the strip changes size as the sheet narrows. The search field stands under the strip when it does not fit beside it at full size.
  - Keyboard: arrows (↑ and ↓ move a whole row in the grid), Return, Esc.
  - Layout and sort order are remembered in `Preferences.noteMemory`. The gallery reloads when FolderWatcher reports changes while it is visible.
- **Look.** The sheet's controls are custom SwiftUI views, one file per component in `App/` ([DESIGN_SYSTEM.md §3.1](standards/DESIGN_SYSTEM.md#31-the-list)): `glassSurface(in:)` (SwiftUI `glassEffect` on macOS 26, `ultraThinMaterial` with a highlight stroke and shadow on macOS 15), `SheetToolbar`, `SoftIconButton`, `SoftTextButton`, `SoftSegments`, `MenuPanel` (every menu's glass panel) holding `ChoiceMenu` or `ActionMenu` rows, each a `MenuRow`, `ChoiceDropdown` (a capsule with a `ChoiceMenu` dropping from it, closed by `MenuEvents` like the gallery's menus, and by Esc through the same monitor, since the capsule never holds the keyboard), `SoftSlider`, `IconTile`, `KeyCombo`. New UI uses these instead of stock pickers, forms and separate windows.
  - The tokens live in `App/Look.swift` (`EditorLook` in the Editor module, which cannot see the app), with the values and names of [DESIGN_SYSTEM.md §2](standards/DESIGN_SYSTEM.md#2-tokens): spacing (`Look.Space`, `Look.Inset`), corners (`Look.Radius`), strokes, shadows, motion, icon tiles' colours (`Look.Tile`) and sizes. `Look` holds the accent (`brand` gradient and `accent` colour, read from the observable `AccentModel.shared`, which Settings → Accent color sets; every view that draws it redraws on a change), the fixed mint and teal, the text tones (`muted`, `faint`: stronger than the system's secondary and tertiary, which read washed out on glass) and the toolbar height. `Font.leaf…` are the type sizes: 14 pt body, 15 pt semibold headlines, rounded titles.
  - Settings cards and cheat sheet groups carry a coloured `IconTile`, like System Settings.
  - Buttons are soft UI, not glass: `SoftButtonStyle` draws the matte surface itself — it lifts under the pointer (a longer shadow, a touch brighter) and presses in when clicked or while its menu is open, instead of dimming. `softSurface(in:)` and `softInset(in:)` draw the raised and pressed-in surfaces. `SoftSegments` is a pressed-in track whose selected segment is a raised pill with brand-coloured content; a segment with an `action` (the font's Choose…) opens something instead of being chosen, and shows as selected while its value is. Painted buttons (red for Delete, the accent for prominent ones) press in but keep still under the pointer. `SoftToggle` and `NumberField` replace the system switch and slider-for-numbers. Cards stay glass.
  - `InkSymbol` draws every icon that changes into another (`SoftIconButton`, `DropdownLabel`, the filter button, a notebook's name field): each symbol is its own view, centred in the same frame, and the old one soaks away (blur and fade, 0.18 s) as the new one comes up from the same blur (0.26 s, 0.04 s later). Nothing moves or scales. SF Symbols' replace effects are not used for a change of icon: they lined the two symbols up by their edges, and the layout button's icon slid down and left. A filter label's colour blends into the next one's with no redraw (the symbol is the same). `SoftIconButton(bounce:)` bounces the outline button's icon after a jump.
  - Menus come and go with `Look.Motion.menu`: a 4-point drop with a fade in (`menuIn`), a quicker fade out (`menuOut`). The gallery's overlays give each menu its own identity (`.id`), so a note's menu opened at another note comes in anew. While a menu is open its click-catcher sits below the toolbar, so the other buttons still work.
  - The pin in a list row always takes the same place, and dates keep a fixed width: relative for a week ("3 days ago"), then the date. The dimming behind a card catches every click outside the card, and such a click cancels it (DESIGN_SYSTEM.md DS-3.7). `pointerStyle(.default)` keeps the arrow cursor over the buttons that float on the text.
  - `SoftIconButton(isBordered: false)` drops the glass disc and keeps only the pointer highlight, for the arrows in the find bar.
  - `SoftSegments` has no buttons of its own: one drag gesture over the capsule moves the selection, so the pointer can slide across the segments.
- **Shortcuts.** ⌘O opens the gallery in the sheet; the global All notes shortcut (⌃⌥G) toggles between the gallery and the editor.
- **Search in the gallery.** ⌘F there (and ⌘P, File → Search All Notes…, and the main shortcut set to "Search") shows a field in the toolbar that narrows the notes — in the notes, the archive or the trash — to those whose title or whole body holds every word of the query, ignoring case and accents (`NoteSummary.matches`). Matches are highlighted in both layouts, and a note whose preview misses the match shows the line around it instead (`NoteSummary.preview(matching:)`). ↑ ↓ choose, Return opens the note with the caret on the first match, Esc shows everything again.
- Leaf has two searches and no more: this one over the notes, and ⌘F inside a note. A SQLite FTS5 index existed for a third, ⌘P switcher; both were removed on 2026-09-19 (ADR-0006).
- **Settings** are a third mode of the sheet (`SettingsView`, glass cards). Back returns to the editor or the gallery, whichever was showing.

## Outline and length

- `MarkdownDocument.headings` lists the ATX headings with their level, a clean title (no `#`, quote or emphasis markers) and where the line starts. `TextStats` counts words (`enumerateSubstrings(.byWords)`, so Markdown markers are not words), characters as people see them without line breaks, and reading minutes at about 220 words a minute.
- Over a note, the toolbar shows the word count (recounted off the main thread 0.4 s after typing stops) and an outline button (⇧⌘O, View → Outline). The outline is a panel under the button: headings indented by level, the length at the bottom. A click moves the caret to the heading; Esc, a click elsewhere (a local mouse monitor that lets the click through) or leaving the note closes it.

## Find in a note

- ⌘F (Edit → Find…) puts `FindBarView` under the toolbar on the right: the field, a `.*` switch for regular expressions, ‹ › arrows, the counter, a switch for the replace row (field, Replace, All) and a close button. It is laid out with constraints, so it grows with the replace row. ⌘G and ⇧⌘G step through matches, Return steps forward, Esc closes the bar and gives the keyboard back to the text.
- The bar is a subview over the editor, not a mode of the sheet, so the text stays visible. SwiftUI builds it on the next pass, so the sheet takes the keyboard for it in `DispatchQueue.main.async`.
- Hiding the sheet or switching modes closes it and clears the highlights.

## The sheet window

- `SheetController` drives the sheet. `SheetController.swift` holds the window, its presentation and all the stored state; the rest is in extensions by part: `+Notes` (open, switch, save, merge, new notes, back and forward), `+NoteTools` (outline, More menu, find), `+Gallery` (pins, labels, notebooks, archive, trash, backups), `+Links`, `+Stickies`, `+Export` and `+Alerts`.
- `SheetPanel` is a non-activating `NSPanel` with level `.floating` and `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`. It is created once at launch and hidden with `orderOut`, never closed, so showing it only takes `orderFrontRegardless` + `makeKey`.
- **No traffic lights.** The close, minimize and zoom buttons are hidden: Esc, a click outside or the shortcut hide the sheet, and the maximize shortcut resizes it.
- **Maximize** (View → Maximize the Sheet, ⌃⌘F by default; a global ⌃⌥M until 2026-10-02) sets the panel to the screen's `visibleFrame`, which is the working area, not full screen. Pressing it again restores the frame the sheet had before.
- **Top edge.** The sheet has no title bar, so its SwiftUI views set `safeAreaRegions = []` and start at the very top of the window. Every screen begins with a `SheetToolbar`: a 46 pt strip, slightly translucent, ruled off from the content by a thin line. Its empty parts carry `WindowDragGesture`, so the strip is the handle to move the window; the text area below never is.
- Over a note, the strip is `EditorToolbar`: back to the gallery on the left; New Note, Find (the find bar), the outline and More on the right. The editor's scroll view starts below it, so the caret never goes under the buttons.
- **Nothing needs a shortcut** (the owner's request of 2026-10-06). The sheet never activates Leaf, so its menu bar is rarely on screen, and a command that lives only there is a shortcut for most people. Every command therefore also has a place in the sheet: More (`SheetController.moreMenuItems`, an `ActionMenu` drawn over the note like the table's menu: Archive while the archive is on, Sticky Note, Copy with Formatting, Export…, Markdown Source, Focus Mode and Typewriter Mode with a check while on, Delete), Format at the top of the editor's right-click menu (`MarkdownTextView.formatMenu`, the same items as Format in the menu bar), the gallery's buttons and a note's menu there, and Settings. A new command gets such a place too.
- **Background.** The panel itself is clear. Its content view holds, from back to front: an `NSVisualEffectView` (`.hudWindow`, `.behindWindow`) that blurs what is behind the window, a `PaperView` filled with `textBackgroundColor` whose alpha is `1 − transparency`, and the current mode's view. The transparency slider therefore fades the paper, never the text.
- The panel accepts mouse-moved events, so controls light up under the pointer even though the app never activates.
- **Appearance settings** live in user defaults and are applied by `SheetController.applyAppearanceSettings()`, which runs on `UserDefaults.didChangeNotification` (the editor style is only re-applied when it actually differs, since defaults change on every save). The theme sets `NSApp.appearance`; every color in the app and the editor is semantic, so nothing else has to change. "Hide from screen capture" sets `panel.sharingType = .none`, best effort.
- The show time is logged with an `OSSignposter` interval named `ShowSheet`.
- The app never activates, so the panel forwards unhandled key equivalents (⌘C, ⌘V, ⌘Z, …) to the main menu itself.
- Global shortcuts use KeyboardShortcuts (Carbon `RegisterEventHotKey`, which needs no Accessibility permission). They can be changed in Settings. The main one is ⌥Space; New note, All notes and Today's note are ⌃⌥N, ⌃⌥G and ⌃⌥D (from 2026-10-02 to 2026-10-06 they had none; the owner asked for them back). A new command does not get a global default: what is used with the sheet in front is an in-sheet shortcut. `KeyboardShortcuts.Name.dropOldGlobalDefaults()` once removed the stored ⌃⌥ defaults of older versions; KeyboardShortcuts stores the default of a name with nothing stored, so they come back on their own, and the rest of what it does is moving ⌃⌥M off Maximize the sheet.
- **Shortcut rules** (the owner's decision, audit AP-7), decided by `ShortcutRules` in LeafCore and applied through the recorders' validation (`App/ShortcutChecks.swift`): no two Leaf actions share keys; a global shortcut needs ⌘, ⌃ or ⌥, and one with ⌥ but no ⌘ or ⌃ is allowed with a warning (⌥Space stays the default); a global shortcut that macOS itself uses is flagged, since it may never arrive (KeyboardShortcuts does not report a failed registration, so this is the check available); in-sheet shortcuts need ⌘ or ⌃, or an F key, because ⌥ or ⇧ with a key types a character. A shortcut saved before the rules is never removed: a mark beside its recorder flags it (`InfoMark`: a click shows the words in a bubble under it, drawn by `dropdownMenus()`, and they are its VoiceOver label, so nothing under the row comes and goes while a shortcut is recorded), and the button inside the recorder puts back the default.
- The shortcuts inside the sheet — every menu command, listed as `KeyboardShortcuts.Name.inSheet`, `.writing` and `.finding` in `App/AppDelegate.swift` — are `KeyboardShortcuts.Name`s too, bound to their menu items with `setShortcut(for:)`, so Settings can change them. They never become global: KeyboardShortcuts registers a hotkey only for names with handlers, and these have none.
- Other sheet settings: where it appears (where it was left, or centred on the screen with the pointer), hiding on a click outside and after opening a link or Finder, line spacing, spell checking, emoji shortcodes, how long notes stay in the trash, and the archive: a switch (`archiveEnabled`, on by default) and its folder (`NoteStore(archiveFolder:)`). With the archive off its place in the gallery, a note menu's Archive, File's item and ⌘E (a hidden menu item takes no key equivalent), its shortcut in the list and its folder row all go, and a gallery showing it turns to All Notes; switching it off with notes in it asks whether they go back to All Notes (`SheetController.moveArchivedBack`) or stay in the folder, out of sight.
  - Show or Hide Leaf: ⌥Space. What it opens is a setting: the last note (default), all notes, a new note or search.
  - New Note, All Notes and Today's Note: ⌃⌥N, ⌃⌥G and ⌃⌥D; Leaf takes nothing else from other apps. Inside the sheet, File → New Note is ⌘N, Gallery ⌘O, Today's Note ⌘D.
- **Copying.** Every copy Leaf makes (⌘C and ⌘X through `MarkdownTextView.writeSelection(to:types:)`, a code block's Copy, Copy with Formatting) also carries `org.nspasteboard.source` with Leaf's bundle identifier (`NSPasteboard.markAsCopiedHere`, the nspasteboard.org convention). Clipboard managers otherwise credit the app in front when they notice the copy, and the non-activating sheet leaves the app it floats over in front; with a Dock icon Leaf was credited only when something (its Dock icon, an open panel, an alert) had made it active.
- **Hiding.** Esc, a click outside the sheet, opening a link (⌘-click) and Show in Finder hide the sheet. Hiding posts `Notification.Name.sheetDidHide`: dropdowns, info bubbles and the cards over Settings (the font chooser, the backup list) close on it, so the sheet comes back to its screen and settings with nothing left open over them; the gallery closes its menus and cards when shown again. Outside clicks come from a global `NSEvent` mouse-down monitor, installed while the sheet is visible; global monitors only see events sent to other apps, so clicks in the sheet, its popovers and the menu bar icon never count. It is ignored while Leaf is active (open panel, alerts, emoji viewer).
- **Caret memory.** On hide or when leaving a note, the caret location is stored per note id (`caretPositions`, newest 200) and restored when the note is displayed again.
- Menu bar: `NSStatusItem`. Dock icon: `NSApp.setActivationPolicy`. Launch at login: `SMAppService.mainApp`.

## Testing

| Layer | Tool | Notable tests |
|---|---|---|
| LeafCore | Swift Testing (`swift test`) | frontmatter round-trips byte for byte (emoji, Cyrillic, CRLF, BOM); **SIGKILL crash test** with a real writer process; journal recovery; read-only folder; concurrent saves; external writes during saves |
| App | XCUITest (`xcodebuild test`) — never type non-ASCII: XCUITest turns on the "Unicode Hex Input" keyboard layout for it and leaves it in the owner's input sources; paste through `NSPasteboard` instead | show the sheet from the menu bar → type → Esc → relaunch → text persisted; New Note; gallery opens a note, Settings open inside the sheet, the caret comes back where it was left; ⌘F searches the gallery; find and replace changes every match |
| Manual | checklist in the stage report | real global hotkey over a full-screen app and on another Space |

XCUITest cannot reliably press a Carbon global hotkey, so the UI tests trigger the same action from the menu bar.

## Dependencies

| Component | Used for | License | Shipped | Since |
|---|---|---|---|---|
| [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 3.1.0 | global hotkeys and the shortcut recorder | MIT | yes | Stage 1 |
| [gemoji](https://github.com/github/gemoji) v4.1.0 data | emoji shortcodes and search tags (`EmojiData.swift`, generated by `scripts/update-emoji-data.sh`) | MIT | yes (data) | Stage 2 |
| [Sparkle](https://sparkle-project.org) 2 | automatic updates | MIT (+ BSD and zlib components) | yes | once a Developer ID exists |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | generates the Xcode project | MIT | no (dev tool) | Stage 1 |
| swift-format | formatting and lint (bundled with the toolchain) | Apache-2.0 | no (dev tool) | Stage 1 |
| [actions/checkout](https://github.com/actions/checkout) | CI | MIT | no | Stage 1 |
| [CLA Assistant Lite](https://github.com/contributor-assistant/github-action) | CLA signatures on pull requests | Apache-2.0 | no | Stage 1 |

Rejected: swift-markdown and cmark-gfm ([ADR-0004](adr/0004-markdown-parser.md)); GRDB and a SQLite search index, which were not needed once search became a scan of the note files ([ADR-0006](adr/0006-search.md), superseded); Highlightr and highlight.js, because they need JavaScriptCore; Yams, because flat frontmatter is a few lines of our own code.
