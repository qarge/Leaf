// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// One line of a GFM table: which row it is, the columns of the table, and where its cells are.
public struct TableInfo: Hashable, Sendable {
    public enum Row: Hashable, Sendable {
        /// The first line, the one above the delimiter.
        case header
        /// `|---|:--:|`, which sets the alignments and is not text.
        case delimiter
        case body
    }

    public var row: Row
    public var alignments: [TableAlignment]
    /// The text of each cell, trimmed, in line coordinates. A row may hold fewer cells than there are columns.
    public var cells: [NSRange]

    public init(row: Row, alignments: [TableAlignment], cells: [NSRange]) {
        self.row = row
        self.alignments = alignments
        self.cells = cells
    }

    public var columns: Int { alignments.count }
}
