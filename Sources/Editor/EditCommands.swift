// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// Markdown-aware editing commands, as pure functions of the text, its parse and the selection.
/// A `nil` result means "not applicable here": the text view does its default thing.
enum EditCommands {
    /// A table line split at its pipes: the spaces before it and every cell as written, spaces and all. An escaped
    /// pipe (`\|`) stays in its cell, as the parser reads it. Written back, the line has a pipe at both ends, so a
    /// cell added first or last, empty, is still a cell.
    private struct TableLine {
        var indentation = ""
        var cells: [String] = []
        /// Where each cell starts in the line as it was read.
        private var starts: [Int] = []

        init(_ line: String) {
            let units = Array(line.utf16)
            func text(_ range: Range<Int>) -> String { String(decoding: units[range], as: UTF16.self) }
            var i = 0
            while i < units.count, isSpaceOrTab(units[i]) { i += 1 }
            indentation = text(0..<i)
            if i < units.count, units[i] == 0x7C { i += 1 }
            var start = i
            var isEscaped = false
            while i < units.count {
                if isEscaped {
                    isEscaped = false
                } else if units[i] == 0x5C {
                    isEscaped = true
                } else if units[i] == 0x7C {
                    cells.append(text(start..<i))
                    starts.append(start)
                    start = i + 1
                }
                i += 1
            }
            let rest = text(start..<units.count)
            if !rest.utf16.allSatisfy(isSpaceOrTab) || cells.isEmpty {
                cells.append(rest)
                starts.append(start)
            }
        }

        var text: String { indentation + "|" + cells.joined(separator: "|") + "|" }

        /// The cell a position in the line falls in: the last one starting at or before it.
        func cellIndex(at offset: Int) -> Int {
            starts.lastIndex { $0 <= offset } ?? 0
        }

        /// Where the caret goes in a cell: before its text, or after the first space of an empty one.
        func contentStart(of index: Int) -> Int {
            guard index < cells.count else { return (text as NSString).length - 1 }
            let cell = cells[index]
            let spaces = cell.utf16.prefix(while: isSpaceOrTab).count
            return starts[index] + (spaces == cell.utf16.count ? min(1, spaces) : spaces)
        }

        func inserting(_ cell: String, at index: Int) -> String {
            var line = self
            line.cells.insert(cell, at: min(index, cells.count))
            return line.text
        }

        func removing(at index: Int) -> String {
            var line = self
            if index < cells.count { line.cells.remove(at: index) }
            return line.text
        }

        func replacing(at index: Int, with cell: String) -> String {
            var line = self
            if index < cells.count { line.cells[index] = cell }
            return line.text
        }
    }

    /// One level of list indentation. A tab is 4 columns, enough to nest under `- ` and `10. ` alike.
    private static let indentUnit = "\t"
    /// The most spaces one level of indentation takes away.
    private static let indentSpaces = 4
    /// The fewest characters after a colon that ask for emoji.
    private static let shortestShortcodeQuery = 2
    /// The most characters looked back over for the colon of a shortcode.
    private static let longestShortcode = 40
    /// The most characters looked back over for the brackets of a wiki link.
    private static let longestWikiLinkQuery = 120

    // MARK: Return

    /// Continues lists, tasks and quotes; an empty item or quote line ends them (a nested empty item is outdented).
    /// Inside fenced code the new line keeps the current line's indentation.
    static func newline(text: NSString, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(containing: selection.location)
        guard NSMaxRange(selection) <= NSMaxRange(line.range) else { return nil }  // a selection across lines
        let caret = selection.location - line.range.location
        let lineText = text.substring(with: line.range) as NSString
        let spans = document.spans(inLineAt: line.index)
        let quoteEnd = quoteEnd(of: spans)

        func insert(_ string: String) -> TextEdit {
            TextEdit(
                range: selection, replacement: string,
                selection: NSRange(location: selection.location + (string as NSString).length, length: 0))
        }

        if case .code = line.info.block {
            let indentation = lineText.substring(to: leadingWhitespaceEnd(lineText, from: quoteEnd, limit: caret))
            return insert("\n" + indentation)
        }

        if let item = line.info.listItem, case .paragraph = line.info.block,  // not one whose code begins here
            let marker = spans.first(where: \.kind.isListMarker)
        {
            guard caret >= item.contentStart else { return nil }
            let content = lineText.substring(from: item.contentStart)
            if content.allSatisfy(\.isWhitespace), selection.length == 0 {
                if item.indent > 0 {
                    return indent(text: text, document: document, selection: selection, outdents: true)
                }
                let prefix = NSRange(location: line.range.location + quoteEnd, length: line.range.length - quoteEnd)
                return TextEdit(
                    range: prefix, replacement: "", selection: NSRange(location: prefix.location, length: 0))
            }
            var next = item.marker
            if let number = item.number {
                next = "\(number + 1)\(item.marker.suffix(1))"
            }
            let prefix = lineText.substring(to: marker.range.location)
            return insert("\n" + prefix + next + " " + (item.isChecked == nil ? "" : "[ ] "))
        }

        if line.info.quoteDepth > 0 {
            let rest = lineText.substring(from: quoteEnd)
            if rest.allSatisfy(\.isWhitespace), selection.length == 0 {
                return TextEdit(
                    range: line.range, replacement: "", selection: NSRange(location: line.range.location, length: 0))
            }
            return insert("\n" + lineText.substring(to: quoteEnd))
        }
        return nil
    }

