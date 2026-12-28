// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// How a link's scheme is read and which schemes are safe. The editor's ⌘-click (`LinkPolicy`) and the HTML export
/// follow the same rule, so they never disagree about a link (audit SEC-1, ED-2).
public enum LinkScheme {
    /// Schemes safe anywhere: the editor opens them without asking and an export keeps them.
    public static let safe: Set<String> = ["http", "https", "mailto"]

    /// The scheme as written, lowercased: a letter, then letters, digits, `+`, `-` or `.`, up to the first colon.
    /// `nil` when there is none: a relative path, an anchor, `a/b:c`. A colon counts whatever follows it: with a
    /// combining mark it is one `Character` to Swift, and still ends the scheme in a browser.
    public static func of(_ text: String) -> String? {
        guard let colon = text.unicodeScalars.firstIndex(of: ":") else { return nil }
        let candidate = String(text.unicodeScalars[..<colon])
        guard let first = candidate.first, first.isASCII, first.isLetter,
            candidate.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) })
        else { return nil }
        return candidate.lowercased()
    }

    /// A link's destination without the backslashes that escape the punctuation after them: `Foo_\(bar\)` leads to
    /// `Foo_(bar)`. The parser gives a destination as written; read its scheme only after this.
    public static func unescaped(_ destination: String) -> String {
        guard destination.utf8.contains(UInt8(ascii: "\\")) else { return destination }
        let c = Array(destination.utf16)
        var units: [UInt16] = []
        units.reserveCapacity(c.count)
        var i = 0
        while i < c.count {
            if c[i] == ascii("\\"), i + 1 < c.count, InlineParser.isASCIIPunctuation(c[i + 1]) { i += 1 }
            units.append(c[i])
            i += 1
        }
        return String(decoding: units, as: UTF16.self)
    }
}
