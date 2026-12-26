// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

// MARK: One line

/// A line together with its line break.
extension MarkdownDocument.Line {
    /// The line's characters and its line break, if it has one.
    var rangeWithBreak: NSRange { NSRange(location: range.location, length: range.length + separatorLength) }
}

// MARK: The lines of a document

/// Lines by a place in the text, and the lines of a table.
extension MarkdownDocument {
    /// The line that holds `location`.
    func line(containing location: Int) -> Line { line(at: lineIndex(containing: location)) }

    /// The characters of `lines`, the last one's line break included.
    func rangeWithBreaks(of lines: ClosedRange<Int>) -> NSRange {
        let start = line(at: lines.lowerBound).range.location
        return NSRange(location: start, length: NSMaxRange(line(at: lines.upperBound).rangeWithBreak) - start)
    }

    /// Whether `index` and the line after it are in one table: two tables never touch, another line ends the first.
    func tableContinues(after index: Int) -> Bool {
        index >= 0 && index + 1 < lineCount && line(at: index).info.isTable && line(at: index + 1).info.isTable
    }

    /// The lines of the table that line `index` is part of: the header, the delimiter row, then the rows. Nil outside
    /// a table.
    func tableLines(around index: Int) -> ClosedRange<Int>? {
        guard index < lineCount, line(at: index).info.isTable else { return nil }
        var first = index
        while tableContinues(after: first - 1) { first -= 1 }
        var last = index
        while tableContinues(after: last) { last += 1 }
        return first...last
    }

    /// The table's next line after `index` (before it, with a `step` of -1) that holds cells; the delimiter row counts
    /// only where `countsDelimiter` says so.
    func tableRow(from index: Int, step: Int = 1, countsDelimiter: (Line) -> Bool = { _ in false }) -> Int? {
        var row = index
        while tableContinues(after: step > 0 ? row : row - 1) {
            row += step
            guard case .table(let info) = line(at: row).info.block else { return nil }
            if info.row != .delimiter || countsDelimiter(line(at: row)) { return row }
        }
        return nil
    }
}
