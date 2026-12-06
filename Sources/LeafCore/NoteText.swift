// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The text of a note file: an optional frontmatter block followed by the Markdown body.
///
/// The frontmatter is kept verbatim. Only flat `key: value` lines are read or changed, so every
/// other byte of the file — nested YAML, comments, CRLF line endings, a BOM — survives a round trip.
public struct NoteText: Sendable, Equatable {
    /// The frontmatter block including both `---` fences and the line break after the closing one,
    /// or an empty string when the file has none.
    public private(set) var frontmatter: String
    public var body: String

    public init(body: String) {
        frontmatter = ""
        self.body = body
    }

    public init(parsing text: String) {
        let scalars = text.unicodeScalars
        let lines = scalars.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count > 1, Self.isFence(lines[0], allowBOM: true),
            let closingIndex = lines.indices.dropFirst().first(where: { Self.isFence(lines[$0], allowBOM: false) }),
            Self.holdsKeyValuePairs(lines[1..<closingIndex])
        else {
            frontmatter = ""
            body = text
            return
        }
        var split = lines[closingIndex].endIndex
        if split < scalars.endIndex { split = scalars.index(after: split) }  // include the "\n"
        frontmatter = String(scalars[..<split])
        body = String(scalars[split...])
    }

    /// The full file contents.
    public var text: String {
        // Compare scalars: "\r\n" is a single Character, so `hasSuffix("\n")` would miss it.
        if !frontmatter.isEmpty, !body.isEmpty, frontmatter.unicodeScalars.last != "\n" {
            return frontmatter + "\n" + body
        }
        return frontmatter + body
    }

    /// Reads or writes a flat `key: value` frontmatter line. Setting `nil` removes the line.
    /// Values must be single-line plain scalars (identifiers, dates, words).
    public subscript(key: String) -> String? {
        get {
            for line in innerLines {
                if let pair = Self.keyValue(line), pair.key == key { return pair.value }
            }
            return nil
        }
        set {
            precondition(
                newValue.map { !$0.contains(where: \.isNewline) } ?? true, "frontmatter values are single-line")
            if frontmatter.isEmpty {
                guard let newValue else { return }
                frontmatter = "---\n\(key): \(newValue)\n---\n"
                return
            }
            var lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(
                String.init)
            guard let closing = lines.indices.dropFirst().first(where: { Self.isFence(lines[$0].unicodeScalars[...]) })
            else { return }
            let existing = (1..<closing).first { Self.keyValue(lines[$0])?.key == key }
            let cr = lines[0].hasSuffix("\r") ? "\r" : ""
            switch (existing, newValue) {
            case (let index?, let value?): lines[index] = "\(key): \(value)\(cr)"
            case (let index?, nil): lines.remove(at: index)
            case (nil, let value?): lines.insert("\(key): \(value)\(cr)", at: closing)
            case (nil, nil): return
            }
            frontmatter = lines.joined(separator: "\n")
        }
    }

    /// True when the body is only whitespace and every frontmatter line is blank or one of `keys`.
    /// Such a note holds nothing a person wrote, so it can be deleted without losing anything.
    public func isBlank(allowingKeys keys: Set<String>) -> Bool {
        body.allSatisfy(\.isWhitespace)
            && innerLines.allSatisfy { line in
                line.allSatisfy(\.isWhitespace) || Self.keyValue(line).map { keys.contains($0.key) } == true
            }
    }

    var innerLines: [String] {
        guard !frontmatter.isEmpty else { return [] }
        let lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.dropFirst().prefix { !Self.isFence($0) }.map(String.init)
    }

    /// The frontmatter made of `lines` (no line breaks) between fences, or none when there are no lines.
    mutating func setFrontmatterLines(_ lines: [String], newline: String) {
        let fence = "---" + newline
        frontmatter = lines.isEmpty ? "" : fence + lines.map { $0 + newline }.joined() + fence
    }

    /// Whether the lines between the fences are frontmatter: `key: value` lines (the colon followed by a space or
    /// the end of the line), with indented or `- ` lines under a key, `#` comments and blank lines. Anything else —
    /// a sentence, a link — means the fences were Markdown rules around text (audit DS-9).
    private static func holdsKeyValuePairs(_ lines: ArraySlice<Substring.UnicodeScalarView>) -> Bool {
        var underKey = false
        for scalars in lines {
            var line = String(scalars)
            if line.hasSuffix("\r") { line.removeLast() }
            if line.allSatisfy(\.isWhitespace) || line.hasPrefix("#") { continue }
            if isKeyLine(line) {
                underKey = true
            } else if !(underKey && (line.first?.isWhitespace == true || line == "-" || line.hasPrefix("- "))) {
                return false
            }
        }
        return true
    }

    /// `key: value`, `key:`, `"quoted key": value`.
    private static func isKeyLine(_ line: String) -> Bool {
        var rest = Substring(line)
        if let quote = rest.first, quote == "\"" || quote == "'" {
            guard let close = rest.dropFirst().firstIndex(of: quote) else { return false }
            rest = rest[rest.index(after: close)...]
            guard rest.first == ":" else { return false }
        } else {
            guard let first = rest.first, !first.isWhitespace, first != "-",
                let colon = rest.firstIndex(of: ":"), !rest[..<colon].contains(where: \.isWhitespace)
            else { return false }
            rest = rest[colon...]
        }
        let afterColon = rest.dropFirst()
        return afterColon.isEmpty || afterColon.first?.isWhitespace == true
    }

    private static func isFence(_ line: Substring.UnicodeScalarView, allowBOM: Bool = false) -> Bool {
        var line = line
        if allowBOM, line.first == "\u{FEFF}" { line.removeFirst() }
        if line.last == "\r" { line.removeLast() }
        return String(line) == "---"
    }

    private static func keyValue(_ line: String) -> (key: String, value: String)? {
        guard let first = line.first, !first.isWhitespace, first != "#", let colon = line.firstIndex(of: ":") else {
            return nil
        }
        let key = String(line[..<colon])
        guard !key.contains(where: \.isWhitespace) else { return nil }
        var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count >= 2, let quote = value.first, quote == "\"" || quote == "'", value.last == quote {
            value = String(value.dropFirst().dropLast())
        }
        return (key, value)
    }
}
