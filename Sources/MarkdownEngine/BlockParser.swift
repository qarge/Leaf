// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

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

/// The block-level parse of one line.
struct ParsedLine: Hashable, Sendable {
    var info: LineInfo
    var spans: [Span]
    /// Where inline syntax is parsed; `nil` for code, fences, breaks and blank lines.
    var inlineRange: Range<Int>?
    var stateAfter: BlockState
}

/// Line-by-line block parsing. Supported: ATX headings, thematic breaks, fenced code, block quotes, callouts,
/// bullet / ordered / task list items, paragraphs. Deliberately not supported (documented deviations from
/// CommonMark): setext headings, indented code blocks, HTML blocks, link reference definitions, lazy
/// continuation of quotes into fences.
enum BlockParser {
    /// `nextLine` gives the characters of the line below, which only a table header needs: a line is a header
    /// only when a delimiter row (`|---|`) follows it. It is read lazily, so other lines never pay for it.
    static func parse(_ c: [UInt16], state: BlockState, nextLine: () -> [UInt16]? = { nil }) -> ParsedLine {
        var spans: [Span] = []
        var i = 0

        // Block quote markers: up to 3 spaces, ">", one optional space; repeated for nesting.
        var quoteDepth = 0
        while true {
            let j = skip(c, from: i, max: 3, where: isSpace)
            guard j < c.count, c[j] == ascii(">") else { break }
            var end = j + 1
            if end < c.count, c[end] == ascii(" ") || c[end] == ascii("\t") { end += 1 }
            spans.append(Span(.quoteMarker, NSRange(location: j, length: end - j)))
            quoteDepth += 1
            i = end
        }
        var callout = quoteDepth > 0 ? state.callout : nil

        func line(_ block: LineInfo.Block, list: ListItem? = nil, inline: Range<Int>? = nil, next: BlockState)
            -> ParsedLine
        {
            ParsedLine(
                info: LineInfo(block: block, quoteDepth: quoteDepth, callout: callout, listItem: list),
                spans: spans, inlineRange: inline, stateAfter: next)
        }

        let indentEnd = skip(c, from: i, where: isSpaceOrTab)

        // Inside a fenced code block: only a closing fence ends it.
        if let fence = state.fence {
            let whole = NSRange(location: i, length: c.count - i)
            let run = count(c, from: indentEnd, of: fence.character)
            if run >= fence.length, skip(c, from: indentEnd + run, where: isSpaceOrTab) == c.count {
                spans.append(Span(.fence(language: fence.language), whole))
                return line(.fence(language: fence.language, isOpening: false), next: BlockState(callout: callout))
            }
            spans.append(Span(.codeBlock(language: fence.language), whole))
            var next = fence
            if let rules = CodeLexer.rules(for: fence.language) {
                let lexed = CodeLexer.tokenize(c, range: i..<c.count, rules: rules, state: fence.lexer)
                spans += lexed.spans
                next.lexer = lexed.state
            }
            return line(.code(language: fence.language), next: BlockState(fence: next, callout: callout))
        }

        if indentEnd == c.count {
            return line(.blank, next: BlockState(callout: callout))
        }

        // Tables. A row is a table row while the state says so; the first one needs the delimiter row below it.
        if let table = state.table, table.next != .header, quoteDepth == 0 {
            if let row = tableRow(c, from: indentEnd, table: table, spans: &spans) {
                return line(
                    .table(row.info), inline: row.inline,
                    next: BlockState(
                        callout: callout, table: BlockState.Table(alignments: row.info.alignments, next: .body)))
            }
        }
        if quoteDepth == 0, state.table == nil, c[indentEnd...].contains(ascii("|")),
            let alignments = nextLine().flatMap(tableDelimiter),
            case let cells = tableCells(c, from: indentEnd), cells.count == alignments.count
        {
            markPipes(c, from: indentEnd, spans: &spans)
            let info = TableInfo(row: .header, alignments: alignments, cells: cells)
            return line(
                .table(info), inline: indentEnd..<c.count,
                next: BlockState(callout: callout, table: BlockState.Table(alignments: alignments, next: .delimiter)))
        }

        // Callout header: "> [!type]" with an optional fold marker and title.
        if quoteDepth > 0, let header = calloutHeader(c, at: indentEnd) {
            callout = header.type
            spans.append(
                Span(.calloutMarker(type: header.type), NSRange(location: indentEnd, length: header.end - indentEnd)))
            let title = skip(c, from: header.end, where: isSpaceOrTab)
            return line(.paragraph, inline: title..<c.count, next: BlockState(callout: callout))
        }

        let next = BlockState(callout: callout)
        let indent = indentEnd - i

        // Fence opening: ``` or ~~~ (3 or more). Backtick fences cannot have a backtick in the info string.
        let fenceCharacter = indentEnd < c.count ? c[indentEnd] : 0
        if fenceCharacter == ascii("`") || fenceCharacter == ascii("~") {
            let run = count(c, from: indentEnd, of: fenceCharacter)
            let info = Array(c[(indentEnd + run)...])
            if run >= 3, fenceCharacter == ascii("~") || !info.contains(ascii("`")) {
                let words = String(decoding: info, as: UTF16.self).split(whereSeparator: \.isWhitespace)
                let language = words.first.map(String.init)
                spans.append(Span(.fence(language: language), NSRange(location: i, length: c.count - i)))
                let fence = BlockState.Fence(character: fenceCharacter, length: run, language: language)
                return line(
                    .fence(language: language, isOpening: true), next: BlockState(fence: fence, callout: callout))
            }
        }

        // Thematic break: 3+ of the same "-", "*" or "_", spaces allowed between. Checked before list items.
        if indent <= 3, isThematicBreak(c, from: indentEnd) {
            spans.append(Span(.thematicBreak, NSRange(location: i, length: c.count - i)))
            return line(.thematicBreak, next: next)
        }

        // ATX heading: 1–6 "#" then a space, a tab or the end of the line.
        if indent <= 3 {
            let level = count(c, from: indentEnd, of: ascii("#"))
            let afterHashes = indentEnd + level
            if (1...6).contains(level), afterHashes == c.count || isSpaceOrTab(c[afterHashes]) {
                let contentStart = skip(c, from: afterHashes, where: isSpaceOrTab)
                spans.append(Span(.syntax, NSRange(location: indentEnd, length: contentStart - indentEnd)))
                let contentEnd = closingHashesStart(c, contentStart: contentStart)
                if contentEnd < c.count {
                    spans.append(Span(.syntax, NSRange(location: contentEnd, length: c.count - contentEnd)))
                }
                spans.append(
                    Span(.heading(level: level), NSRange(location: contentStart, length: contentEnd - contentStart)))
                return line(.heading(level: level), inline: contentStart..<contentEnd, next: next)
            }
        }

        // List item: "-", "*", "+" or 1–9 digits with "." / ")", then a space, a tab or the end of the line.
        if let item = listItem(c, markerStart: indentEnd, indentColumns: columns(c, from: i, to: indentEnd)) {
            let markerLength = (item.marker as NSString).length
            spans.append(
                Span(.listMarker(ordered: item.number != nil), NSRange(location: indentEnd, length: markerLength)))
            if let checked = item.checked {  // "[ ]" follows the marker and one space
                spans.append(
                    Span(.taskMarker(checked: checked), NSRange(location: indentEnd + markerLength + 1, length: 3)))
            }
            return line(.paragraph, list: item, inline: item.contentStart..<c.count, next: next)
        }

        return line(.paragraph, inline: indentEnd..<c.count, next: next)
    }