    // MARK: Tab / Shift-Tab

    /// Indents or outdents every list item touched by the selection by one level. Returns `nil` when no list item
    /// is touched (so Tab inserts a tab); returns an edit that changes nothing when an item cannot be outdented.
    static func indent(text: NSString, document: MarkdownDocument, selection: NSRange, outdents: Bool) -> TextEdit? {
        let first = document.lineIndex(containing: selection.location)
        var last = document.lineIndex(containing: NSMaxRange(selection))
        if last > first, document.line(at: last).range.location == NSMaxRange(selection) { last -= 1 }
        let lines = (first...last).map { document.line(at: $0) }
        guard lines.contains(where: { $0.info.listItem != nil }) else { return nil }

        let blockStart = lines[0].range.location
        let blockEnd = NSMaxRange(lines[last - first].range)
        var result = ""
        // (position in the old text, change in length) for every modification, to move the selection along.
        var changes: [(at: Int, removed: Int, inserted: Int)] = []
        var cursor = blockStart
        for line in lines {
            let lineStart = line.range.location
            let end = min(NSMaxRange(line.rangeWithBreak), blockEnd)
            guard line.info.listItem != nil else {
                result += text.substring(with: NSRange(location: cursor, length: end - cursor))
                cursor = end
                continue
            }
            let at = lineStart + quoteEnd(of: document.spans(inLineAt: line.index))
            result += text.substring(with: NSRange(location: cursor, length: at - cursor))
            if outdents {
                let removed = removableIndentation(text, at: at, lineEnd: NSMaxRange(line.range))
                changes.append((at, removed, 0))
                cursor = at + removed
            } else {
                result += indentUnit
                changes.append((at, 0, (indentUnit as NSString).length))
                cursor = at
            }
            result += text.substring(with: NSRange(location: cursor, length: end - cursor))
            cursor = end
        }

        func moved(_ position: Int) -> Int {
            var shift = 0
            for change in changes where change.at <= position {
                shift += change.inserted - min(change.removed, position - change.at)
            }
            return position + shift
        }
        let start = moved(selection.location)
        return TextEdit(
            range: NSRange(location: blockStart, length: blockEnd - blockStart), replacement: result,
            selection: NSRange(location: start, length: moved(NSMaxRange(selection)) - start))
    }

    // MARK: ⌘⌫

    /// ⌘⌫ with nothing before the caret on its line: the line break before it goes, so holding the shortcut keeps
    /// deleting upwards. Nil elsewhere, where the text view clears the line up to the caret.
    static func deleteToLineStart(document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(containing: selection.location)
        guard selection.length == 0, selection.location == line.range.location, line.index > 0 else { return nil }
        let above = NSMaxRange(document.line(at: line.index - 1).range)
        return TextEdit(
            range: NSRange(location: above, length: selection.location - above), replacement: "",
            selection: NSRange(location: above, length: 0))
    }

    // MARK: Inline formatting

