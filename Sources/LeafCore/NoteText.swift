// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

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
            let closing = lines.dropFirst().first(where: { Self.isFence($0, allowBOM: false) })
        else {
            frontmatter = ""
            body = text
            return
        }
        var split = closing.endIndex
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

    private var innerLines: [String] {
        guard !frontmatter.isEmpty else { return [] }
        let lines = frontmatter.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.dropFirst().prefix { !Self.isFence($0) }.map(String.init)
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