    // MARK: Tables

    /// The delimiter row below the header: `|---|:--:|`, at least one dash per column. Returns the alignments.
    static func tableDelimiter(_ c: [UInt16]) -> [TableAlignment]? {
        var i = skip(c, from: 0, where: isSpaceOrTab)
        guard i < c.count else { return nil }
        if c[i] == ascii("|") { i += 1 }
        var alignments: [TableAlignment] = []
        while i < c.count {
            i = skip(c, from: i, where: isSpaceOrTab)
            let left = i < c.count && c[i] == ascii(":")
            if left { i += 1 }
            let dashes = count(c, from: i, of: ascii("-"))
            guard dashes > 0 else { return nil }
            i += dashes
            let right = i < c.count && c[i] == ascii(":")
            if right { i += 1 }
            i = skip(c, from: i, where: isSpaceOrTab)
            let alignment: TableAlignment =
                switch (left, right) {
                case (true, true): .center
                case (true, false): .left
                case (false, true): .right
                case (false, false): .none
                }
            alignments.append(alignment)
            guard i < c.count else { break }
            guard c[i] == ascii("|") else { return nil }
            i += 1
            if skip(c, from: i, where: isSpaceOrTab) == c.count { break }  // a trailing pipe ends the row
        }
        return alignments.isEmpty ? nil : alignments
    }

