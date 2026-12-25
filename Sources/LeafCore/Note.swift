// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A note loaded into memory.
public struct Note: Sendable, Equatable, Identifiable {
    /// The note's own `id`, kept in its frontmatter.
    public let id: UUID
    /// The note's file.
    public internal(set) var url: URL
    /// Everything in the file, or the opened text of an unlocked note.
    public internal(set) var text: NoteText
    /// The key of an encrypted note while it is unlocked: `text` holds the whole plain note then, the person's own
    /// frontmatter lines included, and every save seals it.
    public internal(set) var lock: NoteLock? = nil

    /// Encrypted and not unlocked: `body` is the sealed block, which `NoteStore.unlock` opens.
    public var isLocked: Bool { lock == nil && NoteCipher.isSealed(text.body) }
    /// Sealed on disk, locked or not.
    public var isEncrypted: Bool { lock != nil || isLocked }

    /// The Markdown without the frontmatter; a locked note's sealed block.
    public var body: String {
        get { text.body }
        set { text.body = newValue }
    }

    /// When the note was made, by its frontmatter; nil when it says nothing Leaf can read.
    public var created: Date? {
        text[NoteStore.createdKey].flatMap(DateStamp.date(ofMoment:))
    }

    /// The note locked again: sealed with its key as a save seals it (`NoteStore.sealing`), and the key gone. Neither
    /// the file nor the store changes; `NoteStore.forgetUnlock` then takes the plain text out of the store.
    public func locked(notesFolder: URL) throws -> Note {
        guard let lock else { return self }
        var locked = self
        locked.text = try NoteStore.sealing(text, with: lock, notesFolder: notesFolder).sealed
        locked.lock = nil
        return locked
    }

    /// Whether the note's stored `plain-links` is what its next version 3 write gives it. Not so for a note an older
    /// build wrote (no key, or `true`), which the sweep does not trust: `finishSealing` writes it again at unlock
    /// (final review, item 1).
    public func plainLinksAreCurrent(notesFolder: URL) -> Bool {
        text[PictureSealing.plainLinksKey] == NoteStore.plainLinks(of: text, notesFolder: notesFolder)
    }
}
