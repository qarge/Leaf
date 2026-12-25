// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// Block-level facts about one line.
public struct LineInfo: Hashable, Sendable {
    /// The block a line is or belongs to.
    public enum Block: Hashable, Sendable {
        case blank
        case paragraph
        case heading(level: Int)
        case thematicBreak
        case fence(language: String?, isOpening: Bool)
        case code(language: String?)
        case table(TableInfo)
    }

    /// The line's block.
    public var block: Block
    /// Number of leading `>` markers.
    public var quoteDepth: Int
    /// The type of the callout this line belongs to (`note`, `warning`…), lowercased.
    public var callout: String?
    /// Its marker, when the line is a list item.
    public var listItem: ListItem?

    /// Whether the line is part of a table, its delimiter row included.
    public var isTable: Bool { if case .table = block { true } else { false } }
}
