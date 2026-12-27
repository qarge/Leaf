// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A heading of the note, for the outline panel.
public struct Heading: Hashable, Sendable {
    /// 1 to 6.
    public let level: Int
    /// The heading's text as the note shows it, without its markup; "…" when nothing is left.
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
            let title = NSMutableString(string: text.substring(with: line.range))
            let markup: [SpanKind] = [.syntax, .quoteMarker]
            for span in spans(inLineAt: index).reversed() where markup.contains(span.kind) {
                title.deleteCharacters(in: span.range)
            }
            let shown = title.trimmingCharacters(in: .whitespaces)
            return Heading(level: level, title: shown.isEmpty ? "…" : shown, location: line.range.location)
        }
    }
}
