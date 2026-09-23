// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The shape of a `#tag`. The inline parser and the editor's suggestions follow the same rule.
public enum TagSyntax {
    /// What a tag name may be made of: anything but whitespace, punctuation and symbols, plus `_`, `-` and `/`,
    /// so Cyrillic works as well as ASCII.
    public static func isNameCharacter(_ unit: UInt16) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return true }  // an unpaired surrogate half: kept as before
        return isName(scalar)
    }

    /// Whether the UTF-16 unit at `index` is part of a tag name. A surrogate half is judged by the whole character
    /// it belongs to, so an emoji outside the Basic Multilingual Plane ends a tag as ✅ does (audit ED-11).
    public static func isNameCharacter(at index: Int, count: Int, unit: (Int) -> UInt16) -> Bool {
        let current = unit(index)
        if UTF16.isLeadSurrogate(current), index + 1 < count, UTF16.isTrailSurrogate(unit(index + 1)) {
            return isName(pair(current, unit(index + 1)))
        }
        if UTF16.isTrailSurrogate(current), index > 0, UTF16.isLeadSurrogate(unit(index - 1)) {
            return isName(pair(unit(index - 1), current))
        }
        return isNameCharacter(current)
    }

    private static func pair(_ lead: UInt16, _ trail: UInt16) -> Unicode.Scalar {
        Unicode.Scalar(0x10000 + ((UInt32(lead) - 0xD800) << 10) + (UInt32(trail) - 0xDC00)) ?? "?"
    }

    private static func isName(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "_" || scalar == "-" || scalar == "/" { return true }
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