    /// The delimiter row, or a body row, while a table is open. `nil` ends the table.
    private static func tableRow(_ c: [UInt16], from start: Int, table: BlockState.Table, spans: inout [Span])
        -> (info: TableInfo, inline: Range<Int>?)?
    {
        if table.next == .delimiter {
            guard tableDelimiter(c) != nil else { return nil }
            spans.append(Span(.tableRule, NSRange(location: start, length: c.count - start)))
            return (TableInfo(row: .delimiter, alignments: table.alignments, cells: []), nil)
        }
        guard c[start...].contains(ascii("|")) else { return nil }
        markPipes(c, from: start, spans: &spans)
        let cells = Array(tableCells(c, from: start).prefix(table.alignments.count))
        return (TableInfo(row: .body, alignments: table.alignments, cells: cells), start..<c.count)
    }

    /// The trimmed content of every cell of a row. A leading and a trailing pipe are optional; `\\|` is text.
    static func tableCells(_ c: [UInt16], from start: Int) -> [NSRange] {
        var cells: [NSRange] = []
        var i = skip(c, from: start, where: isSpaceOrTab)
        if i < c.count, c[i] == ascii("|") { i += 1 }
        var cellStart = i
        var escaped = false
        while i < c.count {
            if escaped {
                escaped = false
            } else if c[i] == ascii("\\") {
                escaped = true
            } else if c[i] == ascii("|") {
                cells.append(trimmed(c, cellStart..<i))
                cellStart = i + 1
            }
            i += 1
        }
        let rest = trimmed(c, cellStart..<c.count)
        // A trailing pipe closes the last cell; anything after it is one more cell.
        if rest.length > 0 || cells.isEmpty { cells.append(rest) }
        return cells
    }

    private static func markPipes(_ c: [UInt16], from start: Int, spans: inout [Span]) {
        var escaped = false
        for i in start..<c.count {
            if escaped {
                escaped = false
            } else if c[i] == ascii("\\") {
                escaped = true
            } else if c[i] == ascii("|") {
                spans.append(Span(.tableRule, NSRange(location: i, length: 1)))
            }
        }
    }

    private static func trimmed(_ c: [UInt16], _ range: Range<Int>) -> NSRange {
        var start = range.lowerBound
        var end = range.upperBound
        while start < end, isSpaceOrTab(c[start]) { start += 1 }
        while end > start, isSpaceOrTab(c[end - 1]) { end -= 1 }
        return NSRange(location: start, length: end - start)
    }

    // MARK: Pieces

    private static func calloutHeader(_ c: [UInt16], at start: Int) -> (type: String, end: Int)? {
        guard start + 3 < c.count, c[start] == ascii("["), c[start + 1] == ascii("!") else { return nil }
        var end = start + 2
        while end < c.count, isAlphanumeric(c[end]) || c[end] == ascii("-") || c[end] == ascii("_") { end += 1 }
        guard end > start + 2, end < c.count, c[end] == ascii("]") else { return nil }
        let type = String(decoding: c[(start + 2)..<end], as: UTF16.self).lowercased()
        end += 1
        if end < c.count, c[end] == ascii("+") || c[end] == ascii("-") { end += 1 }
        guard end == c.count || isSpaceOrTab(c[end]) else { return nil }
        return (type, end)
    }

