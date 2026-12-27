// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// An incrementally parsed Markdown text. Mirror every edit of the editor's text with `replaceCharacters`,
/// then read line facts and spans. All positions are UTF-16 offsets, like `NSString` and `NSTextStorage`.
///
/// Lines end at `\n`, `\r\n`, `\r` or U+2029 (the same paragraph separators TextKit uses). A text ending
/// with a separator has one more, empty, line.
public final class MarkdownDocument {
    /// One line and its block-level facts.
    public struct Line: Hashable, Sendable {
        /// Its place in the document, counting from 0.
        public let index: Int
        /// The line's text, without its separator, in document coordinates.
        public let range: NSRange
        /// Length of the separator after the line: 0 (last line), 1 or 2 (`\r\n`).
        public let separatorLength: Int
        /// What the line is.
        public let info: LineInfo
    }

    /// A line as it is kept between edits.
    private struct Record {
        /// Where the line starts in the document.
        var start: Int
        /// Without its separator.
        var length: Int
        /// As `Line.separatorLength`.
        var separatorLength: Int
        /// Its block-level parse.
        var parsed: ParsedLine
        /// Every span of the line, found when they are first asked for.
        var spans: [Span]?
    }

    /// U+2029, which ends a line as a line feed does.
    private static let paragraphSeparator: UInt16 = 0x2029

    private let text: NSMutableString
    private var records: [Record] = []

    /// Parses the block structure of `string`; the spans of a line wait until they are asked for.
    public init(_ string: String) {
        text = NSMutableString(string: string)
        records = parse(splitLines(in: 0..<text.length), state: BlockState())
    }

    // MARK: The text and its lines

    /// The whole text.
    public var string: String { text as String }
    /// Its length in UTF-16 units.
    public var length: Int { text.length }
    /// How many lines it has: at least one.
    public var lineCount: Int { records.count }

    /// The line at `index`.
    public func line(at index: Int) -> Line {
        let record = records[index]
        return Line(
            index: index, range: NSRange(location: record.start, length: record.length),
            separatorLength: record.separatorLength, info: record.parsed.info)
    }

