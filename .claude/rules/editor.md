---
paths:
  - "Sources/Editor/**"
  - "Tests/EditorTests/**"
  - "App/SheetPanel*.swift"
  - "App/SheetController*.swift"
  - "Spikes/TextKit2/**"
---

# Editor rules

Moved verbatim from CLAUDE.md on 2026-12-01 (the owner's choice): they load when a session touches the editor, the
sheet panel or `SheetController`.

- Live-preview styling is display-only, via `NSTextContentStorageDelegate`. Never write styling into `NSTextStorage`.
- Widgets are drawn by `nonisolated` `NSTextLayoutFragment` subclasses, not attachments.
- Never touch `NSTextView.layoutManager`: it silently switches the view to TextKit 1.
- Never use `NSIntersectionRange` to clamp a caret: it turns an empty range at the end of the text into `{0, 0}`.
- For on-screen geometry use `MarkdownEditor.containerRect(of:)`, which lays out the viewport first. `enumerateTextSegments` and `firstRect(forCharacterRange:)` report wrong y positions for just-edited lines. A pointer's hit test may read layout fragment frames once it has found the line with `characterIndexForInsertion(at:)`, which lays the viewport out (`pictureFrames`, the copy button; `aResizeStartsOnlyWhereThePictureIsAfterAnEditAboveIt` guards it): a layout pass of its own would run on every pointer move.
- TextKit 2 reuses layout fragments on `invalidateLayout`: anything a fragment draws from `Decorations` (offsets, widths, hover) changes only through `invalidateDisplay`, which makes the paragraphs and fragments again.
- The editor's find matches are recomputed on every edit and on `load()`; per-note caches are reset in `load()`: table widths, failed pictures, the picture reads under way (a read writes only while `picturesBeingLoaded` still names it), and decoded pictures except those the new text still shows, so a note read again does not jump while its pictures come back.
- Tags and wiki links: `TagSyntax.isNameCharacter` is the one rule both the parser and the editor's suggestions use. `SheetController.reloadSuggestionSources()` fills `MarkdownEditor.noteTitles` and `knownTags` from the note summaries on every note switch, never per keystroke: a full scan is too slow.
- New editing commands go into `EditCommands` as pure functions with before → after tests ([CONVENTIONS.md CV-13.9](../../docs/standards/CONVENTIONS.md#13-tests)).
- Wide blocks: a table row off the caret is one line (`.byClipping`) drawn moved by its table's sideways offset; the row at the caret is raw Markdown and wraps, never moved, because the caret and selection are drawn where TextKit laid the text out. A click on any row drawn in its grid places the caret and follows the drag itself (`MarkdownTextView.dragSelection(to:)`), since AppKit's drag tracking would select towards the text it laid out, not the text drawn; `tableCaret` and `sidewaysShift` judge a row by what is drawn (`showsSyntax`), not by the live selection, and while such a drag lasts (`dragAnchor`) a row laid out anew is drawn by the same rule. The caret's cell is counted by the pipes (`TableLine.cellIndex`), never by the parser's trimmed cell ranges: an empty cell's range lies after its spaces. A picture's room under its line is paragraph spacing (`ParagraphStyler`, `DecoratedLayoutFragment.room`); its frame starts under the fragment's last line of text.
- Scroll to the caret only through `MarkdownTextView.scrollRangeToVisible`, which lays the viewport out first: AppKit calls it inside the edit, before the edited line is laid out, and the view then shrank and jumped up with every key on the last line (`typingOnTheLastLineNeverScrollsBack`).
- Scrolling is Leaf's own (the owner's request, 2026-09-29): `SheetPanel.sendEvent` hands every scroll-wheel event to `DirectScrolling` (Editor) and never to the views. It moves the innermost scroll view under the pointer that has room, exactly by the event's delta, clamped to the clip view's travel (its own `contentInsets` included); sideways deltas move only a table or a picture wider than the text. Momentum is applied the same way (the owner wants the glide), so a swipe glides and stops dead at an end, like hitting a wall; a gesture and its momentum stay with the scroll view they began in. Do not bring back elasticity tweaks, KVO or clip view subclasses: they fought AppKit's concurrent scrolling and drew the text twice.
- `Spikes/TextKit2` is a throwaway benchmark harness. Keep it until the Editor has its own benchmarks.
