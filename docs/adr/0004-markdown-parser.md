# ADR-0004: Own incremental Markdown parser

**Status:** Accepted, 2026-09-16

## Context
The live editor needs exact UTF-16 ranges for every syntax marker. It also needs re-parsing limited to changed blocks and extensions that CommonMark and GFM do not define: `==highlight==`, `[[wiki links]]`, `> [!note]` callouts, `#tags`, `:shortcodes:`. Export (HTML, PDF, RTF) should match what the editor shows.

Options considered:
- **swift-markdown** (Apple, Apache-2.0, wraps cmark-gfm): full GFM, but it re-parses the whole document, reports positions as UTF-8 line and column, and needs a second pass for extensions. It adds 2 dependencies.
- **cmark-gfm** directly (C, BSD-2): the same limitations plus a C API.
- **Own parser.**

## Decision
Write our own parser in the `MarkdownEngine` module, with no dependencies.
- **Blocks:** paragraphs, ATX headings, bullet, ordered and task lists, blockquotes and callouts, fenced code, thematic breaks, GFM tables, frontmatter.
- **Inlines:** the CommonMark delimiter-run algorithm for `*` and `_`, code spans, `~~`, `==`, links, autolinks, images, wiki links, tags, shortcodes.
- **Incremental:** the document is an array of blocks with line ranges. After an edit, the scanner restarts at the block containing the change and stops once its state matches the previous parse again (this matters for fenced code). Inlines are parsed lazily for changed or visible blocks.
- All ranges are UTF-16 offsets that match `NSString` and `NSTextStorage`.
- Export renders from the same AST.

## Consequences
- More work than using a library. Rare edge cases will differ from CommonMark, and those differences are documented in the module.
- Test cases are written by us. The CommonMark and GFM `spec.txt` files are CC-BY-SA, so they are not vendored.
- A 10,000-line performance test is part of the suite.
