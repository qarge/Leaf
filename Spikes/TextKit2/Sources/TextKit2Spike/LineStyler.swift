// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit

/// Spike-quality, regex-based styling of one line. The real editor will use MarkdownEngine (ADR-0004);
/// this only has to exercise the same TextKit 2 paths: fonts, colors and hidden syntax markers.
final class LineStyler {
    typealias Attributes = [NSAttributedString.Key: Any]

    static let hiddenFont = NSFont.systemFont(ofSize: 0.01)

    let base: Attributes = [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor]
    private let code: Attributes = [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]
    private let hidden: Attributes = [.font: LineStyler.hiddenFont, .foregroundColor: NSColor.clear]
    private let dimmed: Attributes = [.foregroundColor: NSColor.tertiaryLabelColor]

    private let heading = try! NSRegularExpression(pattern: #"^(#{1,6}) "#)
    private let task = try! NSRegularExpression(pattern: #"^(\s*[-*+] )\[( |x|X)\] "#)
    private let quote = try! NSRegularExpression(pattern: #"^> ?"#)
    private let bold = try! NSRegularExpression(pattern: #"\*\*(?=\S)(.+?)(?<=\S)\*\*"#)
    private let italic = try! NSRegularExpression(pattern: #"(?<![*\w])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![*\w])"#)
    private let inlineCode = try! NSRegularExpression(pattern: #"`([^`]+)`"#)

    private(set) var linesStyled = 0

    /// Calls `apply` with line-relative ranges. The first call always covers the whole line with `base`.
    func style(_ line: String, active: Bool, inCodeBlock: Bool, apply: (NSRange, Attributes) -> Void) {
        linesStyled += 1
        let length = (line as NSString).length
        let whole = NSRange(location: 0, length: length)
        apply(whole, base)
        if inCodeBlock {
            apply(whole, code)
            if line.hasPrefix("```") { apply(whole, dimmed) }
            return
        }
        let marker = active ? dimmed : hidden

        if let match = heading.firstMatch(in: line, range: whole) {
            let sizes: [CGFloat] = [28, 24, 20, 18, 16, 15]
            apply(whole, [.font: NSFont.systemFont(ofSize: sizes[match.range(at: 1).length - 1], weight: .bold)])
            apply(match.range, marker)
        }
        if let match = task.firstMatch(in: line, range: whole) {
            apply(match.range(at: 1), marker)
            // Keep the width of "[ ]" so the layout fragment can draw a checkbox in its place.
            let box = NSRange(location: match.range(at: 1).upperBound, length: 3)
            apply(box, active ? dimmed : [.foregroundColor: NSColor.clear])
            if match.range(at: 2).length == 1, (line as NSString).substring(with: match.range(at: 2)) != " " {
                apply(
                    NSRange(location: match.range.upperBound, length: length - match.range.upperBound),
                    [
                        .foregroundColor: NSColor.secondaryLabelColor,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    ])
            }
        }
        if let match = quote.firstMatch(in: line, range: whole) {
            apply(whole, [.foregroundColor: NSColor.secondaryLabelColor])
            apply(match.range, marker)
        }
        for match in bold.matches(in: line, range: whole) {
            apply(match.range(at: 1), [.font: NSFont.systemFont(ofSize: 15, weight: .bold)])
            apply(NSRange(location: match.range.location, length: 2), marker)
            apply(NSRange(location: match.range.upperBound - 2, length: 2), marker)
        }
        for match in italic.matches(in: line, range: whole) {
            let font = NSFontManager.shared.convert(NSFont.systemFont(ofSize: 15), toHaveTrait: .italicFontMask)
            apply(match.range(at: 1), [.font: font])
            apply(NSRange(location: match.range.location, length: 1), marker)
            apply(NSRange(location: match.range.upperBound - 1, length: 1), marker)
        }
        for match in inlineCode.matches(in: line, range: whole) {
            apply(match.range(at: 1), code.merging([.backgroundColor: NSColor.quaternaryLabelColor]) { $1 })
            apply(NSRange(location: match.range.location, length: 1), marker)
            apply(NSRange(location: match.range.upperBound - 1, length: 1), marker)
        }
    }
}

/// Fenced code block ranges, recomputed with a full scan.
// ponytail: O(document) rescan whenever a line with a backtick is edited; MarkdownEngine is incremental.
struct CodeBlocks {
    private(set) var ranges: [NSRange] = []

    mutating func rescan(_ text: NSString) {
        var found: [NSRange] = []
        var openStart: Int?
        text.enumerateSubstrings(
            in: NSRange(location: 0, length: text.length), options: [.byLines, .substringNotRequired]
        ) { _, line, enclosing, _ in
            guard text.range(of: "```", options: .anchored, range: line).location != NSNotFound else { return }
            if let start = openStart {
                found.append(NSRange(location: start, length: enclosing.upperBound - start))
                openStart = nil
            } else {
                openStart = line.location
            }
        }
        ranges = found
    }

    /// Keeps block positions right after an edit of `delta` characters at `location`, without rescanning.
    mutating func shift(after location: Int, by delta: Int) {
        guard delta != 0 else { return }
        ranges = ranges.map { range in
            if range.location > location { return NSRange(location: range.location + delta, length: range.length) }
            if NSMaxRange(range) > location {
                return NSRange(location: range.location, length: max(0, range.length + delta))
            }
            return range
        }
    }

    func contains(_ location: Int) -> Bool {
        var low = 0
        var high = ranges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            if NSLocationInRange(location, ranges[mid]) { return true }
            if location < ranges[mid].location { high = mid - 1 } else { low = mid + 1 }
        }
        return false
    }
}
