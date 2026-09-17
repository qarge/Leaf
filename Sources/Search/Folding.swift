// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// Text prepared for matching: case, diacritics and width are ignored, so "Ёлка" matches "елка" and "cafe" matches
/// "Café". "й" stays itself: in Russian it is a letter of its own, not "и" with a mark.
enum Folding {
    static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    static func fold(_ text: String) -> String {
        text.lowercased()
            .split(separator: "й", omittingEmptySubsequences: false)
            .map { $0.folding(options: options, locale: nil) }
            .joined(separator: "й")
    }

    /// The folded characters of `text`, each with the UTF-16 range of the character it came from.
    static func characters(of text: String) -> [(character: Character, source: Range<Int>)] {
        var result: [(Character, Range<Int>)] = []
        var offset = 0
        for character in text {
            let source = offset..<offset + character.utf16.count
            if character.isASCII {
                result.append((Character(character.lowercased()), source))
            } else {
                for folded in fold(String(character)) { result.append((folded, source)) }
            }
            offset = source.upperBound
        }
        return result
    }
}

/// Matches a query against a note title the way quick switchers do.
enum FuzzyMatch {
    /// A score (higher is better) and the matched UTF-16 ranges of `title`, or nil when the title does not match.
    /// The folded `query` matches as one piece, best at the start of a word; failing that, its characters
    /// (spaces left out) must appear in order.
    // ponytail: greedy leftmost for scattered matches, not the best-scoring alignment; enough for titles.
    static func match(_ query: String, in title: String) -> (score: Int, ranges: [Range<Int>])? {
        let characters = Folding.characters(of: title)
        let folded = characters.map(\.character)
        let whole = Array(query)
        guard !whole.isEmpty else { return nil }

        var positions: [Int]
        var score: Int
        let starts = folded.indices.filter { folded[$0...].starts(with: whole) }
        if let start = starts.first(where: { isWordStart($0, in: folded) }) ?? starts.first {
            positions = Array(start..<start + whole.count)
            score = 1000 + (isWordStart(start, in: folded) ? 500 : 0) - start
        } else {
            positions = []
            score = 0
            var next = 0
            for character in whole where !character.isWhitespace {
                guard let index = folded[next...].firstIndex(of: character) else { return nil }
                score += (index == next && !positions.isEmpty ? 5 : 0) + (isWordStart(index, in: folded) ? 10 : 0)
                positions.append(index)
                next = index + 1
            }
        }

        var ranges: [Range<Int>] = []
        for source in positions.map({ characters[$0].source }) {
            if let last = ranges.last, last.upperBound >= source.lowerBound {
                ranges[ranges.count - 1] = last.lowerBound..<max(last.upperBound, source.upperBound)
            } else {
                ranges.append(source)
            }
        }
        return (score, ranges)
    }

    private static func isWordStart(_ index: Int, in characters: [Character]) -> Bool {
        index == 0 || !(characters[index - 1].isLetter || characters[index - 1].isNumber)
    }
}
