# Changelog

All notable changes to Leaf are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- Scrolling is Leaf's own everywhere in the sheet: a swipe glides on as usual, but at either end it stops dead, as if it hit a wall, instead of stretching past the end and springing back. The doubled, jerking text some swipes caused is gone with it.
- Notes in the gallery press in when clicked, like the buttons, and lift a little under the pointer.
- The Sort and Show menus look like the note menu: an icon beside each choice and a check at the right of the chosen one, with clearer names (Last Edited, Date Created, Title A to Z; Notes, Archived Notes, Trash).
- The menus in the menu bar have icons and clearer names: Show or Hide Leaf, Show All Notes, Search All Notes…, Move Note to Archive, Export Note (Markdown File, Web Page, PDF Document, Rich Text), Copy with Formatting, Find in Note…, Add Link…, Insert Table, Outline of Headings. Settings and the cheat sheet use the same names.
- Back in Settings always leads to the gallery, also when Settings were opened from a note through the menu bar or ⌘,; the note is saved on the way.
- Right-clicking a note in the gallery opens the sheet's own menu instead of the system one: an icon beside every action, clearer names (Open Note, Pin to Top, Move to Archive, Return to Notes, Restore Note, Delete Forever…), a grey highlight under the pointer that deepens while pressed, and Move to Trash in red below a line. Control-click opens it too, Esc closes it, and VoiceOver lists the same actions.
- The list layout of the gallery shows each note on a white card, like the tiles.
- Scrolling stops at the ends everywhere (notes, gallery, Settings, the cheat sheet, the outline and the font list) instead of stretching past them.
- One search over all notes, in the gallery (⌘F there, ⌘P anywhere in the sheet): it looks through titles and the whole text, highlights the matches in both layouts, and shows the line around a match when the preview misses it. The separate ⌘P switcher and its search index are gone.
- Buttons lift under the pointer and press in when clicked, instead of dimming. Other buttons keep working while a menu is open.
- The word count moved from the toolbar into the outline panel. In a list, the pin keeps one place and dates are relative for a week, then a date.
- The text size accepts any number, and can be cleared while typing. Return saves it and leaves the field, and a click anywhere else does too, without a second click on the button you wanted.
- The emoji suggestion list follows the pointer, and panels over the text keep the arrow cursor.
- The main shortcut is now ⌥Space.
- Buttons are soft and matte (soft UI) instead of glass capsules; switches, sliders and segments match. A button that opened a menu stays dimmed while the menu is open, and the sort button bounces when the sort order changes.
- Settings show the global shortcuts and the ones inside the sheet side by side, and both can be changed. Each setting says in a line what it does. The text size is a number field.
- A new look: coloured icons in Settings and the cheat sheet, a mint-to-teal accent for selections and the main buttons, and larger, stronger text everywhere.
- The welcome screen is a tour in six steps over a moving colour gradient, with Back, Next and Skip; it no longer scrolls.
- Every screen of the sheet starts with a slightly translucent strip of buttons, ruled off from the content. The strip moves the window; the text starts below it. The blurred strip over notes is gone.
- The gallery's layout switch is one button whose icon shows the current layout. Toolbar buttons no longer turn blue when active.

