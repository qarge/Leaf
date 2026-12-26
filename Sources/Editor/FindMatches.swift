// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Finding text inside one note: every occurrence, ignoring case and accents, so "cafe" finds "Café".
/// A query can also be a regular expression, and then `$1` in a replacement stands for a captured group.
public enum FindMatches {
    /// The compiled query, kept so replacements can use the same expression.
    public struct Pattern: Sendable {
        /// The query as typed.
        public let query: String
        /// The query compiled; nil for plain text and for an expression that does not compile (`isBroken`).
        public let regularExpression: NSRegularExpression?
        /// Whether the query was meant as a regular expression but could not be understood.
        public let isBroken: Bool
        /// Nothing is searched for.
        public var isEmpty: Bool { query.isEmpty }

        /// A pattern that finds nothing when a regular expression does not compile.
        public init(_ query: String, isRegularExpression: Bool) {
            self.query = query
            let isExpression = isRegularExpression && !query.isEmpty
            // One that does not compile is shown as such (`isBroken`).
            let compiled = try? NSRegularExpression(pattern: query, options: .caseInsensitive)
            regularExpression = isExpression ? compiled : nil
            isBroken = isExpression && regularExpression == nil
        }

        /// Every match in `text`, in order; an expression's empty matches (from `a*`, `^`) are left out.
        public func ranges(in text: String) -> [NSRange] {
            guard !isBroken else { return [] }
            guard let regularExpression else { return FindMatches.ranges(of: query, in: text) }
            let text = text as NSString
            return
                regularExpression
                .matches(in: text as String, range: NSRange(location: 0, length: text.length))
                .map(\.range)
                .filter { $0.length > 0 }
        }

        /// What `replacement` becomes for the match at `range`: the text itself, or the template filled in.
        public func replacement(_ replacement: String, for range: NSRange, in text: String) -> String {
            guard let regularExpression else { return replacement }
            // Found again in the whole text, as Replace All finds it: searched for in its own range alone, it could
            // fill other groups (`(?=…)`, `\b`, `a++` look past its end).
            let whole = NSRange(location: 0, length: (text as NSString).length)
            guard let match = regularExpression.matches(in: text, range: whole).first(where: { $0.range == range })
            else { return replacement }
            return regularExpression.replacementString(for: match, in: text, offset: 0, template: replacement)
        }

        /// The whole text with every match replaced.
        public func replacingAll(_ replacement: String, in text: String) -> String {
            let result = NSMutableString(string: text)
            if let regularExpression {
                // The same matches Find counts: empty ones are skipped, as in `ranges(in:)`.
                let matches = regularExpression.matches(
                    in: text, range: NSRange(location: 0, length: (text as NSString).length))
                for match in matches.reversed() where match.range.length > 0 {
                    let filled = regularExpression.replacementString(
                        for: match, in: text, offset: 0, template: replacement)
                    result.replaceCharacters(in: match.range, with: filled)
                }
            } else {
                for range in ranges(in: text).reversed() { result.replaceCharacters(in: range, with: replacement) }
            }
            return result as String
        }
    }

    /// How plain text is compared.
    static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    // MARK: Finding

    /// Every place `query` occurs in `text`, in order. An empty query matches nothing.
    public static func ranges(of query: String, in text: String) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let text = text as NSString
        var ranges: [NSRange] = []
        var searched = NSRange(location: 0, length: text.length)
        while searched.length > 0 {
            let found = text.range(of: query, options: options, range: searched)
            guard found.location != NSNotFound, found.length > 0 else { break }
            ranges.append(found)
            let next = NSMaxRange(found)
            searched = NSRange(location: next, length: text.length - next)
        }
        return ranges
    }

    /// The first place any word of `query` appears in `text`, for opening a note on a search hit.
    public static func first(of query: String, in text: String) -> NSRange? {
        query.split(whereSeparator: \.isWhitespace)
            .compactMap { ranges(of: String($0), in: text).first }
            .min { $0.location < $1.location }
    }

    /// The first line of `text` that reads exactly `line`, without its line break: a reminder's checklist item.
    public static func line(_ line: String, in text: String) -> NSRange? {
        let text = text as NSString
        var found: NSRange?
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byLines) {
            substring, range, _, stop in
            if substring == line {
                found = range
                stop.pointee = true
            }
        }
        return found
    }

    // MARK: Stepping through the matches

    /// The match to show first: the one at or after `caret`, wrapping around to the first.
    public static func index(nearest caret: Int, in ranges: [NSRange]) -> Int? {
        guard !ranges.isEmpty else { return nil }
        return ranges.firstIndex { $0.location >= caret } ?? 0
    }

    /// Steps `index` by `step`, wrapping around both ends.
    public static func index(_ index: Int, steppedBy step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return ((index + step) % count + count) % count
    }

    // MARK: What is drawn again

    /// The indices of the sorted, non-overlapping `matches` that overlap `range`, found by binary search, so a
    /// paragraph laid out while a one-letter query has thousands of matches costs a few steps (audit CP-8).
    static func indices(overlapping range: NSRange, in matches: [NSRange]) -> Range<Int> {
        var low = 0
        var high = matches.count
        while low < high {  // the first match that ends after the range starts
            let middle = (low + high) / 2
            if NSMaxRange(matches[middle]) <= range.location { low = middle + 1 } else { high = middle }
        }
        var end = low
        while end < matches.count, matches[end].location < NSMaxRange(range) { end += 1 }
        return low..<end
    }

    /// The ranges to redraw after an edit, in the edited text: matches that appeared, and the places of those that
    /// went away or that the edit touched. A match that only moved with the text keeps its look, so a keystroke
    /// with the find bar open does not redraw the whole note (review RV-4).
    static func changedRanges(old: [NSRange], new: [NSRange], replaced: NSRange, delta: Int) -> [NSRange] {
        let newSet = Set(new)
        var moved: Set<NSRange> = []
        var changed: [NSRange] = []
        for range in old {
            if NSMaxRange(range) <= replaced.location {  // before the edit
                moved.insert(range)
                if !newSet.contains(range) { changed.append(range) }
            } else if range.location >= NSMaxRange(replaced) {  // after it: shifted
                let shifted = NSRange(location: range.location + delta, length: range.length)
                moved.insert(shifted)
                if !newSet.contains(shifted) { changed.append(shifted) }
            } else {  // touched by the edit: redraw where its text is now
                changed.append(
                    NSRange(location: min(range.location, replaced.location), length: max(0, range.length + delta)))
            }
        }
        changed += new.filter { !moved.contains($0) }
        return Array(Set(changed)).sorted { $0.location < $1.location }
    }
}
