// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing

@testable import LeafCore

/// Encrypted notes in the store (ADR-0018): the file and the journal hold only sealed text, and nothing writes a
/// sealed note in plain text by mistake.
@Suite struct EncryptedNoteTests {
    let folder: TemporaryFolder
    let store: NoteStore
    let lock = NoteCipher.newLock(password: "pw", rounds: 1_000)

    init() throws {
        folder = try TemporaryFolder()
        store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
    }

    private func encryptedNote(_ body: String, hint: String? = nil) async throws -> Note {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = body
        note = try await store.save(note)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        return try await store.encrypt(note, with: lock, hint: hint)
    }

    @Test func encryptingSealsTheBodyAndKeepsTheFrontmatter() async throws {
        let note = try await encryptedNote("# Diary\nmy secret", hint: "the usual\none")
        let file = try readString(note.url)
        let text = NoteText(parsing: file)
        #expect(!file.contains("secret") && !file.contains("Diary\n"))
        #expect(NoteCipher.isSealed(text.body))
        #expect(text["id"] == note.id.uuidString)
        #expect(text["password-hint"] == "the usual one", "one line")
        #expect(try NoteCipher.open(text.body, with: lock) == "# Diary\nmy secret")
        #expect(note.body == "# Diary\nmy secret", "the note in memory stays unlocked")
        #expect(note.url.lastPathComponent == "Diary.md")
        #expect(folder.journalFiles().isEmpty)
    }

