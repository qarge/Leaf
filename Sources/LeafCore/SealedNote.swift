// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A note sealed whole (whole-note encryption design, 2026-12-06): with a version 3 lock the block holds the person's
/// own frontmatter lines as an inner `---` block, then the body; Leaf's own keys stay plain.
extension NoteText {
    /// The note with its body sealed in `body`. A version 3 lock also seals every frontmatter line that is not one of
    /// `keys` (or under one); an older lock seals the body only.
    public func sealed(with lock: NoteLock, keepingPlain keys: Set<String>) throws -> NoteText {
        guard lock.version == 3 else {
            var note = self
            note.body = try NoteCipher.seal(body, with: lock)
            return note
        }
        let newline = frontmatter.unicodeScalars.contains("\r") ? "\r\n" : "\n"
        var plain: [String] = []
        var inside: [String] = []
        var keyIsPlain = false
        for line in innerLines {
            let content = line.hasSuffix("\r") ? String(line.dropLast()) : line
            if let key = Self.plainKey(of: content) {
                keyIsPlain = keys.contains(key)
            } else if !(keyIsPlain && Self.continues(content)) {
                keyIsPlain = false
            }
            if keyIsPlain { plain.append(content) } else { inside.append(content) }
        }
        let fence = "---" + newline
        let document = fence + inside.map { $0 + newline }.joined() + fence + body
        var note = self
        note.body = try NoteCipher.seal(document, with: lock)
        note.setFrontmatterLines(plain, newline: newline)
        return note
    }

    /// The note with its body opened. Version 3 puts the inner frontmatter lines after the plain ones.
    public func opened(with lock: NoteLock) throws -> NoteText {
        let plain = try NoteCipher.open(body, with: lock)
        guard NoteCipher.version(of: body) == 3 else {
            var note = self
            note.body = plain
            return note
        }
        let inner = NoteText(parsing: plain)
        let crlf = frontmatter.unicodeScalars.contains("\r") || inner.frontmatter.unicodeScalars.contains("\r")
        let newline = crlf ? "\r\n" : "\n"
        var note = self
        note.body = inner.body
        note.setFrontmatterLines(
            innerLines.map(Self.withoutReturn) + inner.innerLines.map(Self.withoutReturn), newline: newline)
        return note
    }

    private static func withoutReturn(_ line: String) -> String {
        line.hasSuffix("\r") ? String(line.dropLast()) : line
    }

    /// The key a line starts, or nil for a comment, a blank line or a continuation.
    private static func plainKey(of line: String) -> String? {
        guard let first = line.first, !first.isWhitespace, first != "#", first != "-",
            let colon = line.firstIndex(of: ":")
        else { return nil }
        return String(line[..<colon])
    }

    private static func continues(_ line: String) -> Bool {
        line.first?.isWhitespace == true && !line.allSatisfy(\.isWhitespace) || line == "-" || line.hasPrefix("- ")
    }
}
