// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// What one line hands to the next. Everything else about a line depends only on its own text,
/// which is what lets incremental parsing stop early.
struct BlockState: Hashable, Sendable {
    struct Fence: Hashable, Sendable {
        var character: UInt16
        var length: Int
        var language: String?
        /// Whether the code is inside a block comment or a multi-line string.
        var lexer: CodeLexer.State = .normal
    }

    var fence: Fence?
    var callout: String?
    /// Set while a table is being read: its alignments, and which row comes next.
    var table: Table?

    struct Table: Hashable, Sendable {
        var alignments: [TableAlignment]
        var next: TableInfo.Row
    }
}
