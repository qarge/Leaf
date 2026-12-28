// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The text of a note file: an optional frontmatter block followed by the Markdown body.
///
/// The frontmatter is kept verbatim. Only flat `key: value` lines are read or changed, so every
/// other byte of the file — nested YAML, comments, CRLF line endings, a BOM — survives a round trip.
public struct NoteText: Sendable, Equatable {
    /// The frontmatter block including both `---` fences and the line break after the closing one, or an empty string
    /// when the file has none. The BOM a file begins with is part of it, also alone: the body never holds it.
    public private(set) var frontmatter: String
    /// The Markdown after the frontmatter.
    public var body: String

    /// A text without frontmatter.
    public init(body: String) {
        frontmatter = ""
        self.body = body
    }

    /// Splits a file's text into its frontmatter and its body.
    public init(parsing text: String) {
        let scalars = text.unicodeScalars
        let lines = scalars.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > 1, Self.isFence(lines[0], allowsBOM: true),
            let closingIndex = lines.indices.dropFirst().first(where: { Self.isFence(lines[$0], allowsBOM: false) }),
            Self.holdsKeyValuePairs(lines[1..<closingIndex])
        else {
            frontmatter = scalars.first == Self.byteOrderMark ? String(Self.byteOrderMark) : ""
            body = String(scalars.dropFirst(frontmatter.unicodeScalars.count))
            return
        }
        var split = lines[closingIndex].endIndex
        if split < scalars.endIndex { split = scalars.index(after: split) }  // include the "\n"
        frontmatter = String(scalars[..<split])
        body = String(scalars[split...])
    }

    // MARK: The text and its keys

    /// The mark some programs begin a UTF-8 file with.
    private static let byteOrderMark: Unicode.Scalar = "\u{FEFF}"

    /// Whether there are fences, not nothing or a BOM alone.
    private var hasBlock: Bool { frontmatter.unicodeScalars.contains { $0 != Self.byteOrderMark } }

    /// The full file contents.
    public var text: String {
        // Compare scalars: "\r\n" is a single Character, so `hasSuffix("\n")` would miss it.
        if hasBlock, !body.isEmpty, frontmatter.unicodeScalars.last != "\n" {
            return frontmatter + "\n" + body
        }
        return frontmatter + body
    }

    /// Reads or writes a flat `key: value` frontmatter line. Setting `nil` removes the line.
    /// Values must be single-line plain scalars (identifiers, dates, words). Any value read from a note can be written:
    /// only `\n` ends a line here, and a file may hold any other character that ends one elsewhere.
    public subscript(key: String) -> String? {
        get {
            for line in innerLines {
                if let pair = Self.keyValue(line), pair.key.utf8.elementsEqual(key.utf8) { return pair.value }
            }
            return nil
        }
        set {
            precondition(newValue?.unicodeScalars.contains("\n") != true, "frontmatter values are single-line")
            // An empty value is written `key:`, with no space left at the line's end.
            func line(_ value: String) -> String { value.isEmpty ? "\(key):" : "\(key): \(value)" }
            guard hasBlock else {
                guard let newValue else { return }
                frontmatter += "---\n\(line(newValue))\n---\n"
                return
            }
            var lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(
                String.init)
            guard let closing = lines.indices.dropFirst().first(where: { Self.isFence(lines[$0].unicodeScalars[...]) })
            else { return }
            let existing = (1..<closing).first { Self.keyValue(lines[$0])?.key.utf8.elementsEqual(key.utf8) == true }
            let lineEnding = lines[0].unicodeScalars.last == "\r" ? "\r" : ""
            switch (existing, newValue) {
            case (let index?, let value?): lines[index] = line(value) + lineEnding
            case (let index?, nil): lines.remove(at: index)
            case (nil, let value?): lines.insert(line(value) + lineEnding, at: closing)
            case (nil, nil): return
            }
            frontmatter = lines.joined(separator: "\n")
        }
    }

    /// True when the body is only whitespace and every frontmatter line is blank or one of `keys`.
    /// Such a note holds nothing a person wrote, so it can be deleted without losing anything.
    func isBlank(allowingKeys keys: Set<String>) -> Bool {
        body.allSatisfy(\.isWhitespace)
            && innerLines.allSatisfy { line in
                line.allSatisfy(\.isWhitespace) || Self.keyValue(line).map { keys.contains($0.key) } == true
            }
    }

    // MARK: Lines