    @Test func aSaveThatFailsLeavesOnlySealedTextInTheJournal() async throws {
        let note = try await encryptedNote("# Diary\nfirst")
        let failing = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery,
            readFile: { _ in throw CocoaError(.fileReadUnknown) })
        var opened = try await failing.unlock(try await failing.open(note.url), with: lock)
        opened.body = "# Diary\nsecond secret"
        await #expect(throws: (any Error).self) { try await failing.save(opened) }
        let journal = try #require(folder.journalFiles().first)
        let entry = try readString(journal)
        #expect(!entry.contains("secret"))
        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes == [.restored(note.url)])
        let recovered = try await store.unlock(try await store.open(note.url), with: lock)
        #expect(recovered.body == "# Diary\nsecond secret")
    }

    @Test func anOpenedNoteIsLockedUntilUnlocked() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let opened = try await store.open(note.url)
        #expect(opened.isLocked && opened.isEncrypted)
        #expect(opened.body != note.body)
        var unlocked = try await store.unlock(opened, with: lock)
        #expect(!unlocked.isLocked && unlocked.isEncrypted)
        unlocked.body = "# Diary\nedited"
        _ = try await store.save(unlocked)
        let again = try await store.unlock(try await store.open(note.url), with: lock)
        #expect(again.body == "# Diary\nedited")
        #expect(!(try readString(note.url)).contains("edited"))
    }

    @Test func aLockedNoteIsNeverWrittenInPlainText() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let before = try readString(note.url)
        var locked = try await store.open(note.url)
        locked.body = ""  // an empty editor's text over a locked note
        await #expect(throws: NoteStoreError.locked(locked.url)) { try await store.save(locked) }
        var relocked = try await store.lock(note)
        relocked.body = "plain"
        await #expect(throws: NoteStoreError.locked(relocked.url)) { try await store.save(relocked) }
        #expect(try readString(note.url) == before)
    }

    @Test func lockingTakesThePlainTextAway() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let locked = try await store.lock(note)
        #expect(locked.isLocked)
        #expect(!locked.body.contains("secret"))
        #expect(try await store.unlock(locked, with: lock).body == "# Diary\nsecret")
    }

    @Test func pinningALockedNoteKeepsItsSealedBody() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let sealed = NoteText(parsing: try readString(note.url)).body
        let pinned = try await store.setPinned(true, for: try await store.open(note.url))
        let text = NoteText(parsing: try readString(pinned.url))
        #expect(text["pinned"] == "true")
        #expect(text.body == sealed, "byte for byte")
    }

    @Test func anUnlockTakenBackLeavesNoPlainTextInTheStore() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let file = try readString(note.url)
        try ("---\nmood: calm\nplace: home\n" + file.dropFirst(4)).write(
            to: note.url, atomically: true, encoding: .utf8)
        let locked = try await store.open(note.url)
        _ = try await store.unlock(locked, with: lock)
        await store.forgetUnlock(of: locked)  // the sheet hid before the note could show
        // Another Mac changes a line far from where the pin goes.
        let outside = try readString(note.url).replacingOccurrences(of: "mood: calm", with: "mood: glad")
        try outside.write(to: note.url, atomically: true, encoding: .utf8)

        let pinned = try await store.setPinned(true, for: locked)
        #expect(try folder.markdownFiles().count == 1, "merged over the sealed base, no conflict copy")
        let text = NoteText(parsing: try readString(pinned.url))
        #expect(text["pinned"] == "true" && text["mood"] == "glad")
        #expect(text.body == locked.body, "byte for byte")
    }

    /// The sheet locks its note after hiding with `Note.locked()`, shown at once, then has the store forget the plain
    /// text: a pin of the locked note then merges with an edit from another Mac over the sealed base, as after `lock`.
    @Test func aNoteLockedInTheSheetLeavesNoPlainTextInTheStore() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let locked = try note.locked()
        #expect(locked.isLocked && !locked.body.contains("secret"))
        var frontmatter = note.text
        frontmatter.body = locked.body
        #expect(locked.text == frontmatter, "only the body changes")
        await store.forgetUnlock(of: locked)
        // Another Mac adds a line to the frontmatter.
        let file = try readString(note.url)
        try ("---\nmood: glad\n" + file.dropFirst(4)).write(to: note.url, atomically: true, encoding: .utf8)

        let pinned = try await store.setPinned(true, for: locked)
        #expect(try folder.markdownFiles().count == 1, "merged over the sealed base, no conflict copy")
        let text = NoteText(parsing: try readString(pinned.url))
        #expect(text["pinned"] == "true" && text["mood"] == "glad")
        #expect(try NoteCipher.open(text.body, with: lock) == "# Diary\nsecret")
    }

    /// A version read from disk while the note is unlocked holds its plain text until the editor shows it: the lock, or
    /// an unlock taken back, leaves none of it in the store's memory.
    @Test(arguments: [true, false])
    func aNoteLockedAgainKeepsNoPlainTextOfAVersionReadMeanwhile(takingTheUnlockBack: Bool) async throws {
        let note = try await encryptedNote("# Diary\nfirst")
        let unlocked = try await store.unlock(try await store.open(note.url), with: lock)
        // Another Mac adds a line; the sheet reads it, and locks before it shows it.
        let elsewhere = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        var there = try await elsewhere.unlock(try await elsewhere.open(note.url), with: lock)
        there.body = "# Diary\nfirst\nadded elsewhere"
        _ = try await elsewhere.save(there)
        #expect(try await store.reloadIfChanged(unlocked)?.body == "# Diary\nfirst\nadded elsewhere")
        if takingTheUnlockBack {
            await store.forgetUnlock(of: try unlocked.locked())
        } else {
            _ = try await store.lock(unlocked)
        }
        var memory = ""
        dump(store, to: &memory)
        #expect(memory.contains("Diary.md"), "the dump reaches the store's state")
        #expect(!memory.contains("added elsewhere"))
    }

    @Test func anUnlockTakenBackLeavesAPlainVersionFromDiskAlone() async throws {
        let note = try await encryptedNote("# Diary\none\ntwo\nthree")
        let locked = try await store.open(note.url)
        _ = try await store.unlock(locked, with: lock)
        // Meanwhile another Mac took the encryption away, and the sheet showed that version.
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
        let plain = try await other.removeEncryption(try await other.unlock(try await other.open(note.url), with: lock))
        var shown = try #require(try await store.reloadIfChanged(locked))
        await store.acceptDiskVersion(of: shown)
        await store.forgetUnlock(of: locked)

        var theirs = plain
        theirs.body = "# Diary\none\ntwo\nthree\nfour"
        _ = try await other.save(theirs)
        shown.body = "# Diary\nONE\ntwo\nthree"
        let saved = try await store.save(shown)
        #expect(try folder.markdownFiles().count == 1, "merged over the plain base, no conflict copy")
        #expect(saved.body == "# Diary\nONE\ntwo\nthree\nfour")
    }

    /// A pin and an unlock of the same note cross: the sheet opens the pinned version with the same key, whether its
    /// unlock found the note pinned (`unlockNote`) or the pin found it unlocked (`change`).
    @Test(arguments: [false, true]) func anUnlockRedoneOnAPinnedVersionKeepsThePin(pinLandsFirst: Bool) async throws {
        let note = try await encryptedNote("# Diary\none\ntwo")
        let locked = try await store.open(note.url)
        var pinned = locked
        if pinLandsFirst { pinned = try await store.setPinned(true, for: locked) }
        _ = try await store.unlock(locked, with: lock)
        if !pinLandsFirst { pinned = try await store.setPinned(true, for: locked) }
        await store.forgetUnlock(of: locked)
        var opened = try await store.unlock(pinned, with: lock)
        opened.body = "# Diary\none\ntwo\nthree"
        _ = try await store.save(opened)

        #expect(try folder.markdownFiles().count == 1, "no conflict copy")
        let text = NoteText(parsing: try readString(note.url))
        #expect(text["pinned"] == "true")
        #expect(try NoteCipher.open(text.body, with: lock) == "# Diary\none\ntwo\nthree")
    }

    /// An unlock of a version read before Remove Encryption, landing after it, does not count the plain file as sealed.
    @Test func aLateUnlockLeavesAPlainNoteSaveable() async throws {
        let note = try await encryptedNote("# Diary\none")
        let locked = try await store.open(note.url)
        var plain = try await store.removeEncryption(try await store.unlock(locked, with: lock))
        _ = try await store.unlock(locked, with: lock)
        await store.forgetUnlock(of: locked)

        plain.body = "# Diary\none\ntwo"
        let saved = try await store.save(plain)
        #expect(saved.body == "# Diary\none\ntwo")
        #expect(try readString(note.url).hasSuffix("# Diary\none\ntwo"))
    }

    @Test func anOutsideEditIsMergedInPlainText() async throws {
        var note = try await encryptedNote("# Diary\none\ntwo\nthree")
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
        var theirs = try await other.unlock(try await other.open(note.url), with: lock)
        theirs.body = "# Diary\none\ntwo\nthree\nfour"
        _ = try await other.save(theirs)

        note.body = "# Diary\nONE\ntwo\nthree"
        let saved = try await store.save(note)
        #expect(saved.body == "# Diary\nONE\ntwo\nthree\nfour")
        #expect(saved.lock == lock)
        let file = NoteText(parsing: try readString(note.url))
        #expect(try NoteCipher.open(file.body, with: lock) == "# Diary\nONE\ntwo\nthree\nfour")
        #expect(try folder.markdownFiles().count == 1)
    }

    @Test func aVersionUnderAnotherPasswordIsKeptAsAConflictCopy() async throws {
        var note = try await encryptedNote("# Diary\none")
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
        let elsewhere = try await other.removeEncryption(
            try await other.unlock(try await other.open(note.url), with: lock))
        let otherLock = NoteCipher.newLock(password: "other", rounds: 1_000)
        _ = try await other.encrypt(elsewhere, with: otherLock, hint: nil)

        note.body = "# Diary\nmine"
        _ = try await store.save(note)
        let files = try folder.markdownFiles()
        #expect(files.count == 2)
        let copy = try #require(files.first { $0.lastPathComponent.contains("conflict") })
        let copied = NoteText(parsing: try readString(copy))
        #expect(try NoteCipher.open(copied.body, with: otherLock) == "# Diary\none", "still sealed, by its password")
        #expect(try NoteCipher.open(NoteText(parsing: try readString(note.url)).body, with: lock) == "# Diary\nmine")
    }

    /// Sealed on another Mac while the plain version is open here: a save of that version is refused, and the file
    /// stays sealed. The text waits in the journal.
    @Test func aNoteSealedElsewhereIsNotWrittenPlain() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Plan\nfirst"
        note = try await store.save(note)
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
        _ = try await other.encrypt(try await other.open(note.url), with: lock, hint: nil)

        note.body = "# Plan\nfirst\nsecond"
        await #expect(throws: NoteStoreError.locked(note.url)) { try await store.save(note) }
        #expect(NoteCipher.isSealed(NoteText(parsing: try readString(note.url)).body))
        #expect(try folder.markdownFiles().count == 1)
        #expect(try folder.journalFiles().map(readString).contains { $0.contains("second") })
    }

    @Test func removingEncryptionWritesPlainTextAgain() async throws {
        let note = try await encryptedNote("# Diary\nsecret", hint: "usual")
        let plain = try await store.removeEncryption(note)
        #expect(!plain.isEncrypted)
        let text = NoteText(parsing: try readString(note.url))
        #expect(text.body == "# Diary\nsecret")
        #expect(text["password-hint"] == nil)
        var edited = plain
        edited.body = "# Diary\nopen"
        _ = try await store.save(edited)
        #expect(NoteText(parsing: try readString(note.url)).body == "# Diary\nopen")
    }

    @Test func aLockedNoteKeepsItsNameWhenRenamedOrPutBack() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let locked = try await store.open(note.url)
        var blank = locked
        blank.body = ""  // what the empty editor would say its title is
        #expect(try await store.renameToMatchTitle(blank, untitledPrefix: "Untitled").url == note.url)
        #expect(try await store.renameToMatchTitle(locked, untitledPrefix: "Untitled").url == note.url)
        let trashed = try await store.moveToTrash(note.url)
        let back = try await store.restoreFromTrash(trashed, untitledPrefix: "Untitled")
        #expect(back.lastPathComponent == "Diary.md")
    }

    @Test func anOutsideEditReloadsUnlocked() async throws {
        let note = try await encryptedNote("# Diary\none")
        let other = NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
        var theirs = try await other.unlock(try await other.open(note.url), with: lock)
        theirs.body = "# Diary\ntwo"
        _ = try await other.save(theirs)
        let reloaded = try #require(try await store.reloadIfChanged(note))
        #expect(reloaded.body == "# Diary\ntwo")
        #expect(reloaded.lock == lock)
        let locked = try #require(try await store.reloadIfChanged(try await store.lock(note)))
        #expect(locked.isLocked)
    }

    @Test func aSummaryShowsOnlyTheTitleOfTheFile() async throws {
        _ = try await encryptedNote("# Diary\nsecret #tag (@2026-10-20 09:00)")
        let summary = try #require(await store.summaries().first)
        #expect(summary.encrypted)
        #expect(summary.title == "Diary")
        #expect(summary.preview.isEmpty && summary.body.isEmpty)
        #expect(!summary.matches("secret"))
        #expect(summary.matches("diary"))
    }

    @Test func picturesStayWhileAnEncryptedNoteCouldLinkToThem() async throws {
        _ = try await encryptedNote("# Diary\n![](attachments/a.png)")
        let picture = folder.notes.appending(path: "attachments/a.png")
        try FileManager.default.createDirectory(
            at: picture.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: picture)
        let named = Attachments.stillNamed(
            [picture], inFilesUnder: [folder.notes], skipping: picture.deletingLastPathComponent())
        #expect(named == nil, "unknown, so every picture stays")
    }

    // MARK: Ways of opening (ADR-0019)

    @Test func aNoteSealedForTheEnclaveKeepsItsOpeningsOnEverySave() async throws {
        let mac = P256.KeyAgreement.PrivateKey()
        let recipient = try EnclaveRecipient(
            macID: Data(repeating: 1, count: 16), publicKey: mac.publicKey, keyBlob: Data("blob".utf8))
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Diary\nfirst"
        note = try await store.save(note)
        note = try await store.encrypt(note, with: NoteCipher.newLock(password: nil, enclaves: [recipient]), hint: nil)
        for edit in 1...10 {
            note.body = "# Diary\nedit \(edit)"
            note = try await store.save(note)
        }
        let fresh = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let opened = try await fresh.open(note.url)
        #expect(opened.isLocked)
        let key = try NoteCipher.lock(opening: opened.body, on: nil, agreeing: NoteCipherTests.agreeing(with: mac))
        #expect(try await fresh.unlock(opened, with: key).body == "# Diary\nedit 10")
        #expect(opened.text[NoteCipher.hintKey] == nil)
        #expect(!NoteCipher.hasPassword(opened.body))
    }

    @Test func changingThePasswordRewritesTheNoteForTheNewOneAndItsHint() async throws {
        let old = NoteCipher.newLock(password: "old", rounds: 1_000)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Diary\nsecret"
        note.text["mood"] = "glad"
        note = try await store.save(note)
        note = try await store.encrypt(note, with: old, hint: "h1")
        let new = try NoteCipher.changingPassword(of: old, to: "new", rounds: 1_000)
        note = try await store.changeLock(note, to: new, hint: "h2")
        #expect(note.lock == new)

        let fresh = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let opened = try await fresh.open(note.url)
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: opened.body, password: "old") }
        let key = try NoteCipher.lock(opening: opened.body, password: "new")
        #expect(try await fresh.unlock(opened, with: key).body == "# Diary\nsecret")
        #expect(opened.text[NoteCipher.hintKey] == "h2")
        #expect(opened.text["mood"] == "glad")
        #expect(try folder.markdownFiles().count == 1, "no conflict copy")
    }

    @Test func aVersion1NoteStillOpensAndStaysVersion1() async throws {
        let version1 = NoteCipher.version1Lock(password: "pw", rounds: 1_000)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "# Old\nfirst"
        note = try await store.save(note)
        note = try await store.encrypt(note, with: version1, hint: nil)
        note.body = "# Old\nsecond"
        note = try await store.save(note)
        let body = NoteText(parsing: try readString(note.url)).body
        #expect(NoteCipher.version(of: body) == 1)
        #expect(try NoteCipher.open(body, with: NoteCipher.lock(opening: body, password: "pw")) == "# Old\nsecond")
    }

    @Test func aNoteFromANewerLeafStaysLocked() async throws {
        let newer = NoteCipher.armor(Data([4]) + Data(repeating: 9, count: 80))
        let url = folder.notes.appending(path: "Future.md")
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        try Data("---\nid: \(UUID().uuidString)\n---\n\(newer)".utf8).write(to: url)
        var opened = try await store.open(url)
        #expect(opened.isLocked)
        let summary = try #require(await store.summaries().first)
        #expect(summary.encrypted && summary.preview.isEmpty)
        #expect(try await store.renameToMatchTitle(opened, untitledPrefix: "Untitled").url == url)
        opened.body = "# Typed over it"
        await #expect(throws: NoteStoreError.locked(url)) { try await store.save(opened) }
        #expect(NoteText(parsing: try readString(url)).body == newer)
    }
}