    /// The line containing `location`; a location on a separator belongs to the line it ends,
    /// and the end of the text belongs to the last line.
    public func lineIndex(containing location: Int) -> Int {
        precondition((0...text.length).contains(location), "location \(location) outside 0...\(text.length)")
        var low = 0
        var high = records.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if records[middle].start <= location { low = middle } else { high = middle - 1 }
        }
        return low
    }

    // MARK: Spans

    /// Block and inline spans of a line, sorted by location, with ranges relative to the line start.
    public func spans(inLineAt index: Int) -> [Span] {
        if let cached = records[index].spans { return cached }
        let record = records[index]
        var spans = record.parsed.spans
        if let inline = record.parsed.inlineRange, !inline.isEmpty {
            let characters = characters(of: record)
            let inlineSpans = InlineParser.parse(characters, range: inline, isTableRow: record.parsed.info.isTable)
            spans += inlineSpans
            // A reminder counts only in an unticked checklist item (ADR-0017).
            if record.parsed.spans.contains(where: \.kind.isUntickedTask),
                let reminder = ReminderSyntax.first(
                    in: characters, range: inline,
                    avoiding: inlineSpans.filter { $0.kind == .code }.map(\.range).sorted { $0.location < $1.location })
            {
                spans.append(Span(.reminder(reminder.time), reminder.range))
            }
        }
        // Stable order: by location, longer first, then block spans before inline ones as produced.
        spans = spans.enumerated()
            .sorted {
                ($0.element.range.location, -$0.element.range.length, $0.offset) < (
                    $1.element.range.location, -$1.element.range.length, $1.offset
                )
            }
            .map(\.element)
        records[index].spans = spans
        return spans
    }

    // MARK: Editing

    /// Applies an edit and re-parses what it affects: the edited lines, one line on each side (a separator can
    /// be split or joined), and following lines while the block state they start with differs from before
    /// (e.g. after typing a code fence). Returns the indices of those lines in the new text; lines outside
    /// this range kept their block structure.
    @discardableResult
    public func replaceCharacters(in range: NSRange, with replacement: String) -> Range<Int> {
        precondition(range.location >= 0 && NSMaxRange(range) <= text.length, "edit \(range) outside the text")
        let first = max(0, lineIndex(containing: range.location) - 1)
        var last = min(records.count - 1, lineIndex(containing: NSMaxRange(range)) + 1)
        let windowStart = records[first].start
        let oldWindowEnd = records[last].start + records[last].length + records[last].separatorLength
        if oldWindowEnd == text.length { last = records.count - 1 }  // splitting re-creates the empty last line
        let oldStateAfterWindow = records[last].parsed.stateAfter

        text.replaceCharacters(in: range, with: replacement)
        let delta = (replacement as NSString).length - range.length

        let entryState = first > 0 ? records[first - 1].parsed.stateAfter : BlockState()
        var newRecords = parse(splitLines(in: windowStart..<(oldWindowEnd + delta)), state: entryState)
        if newRecords.isEmpty {  // only possible when the whole text became empty
            newRecords = parse([(windowStart, 0, 0)], state: entryState)
        }
        records.replaceSubrange(first...last, with: newRecords)

        // ponytail: shifting every later line start is O(lines) per edit (~1 ms at 1M lines); use a tree if it shows.
        var index = first + newRecords.count
        for later in index..<records.count { records[later].start += delta }

        var state = records[index - 1].parsed.stateAfter
        var previousOldState = oldStateAfterWindow
        while index < records.count, state != previousOldState {
            previousOldState = records[index].parsed.stateAfter
            records[index].parsed = BlockParser.parse(
                characters(of: records[index]), state: state,
                nextLine: { [self] in lineBelow(records[index]) })
            records[index].spans = nil
            state = records[index].parsed.stateAfter
            index += 1
        }
        return first..<index
    }

    // MARK: Reading and splitting the text

    /// The characters of the line after `record`, for the one-line lookahead a table header needs. It reads the
    /// text directly, so it is right even while the records around an edit are being rebuilt.
    private func lineBelow(_ record: Record) -> [UInt16]? {
        let start = record.start + record.length + record.separatorLength
        guard record.separatorLength > 0, start <= text.length else { return nil }
        var end = start
        while end < text.length {
            let unit = text.character(at: end)
            if unit == ascii("\n") || unit == ascii("\r") || unit == Self.paragraphSeparator { break }
            end += 1
        }
        return characters(in: NSRange(location: start, length: end - start))
    }

    private func characters(of record: Record) -> [UInt16] {
        characters(in: NSRange(location: record.start, length: record.length))
    }

    private func characters(in range: NSRange) -> [UInt16] {
        var buffer = [UInt16](repeating: 0, count: range.length)
        buffer.withUnsafeMutableBufferPointer { pointer in
            if let base = pointer.baseAddress { text.getCharacters(base, range: range) }
        }
        return buffer
    }

    /// Splits `window` (which starts at a line start and ends after a separator or at the end of the text).
    private func splitLines(in window: Range<Int>) -> [(start: Int, length: Int, separator: Int)] {
        var lines: [(start: Int, length: Int, separator: Int)] = []
        var lineStart = window.lowerBound
        var i = window.lowerBound
        while i < window.upperBound {
            let unit = text.character(at: i)
            var separator = 0
            if unit == ascii("\n") || unit == Self.paragraphSeparator {
                separator = 1
            } else if unit == ascii("\r") {
                separator = i + 1 < text.length && text.character(at: i + 1) == ascii("\n") ? 2 : 1
            }
            if separator > 0 {
                lines.append((lineStart, i - lineStart, separator))
                i += separator
                lineStart = i
            } else {
                i += 1
            }
        }
        if window.upperBound == text.length {
            lines.append((lineStart, window.upperBound - lineStart, 0))
        }
        return lines
    }

    private func parse(_ lines: [(start: Int, length: Int, separator: Int)], state: BlockState) -> [Record] {
        var state = state
        return lines.map { line in
            var record = Record(
                start: line.start, length: line.length, separatorLength: line.separator,
                parsed: ParsedLine(
                    info: LineInfo(block: .blank, quoteDepth: 0), spans: [], inlineRange: nil, stateAfter: state))
            record.parsed = BlockParser.parse(
                characters(of: record), state: state, nextLine: { [self] in lineBelow(record) })
            state = record.parsed.stateAfter
            return record
        }
    }
}