    private static func isThematicBreak(_ c: [UInt16], from start: Int) -> Bool {
        let character = c[start]
        guard character == ascii("-") || character == ascii("*") || character == ascii("_") else { return false }
        var marks = 0
        for unit in c[start...] {
            if unit == character {
                marks += 1
            } else if !isSpaceOrTab(unit) {
                return false
            }
        }
        return marks >= 3
    }

    /// Where an optional closing "#" sequence (preceded by a space) begins, or the trimmed content end.
    private static func closingHashesStart(_ c: [UInt16], contentStart: Int) -> Int {
        var end = c.count
        while end > contentStart, isSpaceOrTab(c[end - 1]) { end -= 1 }
        var hashes = end
        while hashes > contentStart, c[hashes - 1] == ascii("#") { hashes -= 1 }
        if hashes < end, hashes == contentStart || isSpaceOrTab(c[hashes - 1]) {
            end = hashes
            while end > contentStart, isSpaceOrTab(c[end - 1]) { end -= 1 }
        }
        return end
    }

    private static func listItem(_ c: [UInt16], markerStart: Int, indentColumns: Int) -> ListItem? {
        guard markerStart < c.count else { return nil }
        var markerEnd = markerStart
        var number: Int?
        let first = c[markerStart]
        if first == ascii("-") || first == ascii("*") || first == ascii("+") {
            markerEnd = markerStart + 1
        } else {
            let digitsEnd = skip(c, from: markerStart, max: 9, where: isDigit)
            guard digitsEnd > markerStart, digitsEnd < c.count, c[digitsEnd] == ascii(".") || c[digitsEnd] == ascii(")")
            else { return nil }
            number = Int(String(decoding: c[markerStart..<digitsEnd], as: UTF16.self))
            markerEnd = digitsEnd + 1
        }
        guard markerEnd == c.count || isSpaceOrTab(c[markerEnd]) else { return nil }
        let marker = String(decoding: c[markerStart..<markerEnd], as: UTF16.self)
        var contentStart = min(markerEnd + 1, c.count)
        var checked: Bool?
        let box = contentStart
        if box + 2 < c.count, c[box] == ascii("["), c[box + 2] == ascii("]"),
            box + 3 == c.count || isSpaceOrTab(c[box + 3])
        {
            switch c[box + 1] {
            case ascii(" "): checked = false
            case ascii("x"), ascii("X"): checked = true
            default: break
            }
            if checked != nil { contentStart = min(box + 4, c.count) }
        }
        return ListItem(
            indent: indentColumns, marker: marker, number: number, checked: checked, contentStart: contentStart)
    }

    // MARK: Character helpers

    static func ascii(_ scalar: Unicode.Scalar) -> UInt16 { UInt16(scalar.value) }
    static func isSpace(_ unit: UInt16) -> Bool { unit == 0x20 }
    static func isSpaceOrTab(_ unit: UInt16) -> Bool { unit == 0x20 || unit == 0x09 }
    static func isDigit(_ unit: UInt16) -> Bool { (0x30...0x39).contains(unit) }
    static func isAlphanumeric(_ unit: UInt16) -> Bool {
        isDigit(unit) || (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit)
    }

    static func skip(_ c: [UInt16], from start: Int, max: Int = .max, where predicate: (UInt16) -> Bool) -> Int {
        var index = start
        while index < c.count, index - start < max, predicate(c[index]) { index += 1 }
        return index
    }

    static func count(_ c: [UInt16], from start: Int, of unit: UInt16) -> Int {
        skip(c, from: start, where: { $0 == unit }) - start
    }

    private static func columns(_ c: [UInt16], from start: Int, to end: Int) -> Int {
        var column = 0
        for unit in c[start..<end] {
            column = unit == 0x09 ? (column / 4 + 1) * 4 : column + 1
        }
        return column
    }
}