### Fixed
- With a note's menu open, a right-click on another note opens that note's menu at once, and a right-click or scroll anywhere else closes it; a plain click beside the menu only closes it, as on the Mac.
- Choosing Notes in the gallery's Show menu while the archive or the trash was empty no longer flashes "No notes yet" before the notes appear.
- Settings no longer jump when you scroll quickly back up from the bottom.
- The headings in the outline panel light up under the pointer straight away, not only after the list was scrolled.
- The red Delete button is raised and presses in like every other button.
- ⌘-click on a link: web and mail links open; a `file:` link is only shown in Finder, never opened or run; `leaf://Note%20name` and `[[wiki links]]` open a note; any other kind of link asks first, showing the full address.
- ⌘Q while the sheet floats over another app saves the note and hides the sheet instead of quitting Leaf. Quit from the menu bar icon, or with ⌘Q while Leaf is the active app.
- Shortcuts: two Leaf actions can no longer share keys; a shortcut that works everywhere needs ⌘, ⌃ or ⌥ (⌥-only keys get a gentle warning); shortcuts inside the sheet need ⌘ or ⌃, or an F key. Settings flags a shortcut saved before these rules and offers the default instead of removing it.
- A note that starts with a `---` line followed by ordinary text now shows that text; only a block of `key: value` lines counts as frontmatter.
- Audit of 2026-09-22 (details in `docs/audit/AUDIT-2026-09-22.md`). Text safety:
  - An edit arriving from another Mac while a save was running could drop the line typed just before it.
  - A note file that could not be read for a moment (an I/O error, an iCloud file that could not download) could be written over without a conflict copy; the save now waits and tries again.
  - Crash recovery stopped at the first entry it could not write back, and a later save could overwrite that entry. It now goes on with the others, keeps the failed one safe, says so, and tries it again at the next launch.
  - Renaming, pinning or merging no longer lets a late result write one note's text into another's file.
  - Notes trashed on network or external disks are kept for the full 30 days.
  - A leftover recovery entry follows a note that was renamed, archived or trashed, instead of bringing a copy back.
- Find and replace: after typing or undo, Replace could change the wrong characters or crash; Replace All with an expression like `a*` changed text Find had not counted.
- Exported HTML can no longer run script written in a note; links with `%20`, and pictures pasted into notes, survive every export; a picture from the web no longer freezes PDF or rich-text export for a minute.
- Pasting a copied web link, or cells from Numbers or Excel, pastes text, not a picture.
- Showing the gallery no longer waits for a save and a scan of every note, and saves never wait behind that scan.
- Return after a tag you already use starts a new line instead of completing a longer tag; emoji end tags wherever they sit.
- The Dock icon shows the sheet; errors say what failed instead of "could not save"; the login item switch shows macOS's real status; the sheet comes back from a disconnected display; ⌃⌥M maximizes again after a manual resize; alerts shown while the sheet is hidden give the keyboard back.
- "Hide from screen capture" also hides the suggestion list and alerts. VoiceOver names the sheet, reads pinned notes and can open them, and names the suggestion list in Russian too. The outline says "1 word", not "1 words".
- The pointer no longer flickers between an arrow and a text caret over the outline panel, and a click on the find bar (its magnifying glass, its padding) no longer reaches the text behind it.
- Jumping to a heading from the outline now puts that heading at the top of the view.
- In a search, the line under a note always shows the match, in tiles as well as in the list: the text is cut around the match instead of at the start of the note.
- A click on the toolbar strip closes an open menu, like a click anywhere else does.
- Delete and Cancel in the confirmation are the same size, and Delete presses in like every other button.
- The cheat sheet fills its columns one card after another, without gaps between them.
- The sort menu no longer stays open when the gallery comes back after a new note.
- The round buttons sit at the very top of the sheet, over a blurred strip that fades into the note.
- Buttons dim under the pointer and dim further while pressed, instead of shrinking, and they show the arrow cursor over the text.
- The find bar has ‹ › arrows without discs and the match counter next to them.
- The emoji suggestion list no longer shows a sharp white corner.
- The sort menu is drawn inside the sheet: a plain panel under the button, without the system popover's arrow.
- Buttons, segments and menu rows dim under the pointer and shrink while pressed; the view switch follows the pointer when dragged across it.
- The sheet has no traffic lights: Esc, a click outside or the shortcut hide it.
- ⌘⌫ on an already empty line now removes the line break, so holding it keeps deleting upwards.
- Settings (theme, transparency, fonts, Dock icon) are kept in Leaf's own defaults domain, so test runs never change them.

