# ADR-0011: Live preview uses display-only attributes

**Status:** Accepted, 2026-09-17. Refines [ADR-0003](0003-editor-text-engine.md) after [Spike 0001](../spikes/0001-textkit2.md).

## Context
ADR-0003 chose TextKit 2 subject to a spike. The spike compared writing live-preview attributes into `NSTextStorage` with returning styled paragraphs from `NSTextContentStorageDelegate`, and checked widgets drawn by custom layout fragments.

## Decision
- **Styling is display-only.**
  - `NSTextStorage` holds the Markdown text with uniform base attributes.
  - The Editor implements `textContentStorage(_:textParagraphWith:)` and returns a styled copy of the paragraph, built from MarkdownEngine spans.
  - When the caret moves to another line, or when a parse change affects other paragraphs (for example a fence), the Editor calls `edited(.editedAttributes, …)` on those ranges so TextKit requests them again.
- **Hidden markers** use a near-zero-width font (0.01 pt) and a clear color. The caret's line is always revealed.
- **Widgets are drawn, not attached.**
  - Checkboxes, code-block backgrounds and similar decorations are drawn by `NSTextLayoutFragment` subclasses returned from `NSTextLayoutManagerDelegate`.
  - Characters a widget covers stay in the text, transparent and at full width.
  - Text attachments (U+FFFC) are not used for anything backed by Markdown syntax. Images (Stage 3) get their own ADR.
- **Threading:** layout fragment subclasses are `nonisolated` and capture immutable state when created.
- The paragraph delegate must be cheap (well under 1 ms per paragraph), so MarkdownEngine exposes per-line spans from its incremental parse, not a whole-document pass.

## Consequences
- Opening and typing cost does not depend on note length: 31 ms to open and 3.2 ms typing p95 at 10,000 lines, 99 ms and 3.0 ms at 50,000.
- Undo, find, copy/paste and saving operate on pure Markdown with no filtering.
- Tables need a fragment-drawn design (Stage 3).
- Before release, the spike benchmark must pass on macOS 15, the deployment target. It has only been measured on macOS 27.