    /// Wraps the selection in `marker` (`**`, `*`, `~~`, `==`), or takes the marks away when they are the selection's
    /// own: one span of that style covers all of it, or they are plain text to the parser (around several lines).
    /// With an empty selection, inserts a pair and puts the caret between them. Nil where the marks would run into
    /// others: only two tildes or equals signs are a mark, three or more are text.
    static func toggleWrap(
        _ marker: String, text: NSString, document: MarkdownDocument, selection: NSRange
    ) -> TextEdit? {
        let length = (marker as NSString).length
        let character = (marker as NSString).character(at: 0)
        let start = selection.location
        let end = NSMaxRange(selection)
        // The marks around the selection, and those it starts and ends with.
        let before = run(of: character, in: text, endingAt: start)
        let after = run(of: character, in: text, startingAt: end)
        let first = min(run(of: character, in: text, startingAt: start), selection.length)
        let last = min(run(of: character, in: text, endingAt: end), selection.length)

        /// The edit that takes away the marks, those around the selection first.
        func unwrapped(around: (before: Int, after: Int)) -> TextEdit {
            let left = NSRange(
                location: start + length - around.before,
                length: selection.length - 2 * length + around.before + around.after)
            return TextEdit(
                range: NSRange(
                    location: start - around.before, length: selection.length + around.before + around.after),
                replacement: text.substring(with: left),
                selection: NSRange(location: start - around.before, length: left.length))
        }
        let kind: SpanKind =
            switch marker {
            case "**": .strong
            case "*": .emphasis
            case "~~": .strikethrough
            default: .highlight
            }
        let line = document.line(containing: start)
        let isOneSpan = document.spans(inLineAt: line.index).contains { span in
            let content = line.range.location + span.range.location
            let contentEnd = content + span.range.length
            return span.kind == kind && content >= start - before + length && content <= start + first
                && contentEnd >= end - last && contentEnd <= end + after - length
        }
        if isOneSpan { return unwrapped(around: (min(before, length), min(after, length))) }

        // Marks that style nothing: around several lines, or next to a space.
        func arePlain(_ marks: Int, at location: Int) -> Bool {
            // A single "*" is a mark of its own only in an odd run: "**x**" is bold, "***x***" is both.
            guard marks >= length, length > 1 || marks % 2 == 1 else { return false }
            let line = document.line(containing: location)
            let range = NSRange(location: location - line.range.location, length: length)
            // A mark's span holds its characters alone; in a link's address they are part of a longer one.
            return !document.spans(inLineAt: line.index).contains {
                $0.kind == .syntax && NSIntersectionRange($0.range, range).length > 0
                    && run(of: character, in: text, startingAt: line.range.location + $0.range.location)
                        >= $0.range.length
            }
        }
        if arePlain(before, at: start - length), arePlain(after, at: end) {
            return unwrapped(around: (length, length))
        }
        if selection.length > 2 * length, arePlain(first, at: start), arePlain(last, at: end - length) {
            return unwrapped(around: (0, 0))
        }

        guard length == 1 || character == 0x2A || before + first + last + after == 0 else { return nil }
        return TextEdit(
            range: selection, replacement: marker + text.substring(with: selection) + marker,
            selection: NSRange(location: start + length, length: selection.length))
    }

    /// `[selection]()` with the caret in the parentheses, or `[](url)` with the caret in the brackets when the
    /// selection is a URL.
    static func insertLink(text: NSString, selection: NSRange) -> TextEdit {
        let selected = text.substring(with: selection)
        if !selected.isEmpty, !selected.contains(where: \.isWhitespace), LinkScheme.of(selected) != nil {
            return TextEdit(
                range: selection, replacement: "[](\(selected))",
                selection: NSRange(location: selection.location + 1, length: 0))
        }
        return TextEdit(
            range: selection, replacement: "[\(selected)]()",
            selection: NSRange(location: selection.location + selection.length + 3, length: 0))
    }

    // MARK: Emoji shortcodes

    /// The partial shortcode before the caret, like `:hea` in `I :hea‸`: at least two characters after a colon that
    /// starts a word, outside code. `range` covers the colon and the query.
    static func shortcodeQuery(text: NSString, document: MarkdownDocument, caret: Int) -> (
        range: NSRange, query: String
    )? {
        guard let start = shortcodeStart(text: text, document: document, end: caret) else { return nil }
        let range = NSRange(location: start, length: caret - start)
        let query = text.substring(with: NSRange(location: start + 1, length: caret - start - 1))
        guard (query as NSString).length >= shortestShortcodeQuery, query.contains(where: \.isLetter) else {
            return nil
        }
        return (range, query)
    }

    /// Replaces a just-typed complete shortcode (`:heart:` with the caret after the closing colon) with its emoji.
    static func completedShortcode(text: NSString, document: MarkdownDocument, caret: Int) -> TextEdit? {
        guard caret >= 3, text.character(at: caret - 1) == 0x3A,
            let start = shortcodeStart(text: text, document: document, end: caret - 1),
            let emoji = EmojiShortcodes.emoji(
                for: text.substring(with: NSRange(location: start + 1, length: caret - start - 2)))
        else { return nil }
        return completing(NSRange(location: start, length: caret - start), with: emoji)
    }

    /// Puts `text` in place of what is typed so far (a shortcode, a note's name, a tag), the caret after it.
    static func completing(_ range: NSRange, with text: String) -> TextEdit {
        TextEdit(
            range: range, replacement: text,
            selection: NSRange(location: range.location + (text as NSString).length, length: 0))
    }

    private static func isShortcodeCharacter(_ unit: UInt16) -> Bool {
        (0x61...0x7A).contains(unit) || (0x41...0x5A).contains(unit) || (0x30...0x39).contains(unit)
            || unit == 0x5F || unit == 0x2B || unit == 0x2D
    }