### Added
- The list layout of the gallery outlines the chosen note like the tiles do, and Settings → Appearance → Outline color picks the outline from six gradients (Mint, Ocean, Sunset, Berry, Lime, Gold).
- Fonts: Settings → Other fonts opens a list of every font on your Mac, the fonts Apple offers to download (Canela, Publico, Graphik, Proxima Nova and more; the system downloads one when you choose it), and font files you add. An added `.ttf`, `.otf` or `.ttc` file is copied into Leaf's own folder and used only in Leaf; it can be removed from the list again. Each name is shown in its own face, and a search narrows the list. Headings use the family's bold; code stays monospaced. If a chosen font goes missing, the text shows in the default face.
- Pictures: paste or drop an image into a note and Leaf keeps it in an `attachments` folder beside your notes, writing `![](attachments/…)` into the text. A picture on a line of its own is shown in the note. PDF exports include the pictures; HTML exports link to them (the links work while the page sits beside your notes folder), and rich text leaves them out for now.
- Tables: `| a | b |` with a `|---|---|` row under it is shown as a table, its columns lined up and its header in bold, with `:---` and `---:` for alignment. Tab and ⇧Tab move between cells, Return adds a row (an empty row ends the table), and Format → Table (⌥⌘T) inserts one. Tables are exported to HTML, PDF and rich text as real tables.
- Export: File → Export saves the note as Markdown, HTML, PDF or rich text, and Edit → Copy as Rich Text (⌥⌘C) puts it on the clipboard formatted, ready to paste into Mail or Pages. The exported document looks like the note: the same headings, lists, checkboxes, quotes, code blocks, highlights, tags and links.
- Tags and wiki links: `#tag` is coloured in the text, and `[[Note name]]` reads as a link. Typing `#` suggests tags already used in your notes, typing `[[` suggests note titles. ⌘-click a wiki link to open that note (it is started for you if it does not exist yet), or a tag to see every note with it in the gallery.
- Find and replace inside a note: the ⌘F bar has a replace row (one match or all) and a `.*` switch for regular expressions, where `$1` stands for a captured group.
- Outline: ⇧⌘O (or the outline button over a note) lists the note's headings; a click jumps to one. It also shows the note's length: words, characters and reading time. The word count sits in the toolbar while you write.
- ⌘F in the gallery searches it: titles and the whole text, in the notes, the archive or the trash.
- More settings: what the main shortcut opens (the last note, all notes, a new note or search), where the sheet appears, whether a click outside or opening a link hides it, line spacing, spell checking, emoji shortcodes, how long the trash keeps notes, and a folder for the archive.
- Edits from another Mac or app are merged: if a note changes outside Leaf while you have unsaved text, the two are merged line by line. A "(conflict …)" copy appears only when both changed the same lines.
- Trash: deleting a note (right-click → Move to Trash, ⌘⌫ in the gallery, or File → Move Note to Trash) moves it into a hidden `.trash` folder inside your notes folder, so it syncs with them. The gallery's Show menu lists the trash; Restore Note brings a note back, and Delete Forever or Empty Trash remove notes for good after asking. Notes older than 30 days in the trash are deleted automatically.
- Archive: ⌘E (File → Archive Note) moves the note into the `Archive` folder inside your notes folder, with the date in its name, and starts a new note. The gallery's Show menu lists archived notes; right-click one to move it back. Notes can also be archived from the gallery.
- A keyboard cheat sheet: ⌘/ (Help → Keyboard Shortcuts, or "All Shortcuts…" in Settings) shows every shortcut, grouped and drawn as keys. Global shortcuts appear as you recorded them.
- A welcome screen on first launch: what Leaf does, the shortcuts (changeable right there) and the keys that work inside the sheet.
- Find inside a note: ⌘F opens a small bar over the text, every match is highlighted and the current one stands out. ⌘G and ⇧⌘G (or Return and the arrows in the bar) step through them, Esc closes it. Case and accents are ignored, so "cafe" finds "Café".
- A shortcut (⌃⌥M by default) that fills the screen's working area with the sheet, and restores its previous size when pressed again.
- A round button in the top-left corner of a note goes back to the gallery.
- Appearance settings inside the sheet.
  - Light, dark or system theme.
  - A translucent sheet: the transparency slider decides how much of what is behind the window shows through, and the text stays fully opaque.
  - "Hide from screen capture" (best effort: newer macOS capture APIs may ignore it).
- Text settings: the note face (default, rounded, serif or monospaced — all of them ship with macOS) and the text size. Code blocks stay monospaced.
- Search with ⌘P (File → Search Notes…) inside the sheet.
  - Finds notes by title (letters in order are enough, like "mtng" for "Meeting notes") and by any part of their text, ignoring case and accents: "елка" finds "Ёлка", "cafe" finds "Café".
  - Shows where the text matched, with the match highlighted. Opening a note found by its text selects the match.
  - An empty search lists all notes, newest first. The index lives in `~/Library/Caches/Leaf` and is rebuilt from the notes whenever needed.
