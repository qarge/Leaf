# ADR-0012: Fonts beyond the four system designs

**Status:** Accepted, 2026-09-26. Extends the font note in the Stage 0 plan ("downloadable and custom fonts, Stage 3").

## Context
The editor offers four faces, all system designs (`EditorFont`: default, rounded, serif, monospaced). The roadmap asks for
downloadable and custom fonts. The Stage 0 plan left the download catalogue to this ADR. It noted that the Google Fonts
Developer API needs an API key.

Three things were checked on macOS 27:
- `NSFontManager.font(withFamily:traits:weight:size:)` takes 2.8 µs per call. Building a system-design font the way
  the editor does now takes 22 µs. Resolving a family on every paragraph therefore needs no cache.
- CoreText lists the fonts Apple offers to download (`kCTFontDownloadableAttribute`), with no key and no network code
  of ours. On this Mac that is 230 families that are not installed yet, for example Canela Text, Publico Text,
  Graphik, Proxima Nova, Founders Grotesk Text, Garamond and Spot Mono. The list takes about 0.2 s.
  `CTFontDescriptorMatchFontDescriptorsWithProgressHandler` has the system download a family: Spot Mono took 2.6 s.
  The system reported no percentages, only "stalled". The family worked in the same process at once. A new process
  had it without asking again, because downloaded fonts stay on the Mac for every app, as in Font Book. Pages and
  Keynote offer the same fonts.
- `CTFontManagerCreateFontDescriptorsFromURL` returns no descriptors for a file that is not a font.
  `CTFontManagerRegisterFontURLs` with the process scope accepts a copy of a font that is already installed.
  Registering posts `kCTFontManagerRegisteredFontsChangedNotification`.

## Decision
- **Four sources, one list.** The four system designs stay as they are. A font chooser in Settings adds:
  1. every family on this Mac, including fonts installed with Font Book;
  2. families Apple offers to download. The system downloads a family when it is chosen;
  3. font files the user adds (`.ttf`, `.otf`, `.ttc`). Leaf copies them into
     `~/Library/Application Support/Leaf/Fonts/` and registers them for its own process only. They are registered
     again at every launch.
- **The setting keeps its key.** `editorFont` still holds `system`, `rounded`, `serif` or `monospaced`. Any other
  value is a family name. Values written by older versions keep their meaning, so no migration is needed. A family
  that is missing (removed, or not downloaded yet) draws in the default face, so text never disappears.
- **Code stays monospaced**, whatever the text face is. Export keeps its own stylesheet.
- **Nothing is bundled.** Leaf ships no font files, so no font licences enter `THIRD_PARTY_NOTICES.md`. The user
  adds files at their own discretion. Apple licenses the downloadable fonts to macOS users, and Leaf only asks the
  system to fetch them.
- A downloaded family needs nothing at launch. If the system ever removes it, the text falls back to the default
  face and the chooser offers the download again.
- A change to the registered fonts (a download, an added or removed file) posts
  `kCTFontManagerRegisteredFontsChangedNotification`, and the sheet restyles the note.
- Removing an added font unregisters it and deletes Leaf's copy. The file the user chose stays where it was.

## Rejected
- **Google Fonts.** It needs an API key for the catalogue, or a hand-kept list of URLs. It also needs download code,
  checksums and a licence check for every font (most are OFL, some are Apache-2.0 or UFL).
- **Bundling fonts** (for example OFL faces): larger app, a notice for every font, and the macOS catalogue already
  covers the same styles.

## Consequences
- Choosing an Apple font needs a network connection the first time. The system does the download; the chooser shows
  a spinner, because no percentages come.
- Some downloadable families (many CJK and Indic faces) have no Latin or Cyrillic letters. The text view falls back
  per character, so text stays readable in them.
- CI cannot test downloads. The manual checklist covers them.
