# Architecture Decision Records

Each file records one significant decision: its context, the decision, and its consequences. To change a decision, add a new ADR that supersedes the old one. Do not rewrite history.

| # | Decision | Status |
|---|---|---|
| [0001](0001-minimum-macos.md) | Minimum macOS 15 Sequoia | Accepted |
| [0002](0002-project-structure.md) | SwiftPM package for logic + XcodeGen app project | Accepted |
| [0003](0003-editor-text-engine.md) | NSTextView on TextKit 2, gated by a spike | Accepted (spike passed, refined by 0011) |
| [0004](0004-markdown-parser.md) | Own incremental Markdown parser | Accepted |
| [0005](0005-storage.md) | Plain `.md` files, frontmatter, journaled safe saves | Accepted |
| [0006](0006-search.md) | System SQLite FTS5, no GRDB | Superseded (2026-09-19: search reads the note files) |
| [0007](0007-global-hotkeys.md) | KeyboardShortcuts for global hotkeys | Accepted |
| [0008](0008-sheet-window.md) | Non-activating NSPanel sheet | Accepted |
| [0009](0009-distribution.md) | GitHub Releases, ad-hoc builds until a Developer ID exists | Accepted |
| [0010](0010-licensing.md) | PolyForm Noncommercial, permissive dependencies only, CLA | Accepted |
| [0011](0011-live-preview-rendering.md) | Live preview uses display-only attributes | Accepted |
| [0012](0012-fonts.md) | Fonts on this Mac, from Apple, and added files; nothing bundled | Accepted |
| [0013](0013-backups.md) | Backups into a folder the owner chooses; a restore that loses nothing | Accepted |
| [0014](0014-trash-stacks.md) | A notebook's notes lie together in the trash as a stack | Accepted |
| [0015](0015-attachments.md) | Pictures are plain files that go with the last note linking to them | Accepted |
| [0016](0016-commit-message-check.md) | Commit messages are checked by the owner's Mac-wide git hooks, not a hook here | Accepted |
| [0017](0017-self-deleting-notes-and-reminders.md) | Self-deleting notes and reminders keep their time in the note; Leaf's own timer acts on it | Accepted |
| [0018](0018-encrypted-notes.md) | Encrypted notes seal the body with a password that Touch ID releases | Partly replaced by 0019 and 0020 |
| [0019](0019-encrypted-notes-touch-id-and-own-passwords.md) | Encrypted notes open with Touch ID or their own password | Accepted |
| [0020](0020-encrypted-notes-sealed-whole.md) | Encrypted notes are sealed whole, apart from the title | Accepted |