- All Notes gallery inside the sheet: press ⌃⌥G from anywhere (configurable) or ⌘O in the sheet.
  - Notes appear as tiles or as a list, with title, preview and date. Pinned notes stay on top.
  - The round sort button next to the layout switch opens a *Sort by* menu: date modified, date created or title. The gear on the right opens Settings.
  - Right-click a note to pin or unpin it, or to show it in Finder. Pinning does not change the note's date.
  - Arrow keys choose, Return or a click opens, Esc hides.
  - Moving from an emptied note to another one removes the empty file, just like starting a new note.
- A note reopens with the caret where you left it, also after a relaunch.
- Clicking outside the sheet hides it. It also steps aside after opening a link or showing a note in Finder.
- Glass look for the sheet's controls: Liquid Glass on macOS 26, translucent material on macOS 15.
- New Note: press ⌃⌥N from anywhere (configurable in Settings) or ⌘N in the sheet (File → New Note). The menu bar item has it too.
  - Pressing it again on an untouched new note does not pile up empty notes.
  - A note whose text you deleted is removed from disk when you start a new one. A note is only removed when it holds nothing anyone wrote.
- Live Markdown preview in the sheet.
  - Headings, bold, italic, strikethrough, highlight, inline code and links are styled as you type.
  - Markdown syntax is hidden except on the line you are editing.
  - Also rendered: quotes and callouts with colored bars, horizontal rules, code block backgrounds, list bullets and clickable checkboxes.
  - ⌘-click opens a link.
- Syntax highlighting in fenced code blocks for Swift, Python, JavaScript, TypeScript, JSON, shell, Go, Rust, C/C++/Objective-C, C#, Java, Kotlin, Ruby, SQL, YAML, HTML/XML and CSS. Multi-line comments and strings are highlighted across lines.
- A Copy button on every code block copies its code to the clipboard.
- Emoji:
  - type `:` and a few letters to get emoji suggestions (arrows and Return to pick, Esc to close);
  - a complete shortcode such as `:tada:` turns into 🎉 as you type;
  - Edit → Emoji & Symbols (⌃⌘Space) opens the system emoji viewer from the sheet.
- Editing helpers:
  - Return continues lists, checklists (new items start unchecked), numbered lists and quotes. Return on an empty item ends the list, or moves a nested item one level up.
  - Tab and Shift-Tab indent and outdent list items.
  - ⌘B bold, ⌘I italic, ⌘⇧X strikethrough, ⌘⇧H highlight and ⌘K link wrap the selection, or unwrap it when it is already formatted.
  - View → Show Markdown Source (⌥⌘U) switches between the rendered and the raw text.
- A floating sheet that appears over every app, including full-screen apps and all Spaces, on ⌥Space (configurable), without activating Leaf. Esc hides it.
- Notes are plain Markdown files in a folder you choose (`~/Documents/Leaf` by default). Each file starts with a small frontmatter block (`id`, `created`) and is named after its title.
- Crash-safe saving:
  - Autosave 300 ms after you stop typing, and at least every 2 s while you type.
  - An immediate save when the sheet hides, on sleep and on quit.
  - A recovery journal that restores text after a crash.
  - Writes flushed to disk (`F_FULLFSYNC`) that keep file creation dates and Finder tags.
- Changes made to a note outside Leaf are reloaded. If both sides changed, the other version is kept as a separate "(conflict …)" note instead of being overwritten.
- Menu bar item and Settings inside the sheet: shortcuts, notes folder, launch at login, Dock icon.
- English and Russian interface.
- Tests: frontmatter round-trips, storage failure and conflict cases, a crash test that kills a writing process with SIGKILL 100 times, and a UI test for show → type → hide → relaunch.
- Repository setup: PolyForm Noncommercial 1.0.0 license, README, contributor guide with CLA, code of conduct, security policy, architecture docs and decision records, CI workflow, issue and pull request templates.
