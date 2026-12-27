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

    private func encryptedNote(_ body: String, hint: String? = nil, tags: String? = nil) async throws -> Note {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.text["tags"] = tags  // a line of the person's own
        note.body = body
        note = try await store.save(note)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        return try await store.encrypt(note, with: lock, hint: hint)
    }

    /// The same notes folder as another Mac opens it: a store with a journal of its own.
    private func storeOnAnotherMac() -> NoteStore {
        NoteStore(folder: folder.notes, recoveryFolder: folder.url.appending(path: "other"))
    }

    // MARK: What is written

    @Test func encryptingSealsTheBodyAndKeepsTheFrontmatter() async throws {
        let note = try await encryptedNote("# Diary\nmy secret", hint: "the usual\none")
        let file = try readString(note.url)
        let text = NoteText(parsing: file)
        #expect(!file.contains("secret") && !file.contains("Diary\n"))
        #expect(NoteCipher.isSealed(text.body))
        #expect(text["id"] == note.id.uuidString)
        #expect(text["password-hint"] == "the usual one", "one line")
        #expect(try text.opened(with: lock).body == "# Diary\nmy secret")
        #expect(note.body == "# Diary\nmy secret", "the note in memory stays unlocked")
        #expect(note.url.lastPathComponent == "Diary.md")
        #expect(try folder.journalFiles().isEmpty)
    }

    /// The note is kept in the order its file opens to, Leaf's own lines first, from Encrypt on: a version read from
    /// disk then merges over the same lines, and lines that only moved make no conflict copy.
    @Test func aNoteSealedWholeIsKeptInTheOrderItsFileOpens() async throws {
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.text["tags"] = "a"  // a line of the person's own, above one of Leaf's
        note.text["pinned"] = "true"
        note.body = "secret"
        note = try await store.save(note)
        let encrypted = try await store.encrypt(note, with: lock, hint: nil)
        let opened = try NoteText(parsing: readString(encrypted.url)).opened(with: lock)
        #expect(encrypted.text.text == opened.text)

        // another Mac pins it off and edits the body; this one changes the body too, elsewhere
        var elsewhere = opened
        elsewhere["pinned"] = nil
        elsewhere.body = "secret\nfrom there"
        let resealed = try elsewhere.sealed(with: lock, keepingPlain: NoteStore.ownKeys)
        try resealed.text.write(to: encrypted.url, atomically: true, encoding: .utf8)
        var here = encrypted
        here.body = "from here\nsecret"
        let merged = try await store.save(here)
        #expect(merged.body == "from here\nsecret\nfrom there")
        #expect(merged.text["pinned"] == nil)
        #expect(try folder.markdownFiles().count == 1, "merged, no conflict copy")
    }

    @Test func aSaveThatFailsLeavesOnlySealedTextInTheJournal() async throws {
        let note = try await encryptedNote("# Diary\nfirst")
        let failing = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery,
            readFile: { _ in throw CocoaError(.fileReadUnknown) })
        var opened = try await failing.unlock(try await failing.open(note.url), with: lock)
        opened.body = "# Diary\nsecond secret"
        await #expect(throws: CocoaError(.fileReadUnknown)) { try await failing.save(opened) }
        let journal = try #require(try folder.journalFiles().first)
        let entry = try readString(journal)
        #expect(!entry.contains("secret"))
        let outcomes = try await store.recoverPendingSaves()
        #expect(outcomes == [.restored(note.url)])
        let recovered = try await store.unlock(try await store.open(note.url), with: lock)
        #expect(recovered.body == "# Diary\nsecond secret")
    }

    // MARK: Locking and unlocking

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

    /// The sheet locks its note after hiding with `Note.locked`, shown at once, then has the store forget the plain
    /// text: a pin of the locked note then merges with an edit from another Mac over the sealed base, as after `lock`.
    @Test func aNoteLockedInTheSheetLeavesNoPlainTextInTheStore() async throws {
        let note = try await encryptedNote("# Diary\nsecret")
        let locked = try note.locked(notesFolder: folder.notes)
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
        #expect(try text.opened(with: lock).body == "# Diary\nsecret")
    }

    /// A version read from disk while the note is unlocked holds its plain text until the editor shows it: the lock, or
    /// an unlock taken back, leaves none of it in the store's memory.
    @Test(arguments: [true, false])
    func aNoteLockedAgainKeepsNoPlainTextOfAVersionReadMeanwhile(takesTheUnlockBack: Bool) async throws {
        let note = try await encryptedNote("# Diary\nfirst")
        let unlocked = try await store.unlock(try await store.open(note.url), with: lock)
        // Another Mac adds a line; the sheet reads it, and locks before it shows it.
        let elsewhere = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        var there = try await elsewhere.unlock(try await elsewhere.open(note.url), with: lock)
        there.body = "# Diary\nfirst\nadded elsewhere"
        _ = try await elsewhere.save(there)
        #expect(try await store.reloadIfChanged(unlocked)?.body == "# Diary\nfirst\nadded elsewhere")
        if takesTheUnlockBack {
            await store.forgetUnlock(of: try unlocked.locked(notesFolder: folder.notes))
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
        let other = storeOnAnotherMac()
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
    @Test(arguments: [false, true]) func anUnlockRedoneOnAPinnedVersionKeepsThePin(pinsFirst: Bool) async throws {
        let note = try await encryptedNote("# Diary\none\ntwo")
        let locked = try await store.open(note.url)
        var pinned = locked
        if pinsFirst { pinned = try await store.setPinned(true, for: locked) }
        _ = try await store.unlock(locked, with: lock)
        if !pinsFirst { pinned = try await store.setPinned(true, for: locked) }
        await store.forgetUnlock(of: locked)
        var opened = try await store.unlock(pinned, with: lock)
        opened.body = "# Diary\none\ntwo\nthree"
        _ = try await store.save(opened)

        #expect(try folder.markdownFiles().count == 1, "no conflict copy")
        let text = NoteText(parsing: try readString(note.url))
        #expect(text["pinned"] == "true")
        #expect(try text.opened(with: lock).body == "# Diary\none\ntwo\nthree")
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

    // MARK: Changes made elsewhere

    @Test func anOutsideEditIsMergedInPlainText() async throws {
        var note = try await encryptedNote("# Diary\none\ntwo\nthree")
        let other = storeOnAnotherMac()
        var theirs = try await other.unlock(try await other.open(note.url), with: lock)
        theirs.body = "# Diary\none\ntwo\nthree\nfour"
        _ = try await other.save(theirs)

        note.body = "# Diary\nONE\ntwo\nthree"
        let saved = try await store.save(note)
        #expect(saved.body == "# Diary\nONE\ntwo\nthree\nfour")
        #expect(saved.lock == lock)
        let file = NoteText(parsing: try readString(note.url))
        #expect(try file.opened(with: lock).body == "# Diary\nONE\ntwo\nthree\nfour")
        #expect(try folder.markdownFiles().count == 1)
    }

    @Test func aVersionUnderAnotherPasswordIsKeptAsAConflictCopy() async throws {
        var note = try await encryptedNote("# Diary\none")
        let other = storeOnAnotherMac()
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
        #expect(try copied.opened(with: otherLock).body == "# Diary\none", "still sealed, by its password")
        #expect(try NoteText(parsing: try readString(note.url)).opened(with: lock).body == "# Diary\nmine")
    }

    /// Sealed on another Mac while the plain version is open here: a save of that version is refused, and the file
    /// stays sealed. The text waits in the journal.
    @Test func aNoteSealedElsewhereIsNotWrittenPlain() async throws {
        var note = try await store.savedNote("# Plan\nfirst")
        let other = storeOnAnotherMac()
        _ = try await other.encrypt(try await other.open(note.url), with: lock, hint: nil)

        note.body = "# Plan\nfirst\nsecond"
        await #expect(throws: NoteStoreError.locked(note.url)) { try await store.save(note) }
        #expect(NoteCipher.isSealed(NoteText(parsing: try readString(note.url)).body))
        #expect(try folder.markdownFiles().count == 1)
        #expect(try folder.journalFiles().map(readString).contains { $0.contains("second") })
    }

    // MARK: The rest of the store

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
        let other = storeOnAnotherMac()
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
        #expect(summary.isEncrypted)
        #expect(summary.title == "Diary")
        #expect(summary.preview.isEmpty && summary.body.isEmpty)
        #expect(!summary.matches("secret"))
        #expect(summary.matches("diary"))
    }

    @Test func anEncryptedNoteMovedOutsideIsSavedWhereItIsNow() async throws {
        var note = try await encryptedNote("# Diary\none")
        let place = folder.notes.appending(path: "Moved.md")
        try FileManager.default.moveItem(at: note.url, to: place)
        note.body = "# Diary\ntwo"
        note = try await store.save(note)
        #expect(try folder.markdownFiles().map(\.lastPathComponent) == ["Moved.md"])
        let file = NoteText(parsing: try readString(place))
        #expect(NoteCipher.isSealed(file.body))
        #expect(try file.opened(with: lock).body == "# Diary\ntwo")
    }

    /// A plain note's file is gone and an encrypted copy of it is there, or the other way round: neither is the note.
    @Test(arguments: [true, false])
    func aNoteIsNeverFollowedBetweenPlainAndSealed(isCopySealed: Bool) async throws {
        var note = try await store.savedNote("# Diary\none")
        let plain = try Data(contentsOf: note.url)
        let sealed = try await storeOnAnotherMac().encrypt(
            try await storeOnAnotherMac().open(note.url), with: lock, hint: nil)
        let copy = folder.notes.appending(path: "Copy.md")
        try FileManager.default.moveItem(at: sealed.url, to: copy)
        try plain.write(to: note.url)
        if !isCopySealed {
            note = try await store.encrypt(note, with: lock, hint: nil)
            try plain.write(to: copy)
        }
        let copied = try Data(contentsOf: copy)
        try FileManager.default.removeItem(at: note.url)

        note.body = "# Diary\none\ntwo"
        #expect(try await store.save(note).url == note.url)
        #expect(try Data(contentsOf: copy) == copied)
    }

    /// The key of a sealed picture lives in its link alone (ADR-0020). An earlier build named the file after the line
    /// that holds it: the note shows no such title, and the next rename takes the key out of the name.
    @Test func aPicturesKeyNeverNamesTheFile() async throws {
        let link = SealedPicture.link(to: "attachments/x.leafpic", key: SealedPicture.newKey())
        var note = try await encryptedNote("![](\(link))")
        #expect(note.url.lastPathComponent.hasPrefix("Untitled "))

        let old = folder.notes.appending(path: "![](\(link.replacing("/", with: "-"))).md")
        try FileManager.default.moveItem(at: note.url, to: old)
        #expect(try #require(await store.summaries().first).title.contains("key=") == false)

        note = try await store.unlock(try await store.open(old), with: lock)
        note = try await store.renameToMatchTitle(note, untitledPrefix: "Untitled")
        #expect(note.url.lastPathComponent.hasPrefix("Untitled "))
        #expect(try folder.markdownFiles().map(\.lastPathComponent) == [note.url.lastPathComponent])
    }

    /// With no title to show, the note is not named after its next line, which may be what it was encrypted for.
    @Test(arguments: [
        ("![](KEY)\npassword: hunter2", "Diary"), ("KEY\npassword: hunter2", "Diary"), ("", "Diary"),
        ("Look\npassword: hunter2", "Look"),
    ])
    func anEncryptedNoteWithoutATitleKeepsItsName(body: String, name: String) async throws {
        let link = SealedPicture.link(to: "attachments/x.leafpic", key: SealedPicture.newKey())
        var note = try await encryptedNote("# Diary\none")
        note.body = body.replacing("KEY", with: link)
        note = try await store.renameToMatchTitle(try await store.save(note), untitledPrefix: "Untitled")
        #expect(note.url.lastPathComponent == name + ".md")

        _ = try await store.archive(note)
        note = try await store.unarchive(note, untitledPrefix: "Untitled")
        #expect(note.url.lastPathComponent.hasPrefix(name))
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

    // MARK: Sealed whole (ADR-0020)

    @Test func anEncryptedFileShowsOnlyLeafsKeys() async throws {
        let note = try await encryptedNote("# Diary\nsecret", hint: "usual", tags: "x")
        let file = try readString(note.url)
        let created = try #require(note.text["created"])
        #expect(
            NoteText(parsing: file).frontmatter
                == "---\nid: \(note.id.uuidString)\ncreated: \(created)\npassword-hint: usual\nplain-links:\n---\n")
        #expect(!file.contains("tags:"))
        #expect(try folder.journalFiles().isEmpty)
    }

    @Test func unlockingBringsTheOwnLinesBack() async throws {
        let note = try await encryptedNote("# Diary\nsecret", tags: "x")
        #expect(try await store.lock(note).text["tags"] == nil)
        let unlocked = try await store.unlock(try await store.open(note.url), with: lock)
        #expect(unlocked.text["tags"] == "x")
        #expect(unlocked.body == "# Diary\nsecret")
    }

    @Test func aVersion2NoteBecomesVersion3AtItsNextSave() async throws {
        let file = try await olderNoteSavedOnce(sealedWith: lock.asVersion2)
        #expect(NoteCipher.version(of: file.body) == 3)
        #expect(file["tags"] == nil)
        let opened = try file.opened(with: lock)
        #expect(opened["tags"] == "x" && opened.body == "# Old\nsecret")
    }

    @Test func aVersion1NoteKeepsItsFrontmatterPlain() async throws {
        let version1 = NoteCipher.version1Lock(password: "pw", rounds: 1_000)
        let file = try await olderNoteSavedOnce(sealedWith: version1)
        #expect(NoteCipher.version(of: file.body) == 1)
        #expect(file["tags"] == "x")
        #expect(try file.opened(with: version1).body == "# Old\nsecret")
    }

    /// A note an older Leaf sealed with `old`, `tags: x` plain: opened with its password, unlocked and saved once.
    /// - Returns: the file's text after that save.
    private func olderNoteSavedOnce(sealedWith old: NoteLock) async throws -> NoteText {
        let url = folder.notes.appending(path: "Old.md")
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let text = NoteText(parsing: "---\nid: \(UUID().uuidString)\ntags: x\n---\n# Old\nsecret")
        try Data(try text.sealed(with: old, keepingPlain: NoteStore.ownKeys).text.utf8).write(to: url)
        let opened = try await store.open(url)
        let key = try NoteCipher.lock(opening: opened.body, password: "pw")
        _ = try await store.save(try await store.unlock(opened, with: key))
        return NoteText(parsing: try readString(url))
    }

    /// A version 2 note the sheet locks again before any save: its lines moved inside only in memory, so a pin of it
    /// never merges over the file's plain lines, which would drop them; the other version is kept as a copy.
    @Test func aVersion2NoteLockedBeforeItsFirstSaveLosesNoLine() async throws {
        let url = folder.notes.appending(path: "Old.md")
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let text = NoteText(
            parsing: "---\nid: \(UUID().uuidString)\ncreated: 2026-12-06T09:00:00Z\ntags: x\n---\n# Old")
        let version2 = lock.asVersion2
        try Data(try text.sealed(with: version2, keepingPlain: NoteStore.ownKeys).text.utf8).write(to: url)
        let opened = try await store.open(url)
        let relocked = try await store.unlock(opened, with: version2).locked(notesFolder: folder.notes)
        await store.forgetUnlock(of: relocked)
        // Another Mac gives it a colour.
        try ("---\ncolor: red\n" + (try readString(url)).dropFirst(4)).write(to: url, atomically: true, encoding: .utf8)

        let pinned = try await store.setPinned(true, for: relocked)
        let files = try folder.markdownFiles()
        #expect(files.count == 2)
        #expect(try NoteText(parsing: try readString(pinned.url)).opened(with: lock)["tags"] == "x")
        let copy = try #require(files.first { $0.lastPathComponent.contains("conflict") })
        #expect(NoteText(parsing: try readString(copy))["color"] == "red")
    }

    /// The same note unlocked again from its fresh block: the base is the file's own version, opened, never the file's
    /// plain lines with the fresh block's inner ones, which would hold `tags` twice and let a merge drop it. An older
    /// Leaf wrote the hint after the person's lines.
    @Test(arguments: [false, true]) func aVersion2NoteUnlockedAgainAfterTheSheetLockedItLosesNoLine(
        putsTheHintLast: Bool
    )
        async throws
    {
        let url = folder.notes.appending(path: "Old.md")
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let lines = putsTheHintLast ? "tags: x\npassword-hint: h" : "password-hint: h\ntags: x"
        let text = NoteText(
            parsing: "---\nid: \(UUID().uuidString)\ncreated: 2026-12-06T09:00:00Z\n\(lines)\n---\n# Old")
        let version2 = lock.asVersion2
        try Data(try text.sealed(with: version2, keepingPlain: NoteStore.ownKeys).text.utf8).write(to: url)
        let relocked = try await store.unlock(try await store.open(url), with: version2).locked(
            notesFolder: folder.notes)
        await store.forgetUnlock(of: relocked)
        let key = try NoteCipher.lock(opening: relocked.body, password: "pw")
        var unlocked = try await store.unlock(relocked, with: key)
        // Another Mac gives it a colour.
        try ("---\ncolor: red\n" + (try readString(url)).dropFirst(4)).write(to: url, atomically: true, encoding: .utf8)

        unlocked.body = "# Old\nmore"
        let saved = try await store.save(unlocked)
        #expect(try folder.markdownFiles().count == 1, "merged, no conflict copy")
        #expect(saved.text["tags"] == "x" && saved.text["color"] == "red")
        let opened = try NoteText(parsing: try readString(url)).opened(with: lock)
        #expect(opened["tags"] == "x" && opened["color"] == "red" && opened.body == "# Old\nmore")
    }

    /// An unlock of a version read from disk under another password that lands before the base takes it
    /// (`acceptDiskVersion`): the base's own block does not open with that key and stays sealed, and a save over a
    /// further change made elsewhere loses neither side.
    @Test func anUnlockBeforeTheBaseTakesAVersionUnderAnotherPasswordLosesNothing() async throws {
        let note = try await encryptedNote("# Diary\none\ntwo", tags: "x")
        let locked = try await store.lock(note)
        let other = storeOnAnotherMac()
        let otherLock = NoteCipher.newLock(password: "other", rounds: 1_000)
        var theirs = try await other.changeLock(
            try await other.unlock(try await other.open(note.url), with: lock), to: otherLock, hint: nil)
        let shown = try #require(try await store.reloadIfChanged(locked))  // shown locked, not yet the base
        var unlocked = try await store.unlock(shown, with: otherLock)
        theirs.body = "# Diary\none\ntwo\nthree"
        _ = try await other.save(theirs)

        unlocked.body = "# Diary\nONE\ntwo"
        _ = try await store.save(unlocked)
        let texts = try folder.markdownFiles().map { try NoteText(parsing: readString($0)).opened(with: otherLock) }
        #expect(texts.contains { $0.body.hasPrefix("# Diary\nONE\ntwo") }, "ours")
        #expect(texts.contains { $0.body.hasSuffix("two\nthree") }, "theirs")
        #expect(texts.allSatisfy { $0["tags"] == "x" })
    }

    @Test func aChangeOnDiskToTheInnerFrontmatterMerges() async throws {
        var note = try await encryptedNote("# Diary\none\ntwo\nthree", tags: "x")
        let other = storeOnAnotherMac()
        var theirs = try await other.unlock(try await other.open(note.url), with: lock)
        theirs.text["tags"] = "y"
        theirs.body = "# Diary\none\ntwo\nTHREE"
        _ = try await other.save(theirs)

        note.body = "# Diary\nONE\ntwo\nthree"
        let saved = try await store.save(note)
        #expect(saved.text["tags"] == "y" && saved.body == "# Diary\nONE\ntwo\nTHREE")
        #expect(try folder.markdownFiles().count == 1, "merged, no conflict copy")
        let file = NoteText(parsing: try readString(note.url))
        #expect(file["tags"] == nil)
        let opened = try file.opened(with: lock)
        #expect(opened["tags"] == "y" && opened.body == "# Diary\nONE\ntwo\nTHREE")
    }

    @Test func aPinOnALockedVersion3NoteKeepsTheInnerLines() async throws {
        let note = try await encryptedNote("# Diary\nsecret", tags: "x")
        let pinned = try await store.setPinned(true, for: try await store.open(note.url))
        let file = NoteText(parsing: try readString(pinned.url))
        #expect(file["pinned"] == "true" && file["tags"] == nil)
        let unlocked = try await store.unlock(pinned, with: lock)
        #expect(unlocked.text["tags"] == "x" && unlocked.text["pinned"] == "true")
        #expect(unlocked.body == "# Diary\nsecret")
    }

    /// Lines of the person's own come back as they were, after Leaf's, whether the note was unlocked again in between.
    @Test(arguments: [false, true]) func removingEncryptionWritesTheFrontmatterBack(unlocksAgain: Bool) async throws {
        let id = UUID().uuidString
        let url = folder.notes.appending(path: "Diary.md")
        try FileManager.default.createDirectory(at: folder.notes, withIntermediateDirectories: true)
        let created = "created: 2026-12-06T09:00:00Z"
        try Data("---\ntags: x\n# mine\nid: \(id)\n\(created)\naliases:\n  - d\n---\n# Diary\nsecret".utf8).write(
            to: url)
        var note = try await store.encrypt(try await store.open(url), with: lock, hint: "usual")
        #expect(!(try readString(url)).contains("tags:"))
        if unlocksAgain {
            _ = try await store.lock(note)
            note = try await store.unlock(try await store.open(url), with: lock)
        }
        _ = try await store.removeEncryption(note)
        #expect(
            try readString(url) == "---\nid: \(id)\n\(created)\ntags: x\n# mine\naliases:\n  - d\n---\n# Diary\nsecret")
    }

    /// An unlock taken back leaves the file's sealed text as the base, with no line of the person's own in the store: a
    /// pin of the locked note then merges with a change made elsewhere.
    @Test func forgetUnlockLeavesTheSealedBase() async throws {
        let note = try await encryptedNote("# Diary\nsecret", tags: "x")
        let locked = try await store.open(note.url)
        _ = try await store.unlock(locked, with: lock)
        await store.forgetUnlock(of: locked)
        var memory = ""
        dump(store, to: &memory)
        #expect(memory.contains("Diary.md"), "the dump reaches the store's state")
        #expect(!memory.contains("tags: x"))
        // Another Mac gives it a colour, far from where the pin goes.
        let file = try readString(note.url)
        try ("---\ncolor: red\n" + file.dropFirst(4)).write(to: note.url, atomically: true, encoding: .utf8)

        let pinned = try await store.setPinned(true, for: locked)
        #expect(try folder.markdownFiles().count == 1, "merged over the sealed base, no conflict copy")
        let text = NoteText(parsing: try readString(pinned.url))
        #expect(text["pinned"] == "true" && text["color"] == "red" && text["tags"] == nil)
        #expect(text.body == locked.body, "byte for byte")
    }

    @Test func aConflictCopyOfAnEncryptedNoteHoldsNoOwnLines() async throws {
        var note = try await encryptedNote("# Diary\none", tags: "x")
        let other = storeOnAnotherMac()
        let otherLock = NoteCipher.newLock(password: "other", rounds: 1_000)
        _ = try await other.changeLock(
            try await other.unlock(try await other.open(note.url), with: lock), to: otherLock, hint: nil)

        note.body = "# Diary\nmine"
        _ = try await store.save(note)
        let files = try folder.markdownFiles()
        #expect(files.count == 2, "two sealed versions are never merged")
        for file in files { #expect(!(try readString(file)).contains("tags:"), "\(file.lastPathComponent)") }
        let copy = try #require(files.first { $0.lastPathComponent.contains("conflict") })
        #expect(try NoteText(parsing: try readString(copy)).opened(with: otherLock)["tags"] == "x")
    }

    // MARK: Ways of opening (ADR-0019)

    @Test func aNoteSealedForTheEnclaveKeepsItsOpeningsOnEverySave() async throws {
        let mac = P256.KeyAgreement.PrivateKey()
        let recipient = try EnclaveRecipient(
            macID: Data(repeating: 1, count: 16), publicKey: mac.publicKey, keyBlob: Data("blob".utf8))
        var note = try await store.encrypt(
            try await store.savedNote("# Diary\nfirst"),
            with: NoteCipher.newLock(password: nil, enclaves: [recipient]), hint: nil)
        for edit in 1...10 {
            note.body = "# Diary\nedit \(edit)"
            note = try await store.save(note)
        }
        let fresh = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let opened = try await fresh.open(note.url)
        #expect(opened.isLocked)
        let key = try NoteCipher.lock(opening: opened.body, on: nil, agreeing: agreeing(with: mac))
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
        let unlocked = try await fresh.unlock(opened, with: key)
        #expect(unlocked.body == "# Diary\nsecret")
        #expect(opened.text[NoteCipher.hintKey] == "h2")
        #expect(opened.text["mood"] == nil && unlocked.text["mood"] == "glad", "the person's line is sealed")
        #expect(try folder.markdownFiles().count == 1, "no conflict copy")
    }

    @Test func aVersion1NoteStillOpensAndStaysVersion1() async throws {
        let version1 = NoteCipher.version1Lock(password: "pw", rounds: 1_000)
        var note = try await store.encrypt(try await store.savedNote("# Old\nfirst"), with: version1, hint: nil)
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
        #expect(summary.isEncrypted && summary.preview.isEmpty)
        #expect(try await store.renameToMatchTitle(opened, untitledPrefix: "Untitled").url == url)
        opened.body = "# Typed over it"
        await #expect(throws: NoteStoreError.locked(url)) { try await store.save(opened) }
        #expect(NoteText(parsing: try readString(url)).body == newer)
    }
}
