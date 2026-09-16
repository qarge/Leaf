# ADR-0003: Editor on NSTextView with TextKit 2, gated by a spike

**Status:** Accepted, 2026-09-16. Spike passed on 2026-09-17 ([report](../spikes/0001-textkit2.md)); the rendering approach is refined by [ADR-0011](0011-live-preview-rendering.md).

## Context
Live preview has to style Markdown as you type and hide syntax markers outside the line being edited. It must stay under 16 ms per keystroke in 10,000-line notes and work with input methods, composed emoji and VoiceOver. TextKit 2 is Apple's current engine and supports view-based attachments, but it has **no public API for hiding characters inline**. TextKit 1 can hide glyphs through `NSLayoutManagerDelegate`, but it is the legacy engine.

## Decision
- Use `NSTextView` backed by **TextKit 2**.
- `MarkdownEngine` produces semantic spans. The editor turns them into attributes only for changed blocks.
- Markers outside the current line are hidden with attributes: a near-zero-width font and a clear color. The line holding the caret is always revealed, so the caret never enters hidden text.
- Checkboxes, images, code-block copy buttons and tables are drawn with `NSTextAttachmentViewProvider`. Code-block backgrounds and quote bars are drawn by a custom `NSTextLayoutFragment`.
- Styling changes are never registered with undo. No restyling happens while marked text (IME composition) is active.
- **Spike (2–3 days) before building the editor.** It passes only if all of these hold on a 10,000-line document:
  - typing takes under 16 ms per keystroke;
  - scrolling does not jump;
  - Russian and Japanese IME work;
  - ZWJ emoji and flags behave correctly;
  - VoiceOver reads the text;
  - markers hide and reveal correctly.

## Consequences
- If the spike fails, the fallback is TextKit 1 (`NSLayoutManager`, with hidden markers as null glyphs). A new ADR would record that switch.
- Touching `NSTextView.layoutManager` silently switches the view to TextKit 1, so code review must reject it.