    /// The colon starting a shortcode that runs up to `end`, if the characters between are shortcode characters.
    private static func shortcodeStart(text: NSString, document: MarkdownDocument, end: Int) -> Int? {
        let line = document.line(containing: end)
        var index = end
        while index > line.range.location {
            let unit = text.character(at: index - 1)
            guard unit == 0x3A else {
                guard isShortcodeCharacter(unit), end - index < longestShortcode else { return nil }
                index -= 1
                continue
            }
            let colon = index - 1
            if colon > line.range.location {
                let before = text.character(at: colon - 1)
                guard isSpaceOrTab(before) || before == 0x28 || before == 0x3E else { return nil }  // ( or >
            }
            return isInCode(document: document, line: line, offset: colon - line.range.location) ? nil : colon
        }
        return nil
    }

    // MARK: Tables

    /// A starter table: two columns, a delimiter row and one empty row, with the caret in the first header cell.
    static func insertTable(text: NSString, selection: NSRange, columns: Int = 2, rows: Int = 1) -> TextEdit {
        let line = "|" + String(repeating: "  |", count: columns)
        let delimiter = "|" + String(repeating: " --- |", count: columns)
        var table = ([line, delimiter] + Array(repeating: line, count: rows)).joined(separator: "\n")
        let start = selection.location
        // A table starts its own line…
        if start > 0, !isLineBreak(text.character(at: start - 1)) { table = "\n" + table }
        let end = NSMaxRange(selection)
        if end < text.length, !isLineBreak(text.character(at: end)) { table += "\n" }  // …and ends it (audit ED-14)
        return TextEdit(
            range: NSRange(location: start, length: selection.length), replacement: table,
            selection: NSRange(location: start + (table.hasPrefix("\n") ? 3 : 2), length: 0))
    }

    /// Tab and ⇧Tab inside a table: to the next or the previous cell, and past the last one a new row.
    /// The delimiter row is markup, not a row to type in, so it is stepped over. Nil for a selection that ends past the
    /// table: the key replaces it.
    static func tableTab(text: NSString, document: MarkdownDocument, selection: NSRange, outdents: Bool) -> TextEdit? {
        let line = document.line(containing: selection.location)
        let index = line.index
        guard case .table(let info) = line.info.block, let table = document.tableLines(around: index),
            NSMaxRange(selection) <= NSMaxRange(document.rangeWithBreaks(of: table))
        else { return nil }
        let cell = cellIndex(at: selection, in: line, of: text)
        if outdents {
            if info.row != .delimiter, cell > 0 { return selecting(cell - 1, inLineAt: index, of: document, text) }
            guard let above = document.tableRow(from: index, step: -1) else { return nil }
            return selecting(Int.max, inLineAt: above, of: document, text)
        }
        if info.row != .delimiter, cell + 1 < info.cells.count {
            return selecting(cell + 1, inLineAt: index, of: document, text)
        }
        if let below = document.tableRow(from: index) {
            return selecting(0, inLineAt: below, of: document, text)
        }
        return appendingRow(after: table.upperBound, columns: info.columns, of: document)
    }

    /// Return inside a table, as in a spreadsheet: down to the same column of the next row, its text selected; from
    /// the last row, into a new row, same column (the owner's request, 2026-10-06: it went to a new row at the end).
    /// From the header, the first row. On a last row that holds nothing, the row goes and the table ends. Nil for a
    /// selection that ends past the table, as for Tab.
    static func tableRow(text: NSString, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(containing: selection.location)
        guard case .table(let info) = line.info.block, let table = document.tableLines(around: line.index),
            NSMaxRange(selection) <= NSMaxRange(document.rangeWithBreaks(of: table))
        else { return nil }
        if info.row == .body, line.index == table.upperBound, info.cells.allSatisfy({ $0.length == 0 }) {
            return TextEdit(
                range: NSRange(location: line.range.location, length: line.range.length),
                replacement: "", selection: NSRange(location: line.range.location, length: 0))
        }
        let column =
            info.row == .delimiter
            ? 0 : min(cellIndex(at: selection, in: line, of: text), info.columns - 1)
        if let below = document.tableRow(from: line.index) {
            return selecting(column, inLineAt: below, of: document, text)
        }
        return appendingRow(after: table.upperBound, columns: info.columns, column: column, of: document)
    }

    /// ⇧Return inside a table: an empty line under the caret's row, which splits the table there; the rows under it
    /// are plain text until they get a header of their own (the owner's choice, 2026-10-14). At the start of a row
    /// (before its first cell's text) the line goes above the row. The header and the delimiter row cannot be split
    /// from each other, so there the line goes above the whole table, which moves down a line, as it does from the
    /// table's very start. The caret goes to the new line.
    static func tableSplit(text: NSString, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(containing: selection.location)
        guard case .table(let info) = line.info.block, NSMaxRange(selection) <= NSMaxRange(line.range),
            let table = document.tableLines(around: line.index)
        else { return nil }
        let before = text.substring(
            with: NSRange(location: line.range.location, length: selection.location - line.range.location))
        let location =
            if info.row != .body {
                document.line(at: table.lowerBound).range.location
            } else if before.utf16.allSatisfy({ isSpaceOrTab($0) || $0 == 0x7C }) {
                line.range.location
            } else {
                NSMaxRange(line.range)
            }
        // Under the row, the caret goes past the line break that ends the row; above, the new line is where it was.
        let caret = location == NSMaxRange(line.range) ? location + 1 : location
        return TextEdit(
            range: NSRange(location: location, length: 0), replacement: "\n",
            selection: NSRange(location: caret, length: 0))
    }

