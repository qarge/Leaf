// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A heading of the note, for the outline panel.
public struct Heading: Hashable, Sendable {
    /// 1 to 6.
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
            title = title.drop { "> \t".contains($0) }.drop { $0 == "#" }
            title = title.drop(while: \.isWhitespace)
            while title.last == "#" || title.last?.isWhitespace == true { title = title.dropLast() }
            let clean = title.filter { !"*`~=".contains($0) }
            return Heading(level: level, title: clean.isEmpty ? "…" : clean, location: line.range.location)
        }
    }
}
