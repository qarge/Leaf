// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import MarkdownEngine

/// One replacement in the text and the selection to set after it. Applied as a single undoable edit.
struct TextEdit: Equatable {
    var range: NSRange
    var replacement: String
    var selection: NSRange
}

/// Markdown-aware editing commands, as pure functions of the text, its parse and the selection.
/// A `nil` result means "not applicable here": the text view does its default thing.
enum EditCommands {
    /// `block` added at the end of the text, a blank line apart from what is there, with the caret after it. The
    /// text already there is never changed.
    static func appendBlock(_ block: String, to text: NSString) -> TextEdit {
        let string = text as String
        let gap =
            string.isEmpty || string.hasSuffix("\n\n") ? "" : string.hasSuffix("\n") ? "\n" : "\n\n"
        let insertion = gap + block
        let end = text.length
        return TextEdit(
            range: NSRange(location: end, length: 0), replacement: insertion,
            selection: NSRange(location: end + (insertion as NSString).length, length: 0))
    }

    /// One level of list indentation. A tab is 4 columns, enough to nest under `- ` and `10. ` alike.
    static let indentUnit = "\t"

    // MARK: Return

    /// Continues lists, tasks and quotes; an empty item or quote line ends them (a nested empty item is outdented).
    /// Inside fenced code the new line keeps the current line's indentation.
    static func newline(text: NSString, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let line = document.line(at: document.lineIndex(containing: selection.location))
        guard NSMaxRange(selection) <= NSMaxRange(line.range) else { return nil }  // a selection across lines
        let caret = selection.location - line.range.location
        let lineText = text.substring(with: line.range) as NSString
        let spans = document.spans(inLineAt: line.index)
        let quoteEnd = spans.filter { $0.kind == .quoteMarker }.map { NSMaxRange($0.range) }.max() ?? 0

        func insert(_ string: String) -> TextEdit {
            TextEdit(
                range: selection, replacement: string,
                selection: NSRange(location: selection.location + (string as NSString).length, length: 0))
        }

        if case .code = line.info.block {
            let indentation = lineText.substring(to: leadingWhitespaceEnd(lineText, from: quoteEnd, limit: caret))
            return insert("\n" + indentation)
        }

        if let item = line.info.listItem,
            let marker = spans.first(where: { if case .listMarker = $0.kind { true } else { false } })
        {
            guard caret >= item.contentStart else { return nil }
            let content = lineText.substring(from: item.contentStart)
            if content.allSatisfy(\.isWhitespace), selection.length == 0 {
                if item.indent > 0 {
                    return indent(text: text, document: document, selection: selection, outdent: true)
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
            return insert("\n" + prefix + next + " " + (item.checked == nil ? "" : "[ ] "))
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
    static func indent(text: NSString, document: MarkdownDocument, selection: NSRange, outdent: Bool) -> TextEdit? {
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
            let lineEnd = NSMaxRange(line.range) + line.separatorLength
            let end = min(lineEnd, blockEnd)
            guard line.info.listItem != nil else {
                result += text.substring(with: NSRange(location: cursor, length: end - cursor))
                cursor = end
                continue
            }
            let quoteEnd =
                document.spans(inLineAt: line.index).filter { $0.kind == .quoteMarker }.map { NSMaxRange($0.range) }
                .max() ?? 0
            let at = lineStart + quoteEnd
            result += text.substring(with: NSRange(location: cursor, length: at - cursor))
            if outdent {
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

    // MARK: Inline formatting

    /// Wraps the selection in `marker` (`**`, `*`, `~~`, `==`), or removes the marker if the selection is already
    /// wrapped in it. With an empty selection, inserts a pair and puts the caret between them.
    static func toggleWrap(_ marker: String, text: NSString, selection: NSRange) -> TextEdit {
        let length = (marker as NSString).length
        let character = (marker as NSString).character(at: 0)
        let before = run(of: character, in: text, endingAt: selection.location)
        let after = run(of: character, in: text, startingAt: NSMaxRange(selection))
        // A single "*" is italic only when the surrounding runs are odd: "**x**" is bold, "***x***" is both.
        let wrapped = length == 1 ? before % 2 == 1 && after % 2 == 1 : before >= length && after >= length
        let selected = text.substring(with: selection)

        if wrapped {
            return TextEdit(
                range: NSRange(location: selection.location - length, length: selection.length + 2 * length),
                replacement: selected,
                selection: NSRange(location: selection.location - length, length: selection.length))
        }
        if selection.length > 2 * length, selected.hasPrefix(marker), selected.hasSuffix(marker) {
            let inner = (selected as NSString).substring(
                with: NSRange(location: length, length: selection.length - 2 * length))
            return TextEdit(
                range: selection, replacement: inner,
                selection: NSRange(location: selection.location, length: selection.length - 2 * length))
        }
        return TextEdit(
            range: selection, replacement: marker + selected + marker,
            selection: NSRange(location: selection.location + length, length: selection.length))
    }

    /// `[selection]()` with the caret in the parentheses, or `[](url)` with the caret in the brackets when the
    /// selection is a URL.
    static func insertLink(text: NSString, selection: NSRange) -> TextEdit {
        let selected = text.substring(with: selection)
        if !selected.isEmpty, !selected.contains(where: \.isWhitespace), URL(string: selected)?.scheme != nil {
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
        guard (query as NSString).length >= 2, query.contains(where: \.isLetter) else { return nil }
        return (range, query)
    }

    /// Replaces a just-typed complete shortcode (`:heart:` with the caret after the closing colon) with its emoji.
    static func completedShortcode(text: NSString, document: MarkdownDocument, caret: Int) -> TextEdit? {
        guard caret >= 3, text.character(at: caret - 1) == 0x3A,
            let start = shortcodeStart(text: text, document: document, end: caret - 1),
            let emoji = EmojiShortcodes.emoji(
                for: text.substring(with: NSRange(location: start + 1, length: caret - start - 2)))
        else { return nil }
        return replacing(NSRange(location: start, length: caret - start), with: emoji)
    }

    static func replacing(_ range: NSRange, with emoji: String) -> TextEdit {
        TextEdit(
            range: range, replacement: emoji,
            selection: NSRange(location: range.location + (emoji as NSString).length, length: 0))
    }

    /// The colon starting a shortcode that runs up to `end`, if the characters between are shortcode characters.
    private static func shortcodeStart(text: NSString, document: MarkdownDocument, end: Int) -> Int? {
        let line = document.line(at: document.lineIndex(containing: end))
        var index = end
        while index > line.range.location {
            let unit = text.character(at: index - 1)
            guard unit == 0x3A else {
                let isNameCharacter =
                    (0x61...0x7A).contains(unit) || (0x41...0x5A).contains(unit)
                    || (0x30...0x39).contains(unit) || unit == 0x5F || unit == 0x2B || unit == 0x2D
                guard isNameCharacter, end - index < 40 else { return nil }
                index -= 1
                continue
            }
            let colon = index - 1
            guard colon == line.range.location || [0x20, 0x09, 0x28, 0x3E].contains(text.character(at: colon - 1))
            else { return nil }
            let offset = colon - line.range.location
            let inCode = document.spans(inLineAt: line.index).contains { span in
                switch span.kind {
                case .code, .codeBlock, .fence: NSLocationInRange(offset, span.range)
                default: false
                }
            }
            return inCode ? nil : colon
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
        if start > 0, text.character(at: start - 1) != 0x0A { table = "\n" + table }  // a table starts its own line
        let end = NSMaxRange(selection)
        if end < text.length, text.character(at: end) != 0x0A { table += "\n" }  // …and ends it (audit ED-14)
        return TextEdit(
            range: NSRange(location: start, length: selection.length), replacement: table,
            selection: NSRange(location: start + (table.hasPrefix("\n") ? 3 : 2), length: 0))
    }

    /// Tab and ⇧Tab inside a table: to the next or the previous cell, and past the last one a new row.
    /// The delimiter row is markup, not a row to type in, so it is stepped over.
    static func tableTab(text: NSString, document: MarkdownDocument, selection: NSRange, outdent: Bool) -> TextEdit? {
        let index = document.lineIndex(containing: selection.location)
        guard case .table(let info) = document.line(at: index).info.block else { return nil }
        let line = document.line(at: index)
        let cell = cellIndex(at: selection.location - line.range.location, in: info)
        if outdent {
            if info.row != .delimiter, cell > 0 { return selecting(cell - 1, inLineAt: index, of: document) }
            guard let above = rowIndex(before: index, in: document) else { return nil }
            return selecting(Int.max, inLineAt: above, of: document)
        }
        if info.row != .delimiter, cell + 1 < info.cells.count {
            return selecting(cell + 1, inLineAt: index, of: document)
        }
        if let below = rowIndex(after: index, in: document) { return selecting(0, inLineAt: below, of: document) }
        return appendingRow(after: lastLine(ofTableAt: index, in: document), columns: info.columns, of: document)
    }

    /// Return inside a table: a new row below. On a row that holds nothing, the row goes and the table ends.
    static func tableRow(text: NSString, document: MarkdownDocument, selection: NSRange) -> TextEdit? {
        let index = document.lineIndex(containing: selection.location)
        guard case .table(let info) = document.line(at: index).info.block else { return nil }
        let line = document.line(at: index)
        let last = lastLine(ofTableAt: index, in: document)
        if info.row == .body, index == last, info.cells.allSatisfy({ $0.length == 0 }) {
            return TextEdit(
                range: NSRange(location: line.range.location, length: line.range.length),
                replacement: "", selection: NSRange(location: line.range.location, length: 0))
        }
        if let below = rowIndex(after: index, in: document), info.row != .body {
            return selecting(0, inLineAt: below, of: document)  // Return in the header goes to the first row
        }
        return appendingRow(after: last, columns: info.columns, of: document)
    }

    /// The next line of the table that holds cells, stepping over the delimiter row.
    private static func rowIndex(after index: Int, in document: MarkdownDocument) -> Int? {
        var next = index + 1
        while next < document.lineCount, case .table(let info) = document.line(at: next).info.block {
            if info.row != .delimiter { return next }
            next += 1
        }
        return nil
    }

    private static func rowIndex(before index: Int, in document: MarkdownDocument) -> Int? {
        var previous = index - 1
        while previous >= 0, case .table(let info) = document.line(at: previous).info.block {
            if info.row != .delimiter { return previous }
            previous -= 1
        }
        return nil
    }

    private static func lastLine(ofTableAt index: Int, in document: MarkdownDocument) -> Int {
        var last = index
        while last + 1 < document.lineCount, isTable(document.line(at: last + 1)) { last += 1 }
        return last
    }

    private static func isTable(_ line: MarkdownDocument.Line) -> Bool {
        if case .table = line.info.block { true } else { false }
    }

    /// Which cell a position in the line falls in: the last one that starts at or before it.
    private static func cellIndex(at offset: Int, in info: TableInfo) -> Int {
        var index = 0
        for (number, cell) in info.cells.enumerated() where cell.location <= offset { index = number }
        return index
    }

    /// Selects the text of a cell, so typing replaces it.
    private static func selecting(_ cell: Int, inLineAt index: Int, of document: MarkdownDocument) -> TextEdit? {
        guard case .table(let info) = document.line(at: index).info.block else { return nil }
        let line = document.line(at: index)
        guard !info.cells.isEmpty else {
            let caret = NSRange(location: line.range.location, length: 0)
            return TextEdit(range: caret, replacement: "", selection: caret)
        }
        let range = info.cells[max(0, min(cell, info.cells.count - 1))]
        let selection = NSRange(location: line.range.location + range.location, length: range.length)
        return TextEdit(range: NSRange(location: selection.location, length: 0), replacement: "", selection: selection)
    }

    private static func appendingRow(after index: Int, columns: Int, of document: MarkdownDocument) -> TextEdit {
        let line = document.line(at: index)
        let row = "\n|" + String(repeating: "  |", count: max(1, columns))
        let end = NSMaxRange(line.range)
        return TextEdit(
            range: NSRange(location: end, length: 0), replacement: row,
            selection: NSRange(location: end + 3, length: 0))
    }

    // MARK: Tags and wiki links

    /// The note name being typed inside double brackets, like `[[Kit‸`, outside code. `range` covers the brackets
    /// and the name.
    static func wikiLinkQuery(text: NSString, document: MarkdownDocument, caret: Int) -> (
        range: NSRange, query: String
    )? {
        let line = document.line(at: document.lineIndex(containing: caret))
        var index = caret
        while index - 2 >= line.range.location, caret - index < 120 {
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
        let line = document.line(at: document.lineIndex(containing: caret))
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

    /// Whether `offset` inside the line is code, where markup means nothing.
    private static func isInCode(document: MarkdownDocument, line: MarkdownDocument.Line, offset: Int) -> Bool {
        document.spans(inLineAt: line.index).contains { span in
            switch span.kind {
            case .code, .codeBlock, .fence: NSLocationInRange(offset, span.range)
            default: false
            }
        }
    }

    // MARK: Helpers

    private static func leadingWhitespaceEnd(_ line: NSString, from start: Int, limit: Int) -> Int {
        var index = start
        while index < min(limit, line.length), [0x20, 0x09].contains(line.character(at: index)) { index += 1 }
        return index
    }

    /// One tab, or up to 4 spaces, at `position`.
    private static func removableIndentation(_ text: NSString, at position: Int, lineEnd: Int) -> Int {
        guard position < lineEnd else { return 0 }
        if text.character(at: position) == 0x09 { return 1 }
        var count = 0
        while count < 4, position + count < lineEnd, text.character(at: position + count) == 0x20 { count += 1 }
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
