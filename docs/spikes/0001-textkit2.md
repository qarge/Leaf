# Spike 0001: TextKit 2 live preview

**Date:** 2026-09-17 · **Decision gated:** [ADR-0003](../adr/0003-editor-text-engine.md) · **Outcome:** ✅ go, with display-only attributes ([ADR-0011](../adr/0011-live-preview-rendering.md))

## Question

Can `NSTextView` on TextKit 2 host Leaf's live Markdown preview on a 10,000-line note within budget? The budget: typing under 16 ms per keystroke, a note opening in under 200 ms, no scroll jumps. On top of that, IME and composed emoji must work, syntax markers must hide and reveal reliably, and the view must never fall back to TextKit 1.

## Setup

- Apple M1 Pro, 16 GB, macOS 27.0 (26A428), Xcode 27.0, release build.
- Harness: [`Spikes/TextKit2`](../../Spikes/TextKit2).
  - The styler is a throwaway regex styler. The real parser is MarkdownEngine (ADR-0004).
  - The document is synthetic, 10,000 lines: headings, bold, italic and inline code on every line, tasks, quotes, fenced code, wrapped paragraphs, Cyrillic, 👨‍👩‍👧, 🇺🇦, 👍🏽.
- Every timed operation includes the edit, the text view layout, `NSTextViewportLayoutController.layoutViewport()` and `window.displayIfNeeded()`. GPU compositing is not included.
- Two strategies were compared:
  - **storage:** attributes are written into `NSTextStorage`, restyled in `didProcessEditing` and when the caret changes line;
  - **display:** `NSTextStorage` stays plain; `NSTextContentStorageDelegate.textContentStorage(_:textParagraphWith:)` returns a styled copy of each paragraph for display only. A caret line change calls `edited(.editedAttributes)` on the old and new line, so TextKit asks the delegate again.
- In both strategies, markers are hidden with a 0.01 pt font and a clear color. A task's `[ ]` stays full width but transparent, and a custom `NSTextLayoutFragment` draws a checkbox there. Another custom fragment draws code-block backgrounds.

## Results: display strategy, 10,000 lines

Two further runs agreed within ±0.5 ms.

| Check | Result | Budget | |
|---|---|---|---|
| Open 10,000 lines (load + first viewport) | 31–40 ms | < 200 ms | ✅ |
| Typing, middle of document (p50 / p95 / max) | 2.7 / 3.2 / 8.5 ms | p95 < 16 ms | ✅ |
| Typing, end of document | 1.8 / 2.1 / 2.7 ms | p95 < 16 ms | ✅ |
| Return key (new paragraph) | 2.9 / 3.4 / 4.0 ms | p95 < 16 ms | ✅ |
| Delete backward (joins paragraphs) | 3.0 / 3.6 / 4.4 ms | p95 < 16 ms | ✅ |
| Typing on a code fence line (full block rescan in the spike) | 7.2 / 7.8 / 7.9 ms | p95 < 16 ms | ✅ |
| Caret down one line (hide + reveal) | 2.5 / 3.3 / 7.9 ms | p95 < 16 ms | ✅ |
| `**` width: hidden / caret on line / hidden again | 0.01 / 13.68 / 0.01 pt | < 1 / > 5 / < 1 | ✅ |
| Checkbox fragment drawn when inactive, plain when caret on line | yes / yes | | ✅ |
| Code-block background fragment | yes | | ✅ |
| Caret over 👨‍👩‍👧 (8 UTF-16 units) and back, over 🇺🇦 (4), delete 🇺🇦, undo | 8 / yes / 4 / 4 / restored | | ✅ |
| IME: composing → commit "日本", line styled again afterwards | works | | ✅ |
| Undo after typing and a caret move (styling adds no undo steps) | 1 step, text restored | | ✅ |
| Scroll top→bottom in 2,500 pt steps: content moved after layout settled | 0 times | 0 | ✅ |
| Jump to far lines: target visible after one `scrollRangeToVisible` | 0 misses; p95 17.6 ms | | ✅ |
| Document height estimate before / after scrolling everything | 171,861 / 175,622 pt (+2.2 %) | info | ℹ️ |
| Stayed on TextKit 2 (no `willSwitchToNSLayoutManagerNotification`) | yes | | ✅ |

**Real key events.** Keystrokes sent through System Events into the interactive window took 3.7–7.7 ms from keyDown to layout. The worst case was 15.4 ms, on the first keystroke after the window activated.

**50,000 lines, display strategy:**
- open: 99 ms;
- typing p95: 3.0 ms (the same as at 10,000 lines, because layout is viewport-based);
- caret p95: 3.2 ms;
- no scroll jumps;
- only the fence-line edit exceeded the budget (29 ms), caused by the spike's O(document) block rescan. MarkdownEngine is incremental.

## Results: storage strategy, 10,000 lines (where it differs)

| Check | Result | |
|---|---|---|
| Open 10,000 lines | **2,329 ms**: every line must be styled into the storage up front | ❌ |
| Typing, middle (p95) | 6.7 ms | ✅ |
| Return / delete (p95) | 10.8 / 11.1 ms | ✅ (3× slower) |
| Typing on a fence line (max) | **409 ms** when opening or closing a fence restyles the rest of the note | ❌ |
| Lines styled during the run | 26,609 (display: 7,588) | |

All functional checks (hiding, emoji, IME, undo, scrolling, fragments) passed for both strategies.

## Findings

1. **TextKit 2 is fast enough, with display-only attributes.** Styling on demand for laid-out paragraphs makes opening and typing independent of note length. The storage strategy scales with note length and is ruled out.
2. **Hiding markers with a near-zero font works.** Rendered width is 0.01 pt, and the line stays TextKit 2. Revealing and hiding a line on each caret move costs about 3 ms.
3. **Styling in the display layer never touches `NSTextStorage`.** So undo, the find bar, copy/paste and the saved text all see pure Markdown with no extra work.
4. **Attachments are the wrong tool for checkboxes and similar widgets.** `NSTextAttachmentViewProvider` needs a U+FFFC character in the text, which would change the Markdown on disk. Draw such widgets in a custom `NSTextLayoutFragment` over transparent, width-preserving characters instead. Tables (Stage 3) need a design of their own along the same lines.
5. **`NSTextLayoutFragment` is not main-actor isolated.** Subclasses must be `nonisolated` and must draw only from immutable state captured when they are created.
6. **Scroll position is stable.** The height estimate corrects itself by about 2 % while scrolling, but content never moved under the viewport after layout settled, and far jumps landed on target.
7. **Composing text works.** `setMarkedText` → `insertText` commits correctly with styling active. The storage strategy must skip restyling while text is marked; the display strategy may keep styling.
8. **In code-block fragments, use the container width.** The spike used `layoutFragmentFrame.width`, so backgrounds follow line length.

## Not verified (needs a person)

These need a human, or input sources that are not enabled on this Mac:

- Japanese or Chinese input method with the candidate window. The IME test drove the text-input API directly.
- VoiceOver reading and navigating. Automated check: the accessibility value is the full Markdown text, markers included.
- The emoji & symbols viewer (⌃⌘Space) inserting into the view.
- Trackpad momentum scrolling on a 10,000-line note.
- **macOS 15.** Only macOS 27 was measured. The benchmark should run once on macOS 15, the deployment target, in a VM or on a CI runner, before the Editor ships.

How to run the manual checks: [`Spikes/TextKit2/README.md`](../../Spikes/TextKit2/README.md).
