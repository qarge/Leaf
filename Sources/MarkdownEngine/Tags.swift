// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// The shape of a `#tag`. The inline parser and the editor's suggestions follow the same rule.
public enum TagSyntax {
    /// What a tag name may be made of: anything but whitespace, punctuation and symbols, plus `_`, `-` and `/`,
    /// so Cyrillic works as well as ASCII.
    public static func isNameCharacter(_ unit: UInt16) -> Bool {
        if unit == 0x5F || unit == 0x2D || unit == 0x2F { return true }  // _ - /
        guard let scalar = Unicode.Scalar(unit) else { return true }  // half of a surrogate pair: part of the name
        return !CharacterSet.whitespacesAndNewlines.contains(scalar)
            && !CharacterSet.punctuationCharacters.contains(scalar)
            && !CharacterSet.symbols.contains(scalar)
    }
}

extension MarkdownDocument {
    /// Every `#tag` in the text, first appearance first, without repeats.
    public var tags: [String] {
        var seen: Set<String> = []
        var found: [String] = []
        for index in 0..<lineCount {
            for span in spans(inLineAt: index) {
                guard case .tag(let name) = span.kind, seen.insert(name.lowercased()).inserted else { continue }
                found.append(name)
            }
        }
        return found
    }
}
