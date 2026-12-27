// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// What one line hands to the next. Everything else about a line depends only on its own text,
/// which is what lets incremental parsing stop early.
struct BlockState: Hashable, Sendable {
    /// An open fenced code block.
    struct Fence: Hashable, Sendable {
        /// The backtick or tilde of its fence.
        var character: UInt16
        /// How many of them opened it: at least as many close it.
        var length: Int
        /// How many quotes it opened in: a line inside gives up no more `>` than that.
        var quoteDepth: Int
        /// The first word after the fence.
        var language: String?
        /// Whether the code is inside a block comment or a multi-line string.
        var lexer: CodeLexer.State = .normal
    }

    /// A table being read.
    struct Table: Hashable, Sendable {
        /// One for each column.
        var alignments: [TableAlignment]
        /// The row the next line is.
        var next: TableInfo.Row
    }

    /// Set inside a fenced code block.
    var fence: Fence?
    /// The type of the callout the quote is in: its latest `> [!type]` line sets it.
    var callout: String?
    /// Set while a table is being read.
    var table: Table?
}