    /// A change of the table at the caret, as one edit of the whole table. The lines it has no reason to touch keep
    /// every character, and every line its own line break; a column added or removed gives each line a pipe at both
    /// ends. `nil` outside a table, and where the action cannot apply: there is no row above the header, and a table
    /// keeps its header and one column.
    static func table(_ action: TableAction, text: NSString, document: MarkdownDocument, selection: NSRange)
        -> TextEdit?
    {
        let index = document.lineIndex(containing: selection.location)
        guard case .table(let info) = document.line(at: index).info.block,
            let lines = document.tableLines(around: index)
        else { return nil }
        let start = document.line(at: lines.lowerBound).range.location
        let range = NSRange(location: start, length: NSMaxRange(document.line(at: lines.upperBound).range) - start)
        var rows = lines.map { text.substring(with: document.line(at: $0).range) }
        /// The line break after each row but the last; a new row gets the header's.
        var lineBreaks = lines.dropLast().map {
            let line = document.line(at: $0)
            return text.substring(with: NSRange(location: NSMaxRange(line.range), length: line.separatorLength))
        }
        let row = index - lines.lowerBound  // 0 is the header, 1 the delimiter row
        let caretOffset = selection.location - document.line(at: index).range.location
        let column = min(TableLine(rows[row]).cellIndex(at: caretOffset), info.columns - 1)
        let indentation = TableLine(rows[0]).indentation
        let blankRow = indentation + "|" + Array(repeating: "  ", count: info.columns).joined(separator: "|") + "|"
        var target = (row: row, column: column)
        switch action {
        case .rowAbove:
            guard row >= 2 else { return nil }
            rows.insert(blankRow, at: row)
            lineBreaks.insert(lineBreaks[0], at: row)
        case .rowBelow:
            target.row = max(row, 1) + 1
            rows.insert(blankRow, at: target.row)
            lineBreaks.insert(lineBreaks[0], at: min(target.row, lineBreaks.count))
        case .deleteRow:
            guard row >= 2 else { return nil }
            rows.remove(at: row)
            lineBreaks.remove(at: min(row, lineBreaks.count - 1))
            if row == rows.count { target.row = row == 2 ? 0 : row - 1 }  // the last row went: the one above it
        case .columnBefore, .columnAfter:
            target = (row == 1 ? 0 : row, action == .columnAfter ? column + 1 : column)
            rows = rows.indices.map { TableLine(rows[$0]).inserting($0 == 1 ? " --- " : "  ", at: target.column) }
        case .deleteColumn:
            guard info.columns > 1 else { return nil }
            rows = rows.map { TableLine($0).removing(at: column) }
            target = (row == 1 ? 0 : row, min(column, info.columns - 2))
        case .align(let alignment):
            rows[1] = TableLine(rows[1]).replacing(at: column, with: " \(delimiter(alignment)) ")
        case .deleteTable:
            // The line break after the table goes with it, or the one before it at the end of the text.
            var removed = document.rangeWithBreaks(of: lines)
            if removed == range, lines.lowerBound > 0 {
                let lineBreak = document.line(at: lines.lowerBound - 1).separatorLength
                removed = NSRange(location: range.location - lineBreak, length: range.length + lineBreak)
            }
            return TextEdit(range: removed, replacement: "", selection: NSRange(location: removed.location, length: 0))
        }
        lineBreaks.append("")
        let rowsWithBreaks = zip(rows, lineBreaks).map(+)
        let rowStart = start + (rowsWithBreaks[..<target.row].joined() as NSString).length
        let caret: Int
        if case .align = action {
            // Only the delimiter row changed: the caret stays in its cell, unless it was in that row.
            caret = rowStart + (row == 1 ? TableLine(rows[1]).contentStart(of: column) : caretOffset)
        } else {
            caret = rowStart + TableLine(rows[target.row]).contentStart(of: target.column)
        }
        return TextEdit(
            range: range, replacement: rowsWithBreaks.joined(), selection: NSRange(location: caret, length: 0))
    }

    /// The column of the cell the caret is in, when it is in a table.
    static func tableColumnQuery(text: NSString, document: MarkdownDocument, selection: NSRange) -> Int? {
        let line = document.line(containing: selection.location)
        guard case .table(let info) = line.info.block else { return nil }
        return min(cellIndex(at: selection, in: line, of: text), info.columns - 1)
    }

