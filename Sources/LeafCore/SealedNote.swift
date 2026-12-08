// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A note sealed whole (whole-note encryption design, 2026-12-06): with a version 3 lock the block holds the person's
/// own frontmatter lines as an inner `---` block, then the body; Leaf's own keys stay plain.
extension NoteText {
    /// The note with its body sealed in `body`. A version 3 lock also seals every frontmatter line that is not one of
    /// `keys` (or under one); an older lock seals the body only. Every line keeps its own line break.
    public func sealed(with lock: NoteLock, keepingPlain keys: Set<String>) throws -> NoteText {
        guard lock.version == 3 else {
            var note = self
            note.body = try NoteCipher.seal(body, with: lock)
            return note
        }
        let (plain, inside) = frontmatterLines(keepingPlain: keys)
        let (opening, closing) = fences ?? ("---\n", "---\n")
        // The BOM goes with the opening fence: plain while the plain block stays, else inside.
        let bom = opening.hasPrefix("\u{FEFF}")
        let innerOpening = bom && !plain.isEmpty ? String(opening.dropFirst()) : opening
        var note = self
        note.body = try NoteCipher.seal(innerOpening + inside.joined() + closing + body, with: lock)
        note.setFrontmatterLines(plain, opening: opening, closing: closing)
        return note
    }

    /// The note in the order a version 3 block opens to (`opened`): the lines of `keys` first, then the rest. A note
    /// sealed whole is kept in that order once written, so a version read from disk merges over the same lines (review
    /// of Task 2).
    public func inOpenedOrder(keepingPlain keys: Set<String>) -> NoteText {
        guard let (opening, closing) = fences else { return self }
        let (plain, inside) = frontmatterLines(keepingPlain: keys)
        var note = self
        note.setFrontmatterLines(plain + inside, opening: opening, closing: closing)
        return note
    }

    /// The frontmatter lines a version 3 block leaves plain, those of `keys`, and those it seals; each keeps its own
    /// line break. A continuation travels with the key line above it, past comments and blanks.
    private func frontmatterLines(keepingPlain keys: Set<String>) -> (plain: [String], inside: [String]) {
        var plain: [String] = []
        var inside: [String] = []
        var governingKeyIsPlain = false
        for line in innerLines {  // each ends in "\r" when the line did
            let content = Self.withoutReturn(line)
            if let key = Self.keyName(of: content) {
                governingKeyIsPlain = keys.contains(key)
                if governingKeyIsPlain { plain.append(line + "\n") } else { inside.append(line + "\n") }
            } else if Self.isContinuation(content), !Self.isSkippable(content), governingKeyIsPlain {
                plain.append(line + "\n")
            } else {
                inside.append(line + "\n")
            }
        }
        return (plain, inside)
    }

    /// The note with its body opened. Version 3 puts the inner frontmatter lines after the plain ones.
    public func opened(with lock: NoteLock) throws -> NoteText {
        let plain = try NoteCipher.open(body, with: lock)
        var note = self
        guard NoteCipher.version(of: body) == 3 else {
            note.body = plain
            return note
        }
        let inner = NoteText(parsing: plain)
        let innerFences = inner.fences ?? ("---\n", "---\n")
        let (opening, closing) = fences ?? innerFences
        note.body = inner.body
        note.setFrontmatterLines(
            (innerLines + inner.innerLines).map { $0 + "\n" },
            opening: opening, closing: closing)
        return note
    }

    private static func withoutReturn(_ line: String) -> String {
        line.hasSuffix("\r") ? String(line.dropLast()) : line
    }
}
