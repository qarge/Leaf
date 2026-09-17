// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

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