    /// A delimiter row's cell for a column lined up this way.
    private static func delimiter(_ alignment: TableAlignment) -> String {
        switch alignment {
        case .none: "---"
        case .left: ":---"
        case .center: ":---:"
        case .right: "---:"
        }
    }

    /// The cell the caret is in, counted by the pipes: the parser's cell ranges leave out the spaces, and an empty
    /// cell's range lies after them, so a caret after its first space seemed to be in the cell before.
    private static func cellIndex(at selection: NSRange, in line: MarkdownDocument.Line, of text: NSString) -> Int {
        TableLine(text.substring(with: line.range)).cellIndex(at: selection.location - line.range.location)
    }

    /// A cell's text selected, so typing replaces it, as Tab and Return leave it; in an empty cell the caret goes after
    /// the first space, so what is typed has a space on each side, as in a new row.
    private static func selecting(_ cell: Int, inLineAt index: Int, of document: MarkdownDocument, _ text: NSString)
        -> TextEdit?
    {
        guard case .table(let info) = document.line(at: index).info.block else { return nil }
        let line = document.line(at: index)
        guard !info.cells.isEmpty else {
            let caret = NSRange(location: line.range.location, length: 0)
            return TextEdit(range: caret, replacement: "", selection: caret)
        }
        let range = info.cells[max(0, min(cell, info.cells.count - 1))]
        var selection = NSRange(location: line.range.location + range.location, length: range.length)
        if range.length == 0 {
            var spaces = 0
            while selection.location - spaces > line.range.location,
                isSpaceOrTab(text.character(at: selection.location - spaces - 1))
            {
                spaces += 1
            }
            selection.location -= spaces - min(1, spaces)
        }
        return TextEdit(range: NSRange(location: selection.location, length: 0), replacement: "", selection: selection)
    }

    /// A new empty row after `index`, with the caret in `column`, after its first space.
    private static func appendingRow(after index: Int, columns: Int, column: Int = 0, of document: MarkdownDocument)
        -> TextEdit
    {
        let line = document.line(at: index)
        let row = "\n|" + String(repeating: "  |", count: max(1, columns))
        let end = NSMaxRange(line.range)
        return TextEdit(
            range: NSRange(location: end, length: 0), replacement: row,
            selection: NSRange(location: end + 3 + 3 * min(max(0, column), max(1, columns) - 1), length: 0))
    }

    /// The start of the table row an edit is about to leave blank, between two other rows. A blank line ends a table,
    /// so the rows under it turned into plain text (the owner's report, 2026-10-06). Nil for any other edit.
    static func emptiedTableRowQuery(
        byReplacing range: NSRange, with replacement: String, text: NSString, document: MarkdownDocument
    ) -> Int? {
        let line = document.line(containing: range.location)
        guard case .table(let info) = line.info.block, info.row == .body, document.tableContinues(after: line.index),
            NSMaxRange(range) <= NSMaxRange(line.range),
            !replacement.contains(where: \.isNewline)
        else { return nil }
        let left = (text.substring(with: line.range) as NSString).replacingCharacters(
            in: NSRange(location: range.location - line.range.location, length: range.length), with: replacement)
        return left.utf16.allSatisfy(isSpaceOrTab) ? line.range.location : nil
    }

    /// Takes out the blank line a table row was emptied to, with the line break before it, as Delete Row would, so the
    /// table stays whole; the caret goes to the end of the row above. Nil when no blank line starts at `start`.
    static func removeEmptiedTableRow(at start: Int, text: NSString, document: MarkdownDocument) -> TextEdit? {
        guard start <= text.length else { return nil }
        let line = document.line(containing: start)
        guard line.range.location == start, line.index > 0,
            text.substring(with: line.range).utf16.allSatisfy(isSpaceOrTab)
        else { return nil }
        let above = NSMaxRange(document.line(at: line.index - 1).range)
        let removed = NSRange(location: above, length: NSMaxRange(line.range) - above)
        return TextEdit(range: removed, replacement: "", selection: NSRange(location: removed.location, length: 0))
    }

    // MARK: Pictures

    /// A pasted or dropped picture's Markdown in place of the selection. Brackets in its name would end the markup
    /// early (audit ED-14); `path` comes as a link writes it.
    static func insertPicture(named name: String, at path: String, selection: NSRange) -> TextEdit {
        let alt = name.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        return completing(selection, with: "![\(alt)](\(path))")
    }