    /// A blank line or a `#` comment: it belongs to no key.
    static func isSkippable(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace) || line.first?.isJust("#") == true
    }

    /// An indented or `- ` line, which belongs to the key line above it.
    static func isContinuation(_ line: String) -> Bool {
        guard let first = line.first else { return false }
        return first.isWhitespace || first.isJust("-") && line.dropFirst().first?.isJust(" ") != false
    }

    /// The key of a `key: value`, `key:` or `"quoted key": value` line (a line without its line break), else nil:
    /// YAML's rule, so `a:b` is text and a `#` line a comment. The one rule every reader of a key uses.
    static func keyName(of line: String) -> String? { keyAndValue(of: line)?.key }

    /// The frontmatter's lines between its fences.
    var innerLines: [String] {
        guard !frontmatter.isEmpty else { return [] }
        let lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.dropFirst().prefix { !Self.isFence($0) }.map(String.init)
    }

    /// The frontmatter made of `lines` (each with its own line break) between the fences, or none without lines.
    mutating func setFrontmatterLines(_ lines: [String], opening: String, closing: String) {
        frontmatter = lines.isEmpty ? "" : opening + lines.joined() + closing
    }

    /// The first and closing fence lines with their line breaks (the first with its BOM), or nil without frontmatter.
    var fences: (opening: String, closing: String)? {
        guard !frontmatter.isEmpty else { return nil }
        let lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
        guard let closing = lines.indices.dropFirst().first(where: { Self.isFence(lines[$0]) }) else { return nil }
        return (String(lines[0]) + "\n", String(lines[closing]) + (closing < lines.count - 1 ? "\n" : ""))
    }

    /// Whether the lines between the fences are frontmatter: `key: value` lines (the colon followed by a space or
    /// the end of the line), with indented or `- ` lines under a key, `#` comments and blank lines. Anything else —
    /// a sentence, a link — means the fences were Markdown rules around text (audit DS-9).
    private static func holdsKeyValuePairs(_ lines: ArraySlice<Substring.UnicodeScalarView>) -> Bool {
        var isUnderKey = false
        for scalars in lines {
            var line = String(scalars)
            if scalars.last == "\r" { line.removeLast() }
            if isSkippable(line) { continue }
            if keyName(of: line) != nil {
                isUnderKey = true
            } else if !(isUnderKey && isContinuation(line)) {
                return false
            }
        }
        return true
    }

    /// The key and what follows its colon.
    private static func keyAndValue(of line: String) -> (key: String, value: Substring)? {
        var rest = Substring(line)
        let name: Substring
        if let quote = rest.first, quote.isJust("\"") || quote.isJust("'") {
            guard let close = rest.dropFirst().firstIndex(where: { $0.utf8.elementsEqual(quote.utf8) }) else {
                return nil
            }
            name = rest[rest.index(after: rest.startIndex)..<close]
            rest = rest[rest.index(after: close)...]
            guard rest.first?.isJust(":") == true else { return nil }
        } else {
            guard let first = rest.first, !first.isWhitespace, !first.isJust("-"), !first.isJust("#"),
                let colon = rest.firstIndex(where: { $0.isJust(":") }), !rest[..<colon].contains(where: \.isWhitespace)
            else { return nil }
            name = rest[..<colon]
            rest = rest[colon...]
        }
        let afterColon = rest.dropFirst()
        return afterColon.isEmpty || afterColon.first?.isWhitespace == true ? (String(name), afterColon) : nil
    }

    private static func isFence(_ line: Substring.UnicodeScalarView, allowsBOM: Bool = false) -> Bool {
        var line = line
        if allowsBOM, line.first == byteOrderMark { line.removeFirst() }
        if line.last == "\r" { line.removeLast() }
        return line.elementsEqual("---".unicodeScalars)
    }

    /// A key line (`keyName`) of the frontmatter, its line break kept, with its value trimmed and unquoted.
    private static func keyValue(_ line: String) -> (key: String, value: String)? {
        guard let (key, rest) = keyAndValue(of: line.unicodeScalars.last == "\r" ? String(line.dropLast()) : line)
        else {
            return nil
        }
        let value = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 2, let quote = value.first, quote.isJust("\"") || quote.isJust("'"),
            value.last?.utf8.elementsEqual(quote.utf8) == true
        else { return (key, value) }
        return (key, String(value.dropFirst().dropLast()))
    }
}

extension Character {
    /// Whether this is `ascii` and nothing more, as `#` is and `#️⃣` is not. By bytes: `==` puts a letter's accents in
    /// order first, and a line with 64 kB of them held up a save for seconds.
    fileprivate func isJust(_ ascii: Unicode.Scalar) -> Bool { unicodeScalars.elementsEqual([ascii]) }
}
