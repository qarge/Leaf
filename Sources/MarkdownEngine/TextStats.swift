// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// How long a text is: words, characters and minutes to read it.
public struct TextStats: Equatable, Sendable {
    /// How many words are read in a minute.
    private static let wordsPerMinute = 220.0

    /// Words as the system counts them.
    public let words: Int
    /// Characters as people see them (emoji count once), line breaks left out.
    public let characters: Int

    /// At `wordsPerMinute`, never less than a minute once there is a word.
    public var readingMinutes: Int { words == 0 ? 0 : max(1, Int((Double(words) / Self.wordsPerMinute).rounded())) }

    /// Counts `text`.
    public init(_ text: String) {
        var words = 0
        let string = text as NSString
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length), options: [.byWords, .substringNotRequired]
        ) { _, _, _, _ in words += 1 }
        self.words = words
        characters = text.reduce(0) { $1.isNewline ? $0 : $0 + 1 }
    }
}