    /// The width of the picture on a line written into its markup, `![alt|300](file)`, in place of the one it had.
    /// The selection keeps its place in the text around it.
    static func pictureWidth(
        _ width: Int, inLineAt index: Int, text: NSString, document: MarkdownDocument, selection: NSRange
    ) -> TextEdit? {
        let line = document.line(at: index)
        let spans = document.spans(inLineAt: index)
        guard let picture = spans.first(where: \.kind.isImage) else { return nil }
        var size = NSRange(location: line.range.location + NSMaxRange(picture.range), length: 0)
        if case .image(_, .some) = picture.kind,
            let old = spans.first(where: { $0.kind == .syntax && $0.range.location == NSMaxRange(picture.range) })
        {
            size.length = old.range.length
        }
        let replacement = "|\(width)"
        let delta = (replacement as NSString).length - size.length
        func moved(_ location: Int) -> Int { location >= NSMaxRange(size) ? location + delta : location }
        let end = moved(NSMaxRange(selection))
        let start = moved(selection.location)
        return TextEdit(range: size, replacement: replacement, selection: NSRange(location: start, length: end - start))
    }

    // MARK: Tags and wiki links

    /// The note name being typed inside double brackets, like `[[Kit‸`, outside code. `range` covers the brackets
    /// and the name.
    static func wikiLinkQuery(text: NSString, document: MarkdownDocument, caret: Int) -> (
        range: NSRange, query: String
    )? {
        let line = document.line(containing: caret)
        var index = caret
        while index - 2 >= line.range.location, caret - index < longestWikiLinkQuery {
            let unit = text.character(at: index - 1)
            if unit == 0x5B, text.character(at: index - 2) == 0x5B {  // [[
                guard !isInCode(document: document, line: line, offset: index - 2 - line.range.location) else {
                    return nil
                }
                return (
                    NSRange(location: index - 2, length: caret - index + 2),
                    text.substring(with: NSRange(location: index, length: caret - index))
                )
            }
            guard unit != 0x5B, unit != 0x5D else { return nil }  // another bracket: not a name any more
            index -= 1
        }
        return nil
    }

    /// The `#tag` being typed at the caret, like `#kit‸`, outside code. `range` covers the `#` and the name.
    static func tagQuery(text: NSString, document: MarkdownDocument, caret: Int) -> (range: NSRange, query: String)? {
        let line = document.line(containing: caret)
        func isName(_ index: Int) -> Bool {
            TagSyntax.isNameCharacter(at: index, count: text.length) { text.character(at: $0) }
        }
        var index = caret
        while index > line.range.location, isName(index - 1) { index -= 1 }
        let hash = index - 1
        guard hash >= line.range.location, text.character(at: hash) == 0x23, caret > index,
            hash == line.range.location || !isName(hash - 1),
            !(0x30...0x39).contains(text.character(at: index)),  // #1 is not a tag
            !isInCode(document: document, line: line, offset: hash - line.range.location)
        else { return nil }
        return (
            NSRange(location: hash, length: caret - hash),
            text.substring(with: NSRange(location: index, length: caret - index))
        )
    }

    /// `range`, the part of a wiki link, a tag or a shortcode typed so far, up to the end of the name it is in. A
    /// link's closing brackets and a shortcode's closing colon count too.
    static func wholeName(from range: NSRange, text: NSString, document: MarkdownDocument) -> NSRange {
        let lineEnd = NSMaxRange(document.line(containing: range.location).range)
        var end = NSMaxRange(range)
        switch text.character(at: range.location) {
        case 0x23:  // #
            while end < lineEnd,
                TagSyntax.isNameCharacter(at: end, count: text.length, unit: { text.character(at: $0) })
            { end += 1 }
        case 0x5B:  // [
            while end < lineEnd, text.character(at: end) != 0x5B, text.character(at: end) != 0x5D { end += 1 }
            guard end + 1 < lineEnd, text.character(at: end) == 0x5D, text.character(at: end + 1) == 0x5D else {
                return range  // not closed: what follows is text
            }
            end += 2
        default:  // a shortcode's colon
            while end < lineEnd, isShortcodeCharacter(text.character(at: end)) { end += 1 }
            // Only a whole one: ":fireTODO:" has a word of its own after what was typed, and in ":smile:heart:" or
            // ":clock12:30" the colon belongs to what follows.
            let name = NSRange(location: range.location + 1, length: end - range.location - 1)
            guard end < lineEnd, text.character(at: end) == 0x3A,
                EmojiShortcodes.emoji(for: text.substring(with: name)) != nil,
                end + 1 == lineEnd || !isShortcodeCharacter(text.character(at: end + 1))
            else { return range }
            end += 1
        }
        return NSRange(location: range.location, length: end - range.location)
    }

    /// Whether `offset` inside the line is code, where markup means nothing.
    private static func isInCode(document: MarkdownDocument, line: MarkdownDocument.Line, offset: Int) -> Bool {
        document.spans(inLineAt: line.index).contains { $0.kind.isCode && NSLocationInRange(offset, $0.range) }
    }

