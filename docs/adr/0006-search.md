# ADR-0006: Search on the system SQLite with FTS5, no GRDB

**Status:** Superseded, 2026-09-19. Leaf now has two searches: the gallery's own (⌘F there, over titles and whole texts read from the files) and ⌘F inside a note. The SQLite index and the ⌘P switcher it served were removed at the owner's request; bring the index back only if reading every file becomes slow.

## Context
Full-text search has to find any substring, including Cyrillic, emoji and special characters, ignore case and diacritics, return snippets, and be rebuildable from files at any time. macOS ships `libsqlite3` with FTS5 enabled. SQLite 3.54 on the development machine supports the `trigram` tokenizer, and it matches Cyrillic case-insensitively and ZWJ emoji sequences.

## Decision
- A thin `actor` wraps the SQLite C API. The index lives in `~/Library/Caches/Leaf/`.
- An FTS5 table uses `tokenize='trigram'`.
- Text is normalized in Swift before indexing and querying: case folding, diacritic folding, `ё`→`е`. This keeps results the same on older system SQLite versions whose trigram tokenizer lacks `remove_diacritics`.
- Queries shorter than 3 characters use a plain scan.
- Highlights and snippets are computed in Swift against the original text.
- ⌘P uses our own in-memory fuzzy matcher over titles.
- Find in note uses `NSTextFinder` (Stage 2), then `NSRegularExpression` for regular expressions (Stage 3). All ranges are UTF-16, and emoji boundaries come from `rangeOfComposedCharacterSequences`.
- GRDB (MIT) is not used.

## Consequences
- There is no dependency, but we own about 200 lines of SQLite glue.
- Reconsider GRDB if the schema grows to need migrations or pooled concurrent access, for example from the Stage 4 CLI or MCP server.
