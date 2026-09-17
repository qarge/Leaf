// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// Finding text inside one note: every occurrence, ignoring case and accents, so "cafe" finds "Café".
public enum FindMatches {
    static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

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
}