    // MARK: Tasks and reminders

    /// Ticks or unticks the checkbox of a task line; the selection stays. Nil for any other line.
    static func toggleTask(inLineAt index: Int, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(at: index)
        guard let isChecked = line.info.listItem?.isChecked,
            let box = document.spans(inLineAt: index).first(where: \.kind.isTaskMarker)
        else { return nil }
        return TextEdit(
            range: NSRange(location: line.range.location + box.range.location + 1, length: 1),
            replacement: isChecked ? " " : "x", selection: selection)
    }

    /// Remind Me: writes `(@time)` at the end of the unticked checklist item at the caret, in place of the one it has,
    /// or takes it away (`time` nil). The caret stays where it was in the item's words. Nil outside such an item.
    static func remind(_ time: ReminderTime?, text: NSString, document: MarkdownDocument, selection: NSRange)
        -> TextEdit?
    {
        let line = document.line(containing: selection.location)
        let spans = document.spans(inLineAt: line.index)
        guard spans.contains(where: \.kind.isUntickedTask) else { return nil }
        let content = text.substring(with: line.range) as NSString
        var edited = content as String
        var caret = selection.location - line.range.location
        let existing = spans.first(where: \.kind.isReminder)
        if let existing, let time {
            // The new time takes the old one's place, so a second reminder written on the line stays second.
            let written = "(@" + time.text + ")"
            edited = content.replacingCharacters(in: existing.range, with: written)
            if caret >= NSMaxRange(existing.range) { caret += (written as NSString).length - existing.range.length }
        } else {
            if let existing {
                var start = existing.range.location
                while start > 0, content.character(at: start - 1) == 0x20 { start -= 1 }  // the spaces before go too
                edited = content.replacingCharacters(
                    in: NSRange(location: start, length: NSMaxRange(existing.range) - start), with: "")
                if caret > start { caret = max(start, caret - (NSMaxRange(existing.range) - start)) }
            }
            while edited.hasSuffix(" ") { edited.removeLast() }
            caret = min(caret, (edited as NSString).length)
            if let time { edited += " (@" + time.text + ")" }
        }
        return TextEdit(
            range: line.range, replacement: edited, selection: NSRange(location: line.range.location + caret, length: 0)
        )
    }

    // MARK: Replacing matches

    /// Replace: `match` gives way to `replacement` with the groups the pattern found filled in, the caret after it.
    static func replace(
        _ match: NSRange, with replacement: String, pattern: FindMatches.Pattern, text: NSString
    ) -> TextEdit {
        completing(match, with: pattern.replacement(replacement, for: match, in: text as String))
    }

    /// Replace All: every match in one edit, the caret at the start of the text. Nil when the text stays as it is.
    static func replaceAll(with replacement: String, pattern: FindMatches.Pattern, text: NSString) -> TextEdit? {
        let replaced = pattern.replacingAll(replacement, in: text as String)
        guard !text.isEqual(to: replaced) else { return nil }
        return TextEdit(
            range: NSRange(location: 0, length: text.length), replacement: replaced,
            selection: NSRange(location: 0, length: 0))
    }

    // MARK: Quote markers, spaces and runs

    /// Where the `>` markers that begin a line end, in the line; 0 without any.
    private static func quoteEnd(of spans: [Span]) -> Int {
        spans.filter { $0.kind == .quoteMarker }.map { NSMaxRange($0.range) }.max() ?? 0
    }

    private static func isSpaceOrTab(_ unit: unichar) -> Bool { unit == 0x20 || unit == 0x09 }

    /// Whether a character ends a line, as `MarkdownDocument` splits them.
    private static func isLineBreak(_ unit: unichar) -> Bool { unit == 0x0A || unit == 0x0D || unit == 0x2029 }

    private static func leadingWhitespaceEnd(_ line: NSString, from start: Int, limit: Int) -> Int {
        var index = start
        while index < limit, index < line.length, isSpaceOrTab(line.character(at: index)) { index += 1 }
        return index
    }

    /// One tab, or up to `indentSpaces` spaces, at `position`.
    private static func removableIndentation(_ text: NSString, at position: Int, lineEnd: Int) -> Int {
        guard position < lineEnd else { return 0 }
        if text.character(at: position) == 0x09 { return 1 }
        var count = 0
        while count < indentSpaces, position + count < lineEnd, text.character(at: position + count) == 0x20 {
            count += 1
        }
        return count
    }

    private static func run(of character: unichar, in text: NSString, endingAt end: Int) -> Int {
        var start = end
        while start > 0, text.character(at: start - 1) == character { start -= 1 }
        return end - start
    }

    private static func run(of character: unichar, in text: NSString, startingAt start: Int) -> Int {
        var end = start
        while end < text.length, text.character(at: end) == character { end += 1 }
        return end - start
    }
}
