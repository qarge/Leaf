// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// A heading of the note, for the outline panel.
public struct Heading: Hashable, Sendable {
    public let level: Int
    /// The heading text without its `#` markers and inline emphasis characters.
    public let title: String
    /// Where the heading's line starts, as a UTF-16 offset in the document.
    public let location: Int
}

extension MarkdownDocument {
    /// The headings of the text, in order.
    public var headings: [Heading] {
        let text = string as NSString
        return (0..<lineCount).compactMap { index in
            let line = line(at: index)
            guard case .heading(let level) = line.info.block else { return nil }
            var title = Substring(text.substring(with: line.range))
            title = title.drop { $0 == ">" || $0 == " " || $0 == "\t" }.drop { $0 == "#" }
            title = title.drop(while: \.isWhitespace)
            while title.last == "#" || title.last?.isWhitespace == true { title = title.dropLast() }
            let clean = title.filter { !"*`~=".contains($0) }
            return Heading(level: level, title: clean.isEmpty ? "…" : clean, location: line.range.location)
        }
    }
}

/// How long a text is: words, characters and minutes to read it.
public struct TextStats: Equatable, Sendable {
    public let words: Int
    /// Characters as people see them (emoji count once), line breaks left out.
    public let characters: Int

    /// At about 220 words a minute, never less than a minute once there is a word.
    public var readingMinutes: Int { words == 0 ? 0 : max(1, Int((Double(words) / 220).rounded())) }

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
