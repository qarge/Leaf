// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import os

/// A note loaded into memory.
public struct Note: Sendable, Equatable, Identifiable {
    public let id: UUID
    public internal(set) var url: URL
    public internal(set) var text: NoteText
    /// The key of an encrypted note while it is unlocked: `text` holds the whole plain note then, the person's own
    /// frontmatter lines included, and every save seals it.
    public internal(set) var lock: NoteLock? = nil

    /// Encrypted and not unlocked: `body` is the sealed block, which `NoteStore.unlock` opens.
    public var isLocked: Bool { lock == nil && NoteCipher.isSealed(text.body) }
    public var isEncrypted: Bool { lock != nil || isLocked }

    public var body: String {
        get { text.body }
        set { text.body = newValue }
    }

    public var created: Date? {
        text["created"].flatMap { try? Date.ISO8601FormatStyle().parse($0) }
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
    /// build wrote (no key, or `true`), which the sweep does not trust: `finishSealing` writes it again at unlock (final
    /// review, item 1).
    public func plainLinksAreCurrent(notesFolder: URL) -> Bool {
        text[PictureSealing.plainLinksKey] == NoteStore.plainLinks(of: text, notesFolder: notesFolder)
    }
}

public enum NoteStoreError: Error, Equatable {
    /// The file is not valid UTF-8; Leaf does not edit it, so no bytes can be lost in decoding.
    case notUTF8(URL)
    /// Only notes already in the trash can be deleted for good.
    case notInTrash(URL)
    /// Notes move only into the notes folder or one of its notebooks, never the archive, the trash or pictures.
    case notANotebook(URL)
    /// The note is sealed on disk and this would write it in plain text: only `removeEncryption` does that.
    case locked(URL)
    /// A file in the recovery journal cannot be read. It may hold a note's unsaved text, so no note moves until it can
    /// be read, or until someone moves the file out of the journal's folder.
    case unreadableJournalEntry(URL)
    /// The held-back list cannot be read or written now, so a save that would unlink plain originals writes nothing:
    /// an original is never unlinked without a record of it (final review, residual 1).
    case heldBackListUnavailable
    /// The file is in neither this store's notes folder nor its archive, so the store never moves it: a note of
    /// another folder would leave that folder for this one's trash, archive or notebooks.
    case notInStore(URL)
}

extension NoteStoreError: LocalizedError {
    /// The words for a case the person has to act on; the app says the others in its own words. They live in the
    /// app's catalog: `String(localized:)` reads the main bundle.
    public var errorDescription: String? {
        switch self {
        case .unreadableJournalEntry(let file):
            String(
                localized:
                    "A file in Leaf’s recovery journal cannot be read: “\(file.path)”. It may hold a note’s unsaved text, so no note moves until Leaf can read it. Move the file out of that folder, to the Desktop for example, and notes move again.",
                comment: "A move failed; the argument is the full path of the journal file to move away by hand")
        case .notUTF8, .notInTrash, .notANotebook, .locked, .notInStore, .heldBackListUnavailable:
            nil
        }
    }
}

/// A notebook's notes in the trash: a folder of the notebook's name inside it (ADR-0014).
public struct TrashStack: Sendable, Equatable {
    public let url: URL
    /// When the newest of its notes went into the trash.
    public let trashed: Date
    /// The notebook its notes came from, and go back to.
    public var name: String { url.lastPathComponent }
}

/// What became of the plain originals of sealed pictures (whole-note encryption design, 2026-12-06).
public struct PictureRemoval: Sendable, Equatable {
    /// Deleted for good.
    public var removed: [URL] = []
    /// Another note or file names them: they stay.
    public var namedElsewhere: [URL] = []
    /// Could not be checked, or could not be deleted: they stay, remembered when asked, and are removed later.
    public var heldBack: [URL] = []
    /// The version 1 and 2 notes that keep them back: their links cannot be read.
    public var olderNotes: [URL] = []
    /// The held-back list could not take them: they stay, and nothing tries them again (final review, residual 1).
    public var unrecorded: [URL] = []
}

/// An original on the held-back list, which every notes folder served by one recovery folder shares: where it is, and
/// which file it is, so a file that later takes its name is never taken for it (whole-note encryption design,
/// 2026-12-06).
struct HeldBackEntry: Codable, Hashable {
    /// Absolute and standardized.
    var path: String
    var inode: UInt64
    /// The file's creation date, in seconds since 1970.
    var created: Double

    /// The file at `path` as it is now, a link itself and never its target; nil when nothing is there.
    static func current(at path: String) throws -> HeldBackEntry? {
        var status = stat()
        guard lstat(path, &status) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let born = status.st_birthtimespec
        return HeldBackEntry(
            path: path, inode: status.st_ino, created: Double(born.tv_sec) + Double(born.tv_nsec) / 1_000_000_000)
    }

    /// Whether the file at `path` is still this one: false when it is gone, another, or cannot be looked at.
    func isFile(at path: String) -> Bool {
        guard let now = try? Self.current(at: path) else { return false }
        return now.inode == inode && now.created == created
    }
}

/// What happened to a save that was still in the recovery journal at launch.
public enum RecoveryOutcome: Sendable, Equatable {
    /// The save had completed; only the journal entry was left behind.
    case alreadySaved(URL)
    /// The journaled text was written to the note file.
    case restored(URL)
    /// The note file changed elsewhere, so the journaled text was saved as a separate copy.
    case savedAsConflictCopy(URL)
    /// The text could not be written back this time (the folder is not reachable, the file cannot be read). The
    /// entry is kept, under a name later saves never write to, and tried again at the next launch. The URL is the
    /// note's, or the entry's own when the entry itself could not be read.
    case notRecovered(URL)
}

/// Reads and writes notes as Markdown files without ever losing text. See docs/adr/0005-storage.md.
///
/// Every save: (1) recovery journal entry → (2) coordinated safe write that first copies away a version
/// changed by someone else → (3) journal entry deleted.
public actor NoteStore {
    public nonisolated let folder: URL
    public nonisolated let recoveryFolder: URL

    /// The last content hash we read or wrote for each note; `nil` for a note that is not on disk yet.
    private var bases: [UUID: SHA256.Digest?] = [:]
    /// The text of that same version, the common ancestor for a three-way merge.
    private var baseTexts: [UUID: String] = [:]
    /// The version `reloadIfChanged` read last of each note, which becomes the base once the editor shows it
    /// (`acceptDiskVersion`).
    private var pendingDisk: [UUID: DiskVersion] = [:]
    private struct DiskVersion {
        let digest: SHA256.Digest
        /// Its text, opened when the note is unlocked.
        let text: String
        /// Whether the file is sealed.
        let isSealed: Bool
        /// The text of the note `reloadIfChanged` answered with (not the note: it would keep the key).
        let shown: NoteText
        /// The file's text when `text` is that version opened.
        let file: String?
    }
    /// The file's text, as last read or written, while `baseTexts` holds it opened (an unlocked note): `forgetUnlock`
    /// and `lock` make it the base again, so no line the person wrote stays in the store (whole-note encryption design,
    /// 2026-12-06).
    private var sealedTexts: [UUID: String] = [:]
    private var urls: [UUID: URL] = [:]
    /// The notes sealed on disk, as last read or written: `save` never writes one of them in plain text (ADR-0018).
    private var encrypted: Set<UUID> = []
    /// Notes whose entry could not be recovered nor moved aside, so it still has the note's own journal name: the
    /// next journal write moves it first.
    private var unparked: Set<UUID> = []
    /// The launch's recovery could not look at every entry, so any of them may still hold text: until the store
    /// writes a note's entry itself, it moves one found under the note's name aside first.
    private var recoveryIncomplete = false
    /// The notes whose journal entry this store has written: theirs is never an entry a failed recovery left.
    private var journaledHere: Set<UUID> = []
    /// Journal entries written, moved aside or removed after a save, by recovery folder, counted by every store of this
    /// run: the folder opened again makes a new store, and the old one may still save. A sweep that sees the
    /// count change while it looks for links holds every picture back. A count, not the journal folder's time, which
    /// moves in whole seconds on some disks (reviews of the race fix).
    private static let journalChanges = OSAllocatedUnfairLock(initialState: [String: Int]())
    /// The stores opened for each recovery folder in this run. Only the last one removes pictures: an older one walks
    /// the archive it was opened with, and a note the newer one moved into its own goes unread (review of the race
    /// fix, round 3).
    private static let storesOpened = OSAllocatedUnfairLock(initialState: [String: Int]())
    /// This store's recovery folder, as `journalChanges` and `storesOpened` name it.
    private nonisolated let journalKey: String
    /// Which store of its recovery folder this is, counting from 1.
    private nonisolated let opening: Int

    /// This recovery folder's count in `journalChanges`.
    private nonisolated var journalChangeCount: Int {
        Self.journalChanges.withLock { $0[journalKey, default: 0] }
    }

    /// Counts a change of this recovery folder's journal.
    private nonisolated func countJournalChange() {
        Self.journalChanges.withLock { $0[journalKey, default: 0] += 1 }
    }

    /// Whether no store was opened for this recovery folder after this one.
    private nonisolated var isNewestStore: Bool {
        Self.storesOpened.withLock { $0[journalKey] == opening }
    }
    /// The sealed copies of a note's pictures written for a sealed save that failed while its journal entry stayed:
    /// the next launch may write that text back, so they wait until a later save of the note takes its place.
    private var failedSaveCopies: [UUID: [URL]] = [:]

    // File coordination and F_FULLFSYNC block, so they run on our own queue, not the shared thread pool.
    private let queue = DispatchSerialQueue(label: "Leaf.NoteStore")
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Where archived notes go: `Archive` inside the notes folder unless another folder was chosen.
    public nonisolated let archiveFolder: URL
    /// The archive folders used before this one: notes already archived stay where they are (Settings says so), and
    /// may link a picture.
    nonisolated let pastArchives: [URL]
    /// Deleted notes wait here, hidden inside the notes folder so they sync with it, until the trash is emptied.
    public nonisolated var trashFolder: URL { folder.appending(path: ".trash", directoryHint: .isDirectory) }
    /// The plain originals of sealed pictures held back until no note may name them: a JSON array of `HeldBackEntry`,
    /// beside the recovery folder (never in it: recovery lists that folder), so shared by every notes folder. Losing it
    /// only leaves those originals in place (whole-note encryption design, 2026-12-06).
    nonisolated let heldBackList: URL

    /// Reads a note file before it is written over. Tests replace it to make a read fail.
    let readFile: @Sendable (URL) throws -> Data
    /// Sends a picture no note links to any more to the macOS Trash. Tests replace it, to leave the real Trash alone.
    let discardPicture: @Sendable (URL) throws -> Void
    /// When a journal entry was written. Tests replace it to make the date unreadable.
    let entryDate: @Sendable (URL) throws -> Date
    /// Runs after the check for links and before an original of a sealed picture is removed. Tests replace it to change
    /// the file in between.
    let beforeRemovingOriginal: @Sendable (URL) -> Void
    /// Runs as the sweep starts reading the folder for links. Tests replace it to hold the walk up.
    let lookingForLinks: @Sendable () -> Void

    public init(
        folder: URL, recoveryFolder: URL, archiveFolder: URL? = nil, pastArchives: [URL] = [], heldBackList: URL? = nil
    ) {
        self.init(
            folder: folder, recoveryFolder: recoveryFolder, archiveFolder: archiveFolder, pastArchives: pastArchives,
            heldBackList: heldBackList
        ) { try Data(contentsOf: $0) }
    }

    init(
        folder: URL, recoveryFolder: URL, archiveFolder: URL? = nil, pastArchives: [URL] = [],
        heldBackList: URL? = nil, readFile: @escaping @Sendable (URL) throws -> Data,
        discardPicture: @escaping @Sendable (URL) throws -> Void = NoteStore.moveToSystemTrash,
        entryDate: @escaping @Sendable (URL) throws -> Date = NoteStore.modificationDate,
        beforeRemovingOriginal: @escaping @Sendable (URL) -> Void = { _ in },
        lookingForLinks: @escaping @Sendable () -> Void = {}
    ) {
        self.folder = folder
        self.recoveryFolder = recoveryFolder
        let journalKey = recoveryFolder.standardizedFileURL.path
        self.journalKey = journalKey
        opening = Self.storesOpened.withLock { stores in
            stores[journalKey, default: 0] += 1
            return stores[journalKey, default: 0]
        }
        self.archiveFolder = archiveFolder ?? folder.appending(path: "Archive", directoryHint: .isDirectory)
        self.pastArchives = pastArchives
        self.heldBackList =
            heldBackList ?? recoveryFolder.deletingLastPathComponent().appending(path: "Held-back pictures.json")
        self.readFile = readFile
        self.discardPicture = discardPicture
        self.entryDate = entryDate
        self.beforeRemovingOriginal = beforeRemovingOriginal
        self.lookingForLinks = lookingForLinks
    }

    /// A file's modification date; a file system that keeps none throws.
    static func modificationDate(_ url: URL) throws -> Date {
        guard let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
            throw CocoaError(.fileReadUnknown)
        }
        return date
    }

    /// The macOS Trash, under file coordination, so a picture removed by mistake can still be put back.
    static func moveToSystemTrash(_ url: URL) throws {
        var coordinationError: NSError?
        var trashError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) {
            do { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) } catch { trashError = error }
        }
        if let error = coordinationError ?? trashError { throw error }
    }

    // MARK: Notes

    /// A new, empty note in the notes folder, or in `notebook`. Nothing is written until the first `save`.
    public func createNote(untitledPrefix: String, in notebook: URL? = nil, now: Date = Date()) throws -> Note {
        let folder = notebook ?? self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var text = NoteText(body: "")
        let id = UUID()
        text["id"] = id.uuidString
        text["created"] = now.formatted(.iso8601)
        let name = NoteNaming.fileName(title: nil, created: now, untitledPrefix: untitledPrefix)
        let url = NoteNaming.availableURL(for: name, in: folder)
        bases[id] = .some(nil)
        urls[id] = url
        return Note(id: id, url: url, text: text)
    }

    /// Loads a note. A file without an `id` (or with the `id` of another open note, e.g. a Finder
    /// duplicate) gets a fresh one in memory; the file itself is not touched until the next save.
    public func open(_ url: URL) throws -> Note {
        let data = try coordinatedRead(url)
        guard let string = String(validating: data, as: UTF8.self) else { throw NoteStoreError.notUTF8(url) }
        var text = NoteText(parsing: string)
        var id = text["id"].flatMap(UUID.init(uuidString:))
        if let existing = id, let other = urls[existing], !Self.isSameFile(other, url),  // through a link too
            FileManager.default.fileExists(atPath: other.path)
        {
            id = nil
        }
        if id == nil {
            id = UUID()
            text["id"] = id!.uuidString
        }
        if text["created"] == nil {
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            text["created"] = created.formatted(.iso8601)
        }
        bases[id!] = SHA256.hash(data: data)
        baseTexts[id!] = string
        sealedTexts[id!] = nil
        urls[id!] = url
        if NoteCipher.isSealed(text.body) { encrypted.insert(id!) } else { encrypted.remove(id!) }
        return Note(id: id!, url: url, text: text)
    }

    /// Writes the note to disk durably. If the file was changed by someone else since we last read or wrote it,
    /// the two are merged line by line when they touched different lines, and the returned note holds the merged
    /// text; otherwise the other version is first preserved as a conflict copy.
    ///
    /// `originals` are the plain pictures this save unlinks, sealed (`PictureSealing.sealLinks`): they go on the
    /// held-back list once the text is on disk, and never for a save that fails, whose note may still show them
    /// (final review, residual 2). The list is checked first: when it cannot take them, nothing is written
    /// (`NoteStoreError.heldBackListUnavailable`).
    @discardableResult
    public func save(_ note: Note, holdingBack originals: [URL] = []) throws -> Note {
        // An empty editor over a locked note, or a stale copy of it, must not replace the sealed text (ADR-0018).
        if note.lock == nil, encrypted.contains(note.id), !NoteCipher.isSealed(note.body) {
            throw NoteStoreError.locked(urls[note.id] ?? note.url)
        }
        return try writeNote(note, opening: note.lock, holdingBack: originals)
    }

    /// `save` without its guard. `key` opens a sealed version found on disk, so it can be merged.
    private func writeNote(_ note: Note, opening key: NoteLock?, holdingBack originals: [URL] = []) throws -> Note {
        var note = note
        if let known = urls[note.id] { note.url = known }  // the store's URL wins over a copy taken before a rename
        let held = entries(of: originals)
        if !held.isEmpty { try requireHeldBackList() }
        let fileText: String
        (note.text, fileText) = try sealed(note.text, with: note.lock)  // the journal and the file never hold it plain
        let data = Data(fileText.utf8)
        let base = bases[note.id]
        if base == .some(nil), FileManager.default.fileExists(atPath: note.url.path) {
            // A new note whose name was taken meanwhile by an unrelated file.
            note.url = NoteNaming.availableURL(
                for: note.url.lastPathComponent, in: note.url.deletingLastPathComponent())
        }
        // The entry names the originals too: a quit after the write and before the list's leaves them to recovery.
        try writeJournal(
            RecoveryEntry(
                id: note.id, url: note.url, text: fileText, base: base.flatMap { $0 }?.hex,
                held: held.isEmpty ? nil : held))

        let ancestor = baseTexts[note.id]
        var written = data
        var merged: String?
        // A folder removed outside Leaf comes back with the note, so nothing typed is left out of reach (audit DS-15).
        try FileManager.default.createDirectory(
            at: note.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(note.url) { url in
            if let disk = try existingData(at: url), disk != data, base.flatMap({ $0 }) != SHA256.hash(data: disk) {
                // Sealed meanwhile, on another Mac: plain text never goes over it, and stays in the journal instead.
                if key == nil, !NoteCipher.isSealed(note.body),
                    let raw = String(validating: disk, as: UTF8.self), NoteCipher.isSealed(NoteText(parsing: raw).body)
                {
                    throw NoteStoreError.locked(note.url)
                }
                if let text = Self.merge(ancestor: ancestor, ours: note.text, disk: disk, opening: key) {
                    let (marked, file) = try sealed(NoteText(parsing: text), with: note.lock)
                    merged = marked.text
                    written = Data(file.utf8)
                } else {
                    try Self.writeConflictCopy(disk, of: url)
                }
            }
            try Self.safeWrite(written, to: url)
        }
        try? list(held)  // checked a moment ago; not written now, `removeOriginals` tries again and says so
        if let stale = failedSaveCopies.removeValue(forKey: note.id) {  // their text can no longer come back
            removeSealedCopies(stale.filter { !Attachments.names($0.lastPathComponent, in: note.text.text) })
        }
        if let merged { note.text = NoteText(parsing: merged) }
        bases[note.id] = SHA256.hash(data: written)
        baseTexts[note.id] = note.text.text
        sealedTexts[note.id] = note.lock == nil ? nil : String(decoding: written, as: UTF8.self)
        pendingDisk[note.id] = nil
        urls[note.id] = note.url
        if note.isEncrypted { encrypted.insert(note.id) } else { encrypted.remove(note.id) }
        try? FileManager.default.removeItem(at: journalURL(for: note.id))
        countJournalChange()  // also once it ends: another store's sweep may have begun during it
        return note
    }

    /// The note's text as it is written, and the file's text: the note's own, sealed when it carries a key
    /// (`sealing`).
    private func sealed(_ text: NoteText, with key: NoteLock?) throws -> (text: NoteText, file: String) {
        guard let key else { return (text, text.text) }
        let sealing = try Self.sealing(text, with: key, notesFolder: folder)
        return (sealing.marked, sealing.sealed.text)
    }

    /// `text` sealed under `lock`, only Leaf's own frontmatter lines left plain (whole-note encryption design,
    /// 2026-12-06). A version 3 block's `PictureSealing.plainLinksKey` lists the names of the files in `attachments`
    /// that `text` links plain, written again on every write, empty (`plain-links:`) when there are none and left out
    /// when the folder cannot be listed (`plainLinks(of:notesFolder:)`): the sweep cannot read the links in the block,
    /// and keeps the files listed (review of Task 8). A version 3 note without the key, or with an older build's
    /// `true`, is not trusted (final review, item 1). The body is read on its own as well, as the editor reads it: a
    /// frontmatter line can open a code fence that would hide its links (re-review of Task 8). `marked` is `text` with
    /// that list, in the order the sealed text opens to (`NoteText.inOpenedOrder`).
    static func sealing(_ text: NoteText, with lock: NoteLock, notesFolder: URL) throws -> (
        marked: NoteText, sealed: NoteText
    ) {
        guard lock.version == 3 else { return (text, try text.sealed(with: lock, keepingPlain: ownKeys)) }
        var marked = text
        marked[PictureSealing.plainLinksKey] = plainLinks(of: text, notesFolder: notesFolder)
        return (marked.inOpenedOrder(keepingPlain: ownKeys), try marked.sealed(with: lock, keepingPlain: ownKeys))
    }

    /// The `plain-links` value a version 3 write gives `text`: the names `PictureSealing.plainLinkNames` finds in the
    /// body and in the whole text, and those `namesPointedAt` finds in the whole text, sorted and separated by spaces.
    /// A list of one file called `true` is written `./true`, which still names it: `true` alone is an early build's
    /// mark for a list not kept. Nil, the list left out, when the folder of pictures cannot be listed: then no one can
    /// tell what the note names, and the sweep keeps every picture (final review).
    static func plainLinks(of text: NoteText, notesFolder: URL) -> String? {
        let pointed = try? PictureSealing.namesPointedAt(in: text.text, notesFolder: notesFolder)  // nil keeps all
        guard let pointed else { return nil }
        let spans = [text.body, text.text].flatMap { PictureSealing.plainLinkNames(in: $0, notesFolder: notesFolder) }
        let list = Set(spans + pointed).sorted().joined(separator: " ")
        return list == "true" ? "./true" : list
    }

    /// Ours and the version on disk merged over the base, or nil, and the disk's version is kept as a conflict copy
    /// instead. A sealed version is merged as plain text, its own frontmatter lines included, when `key` opens it. Two
    /// sealed bodies are never merged line by line, which would mix two ciphertexts: only where ours left the body as
    /// it was (a pin on a locked note).
    private static func merge(ancestor: String?, ours: NoteText, disk: Data, opening key: NoteLock?) -> String? {
        guard let ancestor, let raw = String(validating: disk, as: UTF8.self) else { return nil }
        var theirs = NoteText(parsing: raw)
        if let key, let opened = try? theirs.opened(with: key) { theirs = opened }
        let sealed = NoteCipher.isSealed(ours.body)
        guard sealed == NoteCipher.isSealed(theirs.body),
            !sealed || NoteText(parsing: ancestor).body == ours.body
        else { return nil }
        // The `plain-links` list is made again from the merged text (`sealing`): left in, two sides that link other
        // files would both change its one line and never merge (review of Task 8).
        func unlisted(_ text: NoteText) -> String {
            guard key?.version == 3 else { return text.text }
            var text = text
            text[PictureSealing.plainLinksKey] = nil
            return text.text
        }
        return TextMerge.merge(
            base: unlisted(NoteText(parsing: ancestor)), ours: unlisted(ours), theirs: unlisted(theirs))
    }

    /// Renames the file to match the note title. Call when the sheet hides or the note is switched,
    /// never while the user is typing. Archived notes keep their dated name.
    public func renameToMatchTitle(_ note: Note, untitledPrefix: String) throws -> Note {
        guard holdsNotesByTitle(note.url.deletingLastPathComponent()) else { return note }
        // Locked, its title cannot be read (and an empty editor's would be none): it keeps its name.
        guard !note.isLocked, note.lock != nil || !encrypted.contains(note.id) else { return note }
        let created = note.created ?? Date()
        let name = NoteNaming.fileName(
            title: NoteNaming.title(of: note.body), created: created, untitledPrefix: untitledPrefix)
        guard !NoteNaming.matches(note.url, fileName: name) else { return note }
        var note = note
        let folder = note.url.deletingLastPathComponent()
        let target = NoteNaming.availableURL(for: name, in: folder, current: note.url)
        guard FileManager.default.fileExists(atPath: note.url.path) else {
            note.url = target  // not saved yet: just pick the new name
            urls[note.id] = target
            return note
        }
        try coordinatedMove(note.url, to: target)
        note.url = target
        urls[note.id] = target
        return note
    }

    /// Moves a saved note into the Archive folder, its name stamped with the day: "Groceries 2026-09-18.md".
    /// The file moves as it is, byte for byte.
    public func archive(_ note: Note, now: Date = Date()) throws -> URL {
        let source = urls[note.id] ?? note.url
        try FileManager.default.createDirectory(at: archiveFolder, withIntermediateDirectories: true)
        let name = NoteNaming.archivedFileName(for: source, date: now)
        let target = NoteNaming.availableURL(for: name, in: archiveFolder)
        try coordinatedMove(source, to: target)
        urls[note.id] = target
        return target
    }

    /// Moves a note file into the trash, keeping its name (with a number if the name is taken there). A note from a
    /// notebook goes into the notebook's stack, a folder of the same name in the trash, so it can go back there
    /// (ADR-0014); any other note lies loose in the trash.
    public func moveToTrash(_ url: URL) throws -> URL {
        let from = url.deletingLastPathComponent()
        let place =
            notebooks().first { Self.isSameFolder($0, from) }
            .map { trashFolder.appending(path: $0.lastPathComponent, directoryHint: .isDirectory) } ?? trashFolder
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let target = NoteNaming.availableURL(for: url.lastPathComponent, in: place)
        let id = id(of: url)
        try coordinatedMove(url, to: target)
        Self.stampTrashDate(on: target)
        if let id { urls[id] = target }
        return target
    }

    /// The extended attribute that records when a note went into the trash. The file's own dates are left alone,
    /// so a note put back keeps its modification date.
    static let trashStampAttribute = "io.github.qarge.Leaf.trashed"

    static func stampTrashDate(on url: URL, now: Date = Date()) {
        let value = String(now.timeIntervalSince1970)
        _ = value.withCString { pointer in
            setxattr(url.path, trashStampAttribute, pointer, strlen(pointer), 0, 0)
        }
    }

    static func trashStamp(of url: URL) -> Date? {
        var buffer = [UInt8](repeating: 0, count: 64)
        let length = getxattr(url.path, trashStampAttribute, &buffer, buffer.count, 0, 0)
        guard length > 0, let seconds = Double(String(decoding: buffer.prefix(length), as: UTF8.self)) else {
            return nil
        }
        return Date(timeIntervalSince1970: seconds)
    }

    /// When a file went into the trash: our stamp, else the date it arrived in the folder, else — on volumes that
    /// keep neither — its modification date.
    static func trashedDate(stamp: Date?, added: Date?, modified: Date?) -> Date? {
        stamp ?? added ?? modified
    }

    private static let trashDateKeys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]

    private static func trashedDate(of url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: Set(trashDateKeys))
        return trashedDate(
            stamp: trashStamp(of: url), added: values?.addedToDirectoryDate, modified: values?.contentModificationDate)
    }

    /// The stacks in the trash, the one trashed into last first.
    public nonisolated func trashStacks() -> [TrashStack] {
        let items =
            (try? FileManager.default.contentsOfDirectory(
                at: trashFolder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return
            items
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .map { stack in
                let dates = Self.noteFiles(in: stack, prefetching: Self.trashDateKeys).compactMap(Self.trashedDate(of:))
                return TrashStack(url: stack, trashed: dates.max() ?? .distantPast)
            }
            .sorted { $0.trashed > $1.trashed }
    }

    /// A folder directly inside the trash.
    private nonisolated func isStack(_ url: URL) -> Bool {
        Self.isSameFolder(url.deletingLastPathComponent(), trashFolder)
    }

    /// Puts a note from the trash back, named after its title. A note from a stack goes into its notebook, made
    /// again when it is gone, or into the notes folder when `intoNotebook` is false; a loose note always goes into
    /// the notes folder. A stack left empty is removed.
    public func restoreFromTrash(_ url: URL, intoNotebook: Bool = true, untitledPrefix: String) throws -> URL {
        let stack = url.deletingLastPathComponent()
        let stacked = isStack(stack)
        let place = stacked && intoNotebook ? try createNotebook(named: stack.lastPathComponent) : folder
        let back = try moveOut(url, into: place, untitledPrefix: untitledPrefix)
        if stacked { _ = try? removeIfEmpty(stack) }
        return back
    }

    /// Puts every note of a stack back into its notebook, made again when it is gone.
    /// - Returns: the notebook.
    public func restoreStack(_ stack: URL, untitledPrefix: String) throws -> URL {
        guard isStack(stack) else { throw NoteStoreError.notInTrash(stack) }
        let notebook = try createNotebook(named: stack.lastPathComponent)
        for note in Self.noteFiles(in: stack) { _ = try moveOut(note, into: notebook, untitledPrefix: untitledPrefix) }
        _ = try? removeIfEmpty(stack)
        return notebook
    }

    /// Puts everything in the trash back: loose notes into the notes folder, each stack into its notebook.
    /// - Returns: how many notes went back.
    @discardableResult
    public func restoreAll(untitledPrefix: String) throws -> Int {
        var restored = 0
        for note in Self.noteFiles(in: trashFolder) {
            _ = try moveOut(note, into: folder, untitledPrefix: untitledPrefix)
            restored += 1
        }
        for stack in trashStacks() {
            restored += Self.noteFiles(in: stack.url).count
            _ = try restoreStack(stack.url, untitledPrefix: untitledPrefix)
        }
        return restored
    }

    /// Deletes a note in the trash (loose or in a stack) for good; a stack left empty goes too, and so do the pictures
    /// no other note links to (ADR-0015). Anything outside the trash is refused.
    public func deleteForever(_ url: URL) throws {
        let text = try remove(url)
        discardPictures(linkedFrom: [text])
    }

    /// Deletes a note file in the trash, and its stack once empty. Returns what the note said, to find its pictures.
    private func remove(_ url: URL) throws -> String {
        let from = url.deletingLastPathComponent()
        guard Self.isSameFolder(from, trashFolder) || isStack(from) else { throw NoteStoreError.notInTrash(url) }
        let text = (try? coordinatedRead(url)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        var coordinationError: NSError?
        var deleteError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
            do { try FileManager.default.removeItem(at: url) } catch { deleteError = error }
        }
        if let error = coordinationError ?? deleteError { throw error }
        if isStack(from) { _ = try? removeIfEmpty(from) }
        return text
    }

    /// The pictures in `attachments` that deleted notes linked to go to the macOS Trash once no file in the notes
    /// folder (notebooks, archive and trash included), the archives or the recovery journal names them (ADR-0015). A
    /// picture another note still links to stays, and so does every picture when that cannot be known for sure.
    private func discardPictures(linkedFrom texts: [String]) {
        let pictures = Attachments.files(linkedFrom: texts, notesFolder: folder)
        guard !pictures.isEmpty else { return }
        guard
            let named = Attachments.stillNamed(
                pictures, inFilesUnder: linkPlaces, journal: recoveryFolder, skipping: Attachments.folder(in: folder))
        else { return }
        for picture in pictures where !named.contains(picture) { try? discardPicture(picture) }
    }

    /// Deletes every note of a stack for good, then the stack, once nothing else is in it.
    public func deleteStack(_ stack: URL) throws {
        guard isStack(stack) else { throw NoteStoreError.notInTrash(stack) }
        var texts: [String] = []
        defer { discardPictures(linkedFrom: texts) }  // one look for links, after every note has gone
        for note in Self.noteFiles(in: stack) { texts.append(try remove(note)) }
    }

    /// Deletes for good the notes that went into the trash before `date` (all of them by default), in stacks too.
    /// - Returns: how many were deleted.
    @discardableResult
    public func emptyTrash(trashedBefore date: Date = .distantFuture) throws -> Int {
        let notes =
            Self.noteFiles(in: trashFolder, prefetching: Self.trashDateKeys)
            + trashStacks().flatMap { Self.noteFiles(in: $0.url, prefetching: Self.trashDateKeys) }
        var texts: [String] = []
        defer { discardPictures(linkedFrom: texts) }
        for url in notes {
            guard let trashed = Self.trashedDate(of: url), trashed < date else { continue }
            texts.append(try remove(url))
        }
        return texts.count
    }

    // MARK: Plain originals of sealed pictures

    /// Deletes for good each of `originals` that no file under the notes folder or the archive names, nor any text
    /// `openTexts` gives (the open notes, which the files cannot show yet), asked again after the walk: not to the
    /// macOS Trash, where a readable copy would defeat the encryption. While any file may name one and cannot be read
    /// (a version 1 or 2 note among them), they all stay, held back and remembered on the list unless `remembers` is
    /// false (whole-note encryption design, 2026-12-06).
    public func removeOriginals(
        _ originals: [URL], keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String],
        remembers: Bool = true
    ) async -> PictureRemoval {
        // Each original as it is before the check: only that file is removed. Remembered, every one is on the list
        // before any is removed, so a quit midway leaves a record the next retry finishes; afterwards the list keeps
        // only those still held back (review of Task 8). One that cannot be looked at now only stays in place, and so
        // does every one when the list cannot take them: none is removed with no record (final review, item 3).
        let entries = entries(of: originals)
        let listed = remembers && (try? list(entries)) != nil
        var removal = await sweep(
            originals, keepingThoseNamedIn: openTexts, heldAs: remembers && !listed ? [] : entries)
        if listed {
            let stillHeld = Set(removal.heldBack.map(\.standardizedFileURL.path))
            settle(Set(entries.filter { !stillHeld.contains($0.path) }))
        } else if remembers {
            (removal.unrecorded, removal.heldBack, removal.olderNotes) = (removal.heldBack, [], [])
        }
        return removal
    }

    /// After a sealed save that failed: removes the sealed `copies` its pictures were written to, which only its text
    /// links, once nothing can write that text: no journal entry of the note waits. One waits when the write itself
    /// failed, and the next launch may write it back: they wait with it, until a later save of the note replaces it
    /// (Task 7's review).
    public func discardSealedCopies(_ copies: [URL], of note: Note) {
        guard !copies.isEmpty else { return }
        if hasJournalEntry(for: note.id) {
            failedSaveCopies[note.id, default: []] += copies
        } else {
            removeSealedCopies(copies)
        }
    }

    /// Deletes each sealed copy that is still a regular file in `attachments`.
    private func removeSealedCopies(_ copies: [URL]) {
        for copy in copies {
            try? coordinatedWrite(copy, options: .forDeleting) { url in  // one left is unreadable without its key
                guard isOriginal(url) else { throw CocoaError(.fileNoSuchFile) }
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Throws `heldBackListUnavailable` unless the list can take entries now: it can be read (or there is none yet),
    /// and the file, or the folder it is written in, can be written. The app asks before it seals a note's pictures at
    /// a switch or a hide: a save that holds originals back would be refused, and the copies thrown away, every time
    /// (review of group A).
    public func requireHeldBackList() throws {
        let manager = FileManager.default
        let folder = heldBackList.deletingLastPathComponent()
        do {
            _ = try Self.listChange.withLockUnchecked { try heldBackEntries() }
        } catch {
            throw NoteStoreError.heldBackListUnavailable
        }
        for place in [heldBackList, folder] where manager.fileExists(atPath: place.path) {
            guard manager.isWritableFile(atPath: place.path) else { throw NoteStoreError.heldBackListUnavailable }
        }
    }

    /// Each regular file of `originals` in `attachments` as it is now; one that cannot be looked at is left out.
    private func entries(of originals: [URL]) -> [HeldBackEntry] {
        originals.filter(isOriginal).compactMap { try? HeldBackEntry.current(at: $0.standardizedFileURL.path) }
    }

    /// Runs the same check on this notes folder's originals on the list, each still the file that was held back, and
    /// removes what now passes. Called whenever a note is upgraded, deleted forever or leaves the folder (whole-note
    /// encryption design, 2026-12-06).
    @discardableResult
    public func retryHeldBack(keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String]) async
        -> PictureRemoval
    {
        let read = try? Self.listChange.withLockUnchecked { try heldBackEntries() }  // unreadable: it waits
        guard let listed = read else { return PictureRemoval() }
        let attachments = Attachments.folder(in: folder)
        var settled: Set<HeldBackEntry> = []
        var same: [HeldBackEntry] = []
        // Another notes folder's entries are not this store's to judge: they stay as they are.
        for entry in listed where Backups.isInside(URL(filePath: entry.path), attachments) {
            do {
                // Gone, or another file under its name (the original went some other way): it leaves the list.
                if try HeldBackEntry.current(at: entry.path) == entry {
                    same.append(entry)
                } else {
                    settled.insert(entry)
                }
            } catch {
                continue  // cannot be looked at now: it stays listed, for a later try
            }
        }
        let removal = await sweep(same.map { URL(filePath: $0.path) }, keepingThoseNamedIn: openTexts, heldAs: same)
        // Removed, named by another note (its picture now), or not a file to remove at all: it leaves the list.
        let stillHeld = Set(removal.heldBack.map(\.standardizedFileURL.path))
        for entry in same where !stillHeld.contains(entry.path) { settled.insert(entry) }
        settle(settled)
        return removal
    }

    /// After a Remove Encryption whose write failed: deletes for good the plain `pictures` unsealing wrote for `note`,
    /// but only while nothing can link them: the note's file is still sealed, and no journal entry of the note waits,
    /// whose plain text the next launch would put back with their names in it (review of Task 7). Answers those kept.
    public func removeWrittenBack(_ pictures: [URL], of note: Note) -> [URL] {
        guard !pictures.isEmpty, !hasJournalEntry(for: note.id),
            let disk = try? coordinatedRead(urls[note.id] ?? note.url),  // gone or unreadable: they stay
            NoteCipher.isSealed(NoteText(parsing: String(decoding: disk, as: UTF8.self)).body)
        else { return pictures }
        return pictures.filter { picture in
            do {
                try coordinatedWrite(picture, options: .forDeleting) { url in
                    guard isOriginal(url) else { throw CocoaError(.fileNoSuchFile) }  // not the file written
                    try FileManager.default.removeItem(at: url)
                }
                return false
            } catch {
                return true
            }
        }
    }

    /// Whether the journal holds an entry of the note, its own or one set aside, as recovery reads them: by the id its
    /// name begins with, or the one it holds. A journal that cannot be listed, or an entry that cannot be read, may
    /// hold one (final review); a file that does not decode is no entry.
    private func hasJournalEntry(for id: UUID) -> Bool {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: recoveryFolder, includingPropertiesForKeys: nil)
        else { return FileManager.default.fileExists(atPath: recoveryFolder.path) }
        return files.contains { file in
            guard !file.lastPathComponent.hasPrefix(id.uuidString) else { return true }
            guard file.pathExtension == "json" else { return false }
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch CocoaError.fileReadNoSuchFile {
                return false  // its save finished since the listing
            } catch {
                return true
            }
            return (try? JSONDecoder().decode(RecoveryEntry.self, from: data))?.id == id  // none: no entry
        }
    }

    /// Sorts `originals` into removed, named elsewhere and held back. Only a regular file in `attachments` is ever
    /// looked at, judged on the file itself and never on a link's target: the list is a file anyone can edit. An
    /// original with an entry (`entries`, read before the check) is removed only while it is still that file.
    private func sweep(
        _ originals: [URL], keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String],
        heldAs entries: [HeldBackEntry]
    ) async -> PictureRemoval {
        let held = Dictionary(entries.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        let texts = await openTexts()
        var removal = PictureRemoval()
        var seen: Set<String> = []
        var unnamed: [URL] = []
        for original in originals
        where isOriginal(original) && seen.insert(original.standardizedFileURL.resolvingSymlinksInPath().path).inserted
        {
            if texts.contains(where: { Attachments.names(original.lastPathComponent, in: $0) }) {
                removal.namedElsewhere.append(original)
            } else {
                unnamed.append(original)
            }
        }
        guard !unnamed.isEmpty else { return removal }
        // A save meanwhile may write a note the walk has passed, and let go of its editor before the open texts are
        // read again; a failed one leaves its entry, unread. A newer store may have moved a note out of this one's
        // places (reviews of the race fix).
        let changes = journalChangeCount
        let (found, olderNotes) = await lookForLinks(to: unnamed)
        guard let named = found else {
            removal.heldBack = unnamed
            removal.olderNotes = olderNotes
            return removal
        }
        // Read again: a link pasted into an open note during the walk keeps its picture (final review).
        let textsNow = await openTexts()
        guard journalChangeCount == changes, isNewestStore else {
            removal.heldBack = unnamed
            return removal
        }
        for original in unnamed {
            guard !named.contains(original),
                !textsNow.contains(where: { Attachments.names(original.lastPathComponent, in: $0) })
            else {
                removal.namedElsewhere.append(original)
                continue
            }
            // Which file it was could not be read before the check: it stays in place.
            guard let entry = held[original.standardizedFileURL.path] else {
                removal.heldBack.append(original)
                continue
            }
            beforeRemovingOriginal(original)
            do {
                try coordinatedWrite(original, options: .forDeleting) { url in
                    // Changed since it was checked: no longer a regular file in `attachments`, or another file in its
                    // place while the folder was read.
                    guard isOriginal(url), entry.isFile(at: url.path) else { throw CocoaError(.fileNoSuchFile) }
                    try FileManager.default.removeItem(at: url)
                }
                removal.removed.append(original)
            } catch {
                // Tried again later while it is still a regular file in `attachments` and the file checked; anything
                // else is left alone.
                if isOriginal(original), entry.isFile(at: original.path) { removal.heldBack.append(original) }
            }
        }
        return removal
    }

    /// `Attachments.stillNamed` over the notes folder, the archives and the recovery journal, and the older encrypted
    /// notes when it cannot tell: off the store's queue, since it reads every file, so a save never waits for it
    /// (review of Task 8).
    @concurrent
    private nonisolated func lookForLinks(to pictures: [URL]) async -> (named: Set<URL>?, olderNotes: [URL]) {
        guard
            let named = Attachments.stillNamed(
                pictures, inFilesUnder: linkPlaces, journal: recoveryFolder, skipping: Attachments.folder(in: folder),
                trustingVersion3: true, walking: lookingForLinks)
        else { return (nil, olderEncryptedNotes()) }
        return (named, [])
    }

    /// The folders whose files may link a picture: the notes folder, and each archive that lies elsewhere, the one in
    /// use and those used before (review of the race fix, round 4).
    private nonisolated var linkPlaces: [URL] {
        var places = [folder]
        for archive in [archiveFolder] + pastArchives
        where !places.contains(where: { Backups.isInside(archive, $0) }) && Self.mayHoldNotes(archive) {
            places.append(archive)
        }
        return places
    }

    /// Whether an archive folder may hold notes. One not made yet, in a folder that is there, holds nothing; one whose
    /// folder is missing too may be on a disk that is not there now, and is read as one that cannot be (Task 6's
    /// review). So is one Leaf cannot look at, and one under `/Volumes`, where a disk not mounted leaves nothing or an
    /// empty mount point (review of group A).
    private nonisolated static func mayHoldNotes(_ archive: URL) -> Bool {
        let manager = FileManager.default
        var isFolder: ObjCBool = false
        do {
            _ = try manager.attributesOfItem(atPath: archive.path)  // a link too, even to a disk not there now
        } catch CocoaError.fileReadNoSuchFile {
            if !Backups.isInside(archive, URL(filePath: "/Volumes")),
                manager.fileExists(atPath: archive.deletingLastPathComponent().path, isDirectory: &isFolder),
                isFolder.boolValue
            {
                return false
            }
        } catch {
            // There, but Leaf may not look at it: read as a folder that cannot be read, so every picture stays.
        }
        return true
    }

    /// Whether `url` is a regular file inside `attachments`, not a link: the only kind of file removed as an original.
    private nonisolated func isOriginal(_ url: URL) -> Bool {
        let attachments = Attachments.folder(in: folder)
        let type = try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        return type == .typeRegular && Backups.isInside(url, attachments) && !Self.isSameFolder(url, attachments)
    }

    /// The sealed notes an older build wrote, in the notes folder, its notebooks, the trash and its stacks, and the
    /// archives, the one in use and those used before: of version 1 or 2, or of version 3 without a `plain-links` list
    /// this build trusts. One unlock each lets Leaf finish (one in an archive used before is named all the same).
    private nonisolated func olderEncryptedNotes() -> [URL] {
        let places = [folder, trashFolder, archiveFolder] + pastArchives + notebooks() + trashStacks().map(\.url)
        return places.flatMap { Self.noteFiles(in: $0) }.filter { note in
            guard let data = try? Data(contentsOf: note) else { return false }  // only names the notes it could read
            let text = NoteText(parsing: String(decoding: data, as: UTF8.self))
            let version = NoteCipher.version(of: text.body)
            return version == 1 || version == 2 || (version == 3 && !Attachments.listsItsPlainLinks(text))
        }
    }

    /// The entries on the held-back list, none when there is no list. Throws when it exists and cannot be read: its
    /// entries may still be needed, so it is never written over (final review, item 3). One that reads but does not
    /// decode is set aside whole, beside it, and a new list starts: left in place, it would keep every later picture
    /// from being sealed (final review, residual 1). Called holding `listChange`: unheld, it could set aside a list
    /// another store has just written anew (review of group A).
    private func heldBackEntries() throws -> [HeldBackEntry] {
        let data: Data
        do {
            data = try Data(contentsOf: heldBackList)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        do {
            return try JSONDecoder().decode([HeldBackEntry].self, from: data)
        } catch {
            let name = heldBackList.deletingPathExtension().lastPathComponent + " (damaged).json"
            let aside = NoteNaming.availableURL(for: name, in: heldBackList.deletingLastPathComponent())
            try FileManager.default.moveItem(at: heldBackList, to: aside)
            return []
        }
    }

    /// Writes the held-back list, or removes it when it would be empty.
    private func writeHeldBack(_ entries: [HeldBackEntry]) throws {
        guard !entries.isEmpty else {
            do { try FileManager.default.removeItem(at: heldBackList) } catch CocoaError.fileNoSuchFile {}
            return
        }
        try FileManager.default.createDirectory(
            at: heldBackList.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.safeWrite(JSONEncoder().encode(entries), to: heldBackList)
    }

    /// Puts `entries` on the list beside those already there.
    private func list(_ entries: [HeldBackEntry]) throws {
        guard !entries.isEmpty else { return }
        try Self.listChange.withLockUnchecked {
            let listed = try heldBackEntries()
            let added = entries.filter { !listed.contains($0) }
            if !added.isEmpty { try writeHeldBack(listed + added) }
        }
    }

    /// Takes `settled` off the list, read again: another sweep may have changed it while this one read the folder. A
    /// list that cannot be read or written keeps them: an entry only waits, and a retry drops it once its file is gone.
    private func settle(_ settled: Set<HeldBackEntry>) {
        guard !settled.isEmpty else { return }
        Self.listChange.withLockUnchecked {
            guard let listed = try? heldBackEntries() else { return }  // unreadable: they wait, as said above
            try? writeHeldBack(listed.filter { !settled.contains($0) })  // as above
        }
    }

    /// Held while a store reads and writes the held-back list: a store for each notes folder shares the one list, as
    /// when the folder changes during a sweep, and neither may write over the other's entries (final review).
    // ponytail: one lock for every list in the process; one per list file if tests or folders ever contend on it
    private static let listChange = OSAllocatedUnfairLock()

    /// Moves an archived note back to the notes folder, named after its title again.
    public func unarchive(_ url: URL, untitledPrefix: String) throws -> URL {
        try moveOut(url, into: folder, untitledPrefix: untitledPrefix)
    }

    /// Moves a note out of the archive or the trash into `place`, named after its title again.
    private func moveOut(_ url: URL, into place: URL, untitledPrefix: String) throws -> URL {
        try requireHeld(url)  // before the note is opened or renewed: nothing of another folder is touched
        let name: String
        var opened: Note?
        do {
            let note = try open(url)
            // A locked note's title cannot be read: it keeps its name, like a file that is not text.
            name =
                note.isLocked
                ? url.lastPathComponent
                : NoteNaming.fileName(
                    title: NoteNaming.title(of: note.body), created: note.created ?? Date(),
                    untitledPrefix: untitledPrefix)
            opened = note
        } catch {
            // Not text Leaf can read, or not readable at all: it keeps its own name, and still moves (audit DS-13).
            name = url.lastPathComponent
        }
        // A self-deleting note put back gets its whole period again, or the next check would trash it at once. It is
        // renewed where it is, before it moves: one that cannot be renewed stays, and the caller hears why.
        if let note = opened, SelfDelete.period(of: note.text) != nil {
            _ = try changeOwnKeys(of: note) { SelfDelete.renewed($0, today: Date()) }
        }
        let target = NoteNaming.availableURL(for: name, in: place)
        try coordinatedMove(url, to: target)
        // Out of the trash, the note forgets when it went in (review RV-6).
        removexattr(target.path, Self.trashStampAttribute, 0)
        if let opened { urls[opened.id] = target }
        return target
    }

    /// Removes a folder once nothing but Finder's `.DS_Store` is left in it.
    /// - Returns: false when something else kept it.
    @discardableResult
    private func removeIfEmpty(_ folder: URL) throws -> Bool {
        let left = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        guard left.allSatisfy({ $0.lastPathComponent == ".DS_Store" }) else { return false }
        var coordinationError: NSError?
        var deleteError: Error?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forDeleting, error: &coordinationError) {
            do { try FileManager.default.removeItem(at: $0) } catch { deleteError = error }
        }
        if let error = coordinationError ?? deleteError { throw error }
        return true
    }

    /// The note as it is now on disk, if the file changed since we last read or wrote it.
    /// Returns `nil` when unchanged or deleted. Only reload into the editor when there are no unsaved edits, then
    /// call `acceptDiskVersion`; if the editor could not take it, just save, which merges or keeps a conflict copy.
    /// An unlocked note comes back unlocked, its new version opened with its key (which throws when another password
    /// sealed it); a locked one comes back locked.
    public func reloadIfChanged(_ note: Note) throws -> Note? {
        guard FileManager.default.fileExists(atPath: note.url.path) else { return nil }
        let data = try coordinatedRead(note.url)
        let digest = SHA256.hash(data: data)
        guard bases[note.id].flatMap({ $0 }) != digest else { return nil }
        guard let string = String(validating: data, as: UTF8.self) else { throw NoteStoreError.notUTF8(note.url) }
        var disk = NoteText(parsing: string)
        let sealed = NoteCipher.isSealed(disk.body)
        var lock: NoteLock?
        if sealed, let key = note.lock {
            disk = try disk.opened(with: key)
            lock = key
        }
        var text = disk
        text["id"] = note.id.uuidString
        if text["created"] == nil { text["created"] = note.text["created"] }
        pendingDisk[note.id] = DiskVersion(
            digest: digest, text: disk.text, isSealed: sealed, shown: text, file: lock == nil ? nil : string)
        return Note(id: note.id, url: note.url, text: text, lock: lock)
    }

    /// Summaries of the notes in `folder` (the notes folder unless given; not subfolders or hidden files), unsorted.
    /// It reads files only and needs nothing of the store's state, so it runs off the store's queue: a save never
    /// waits behind a scan of the whole folder (audit CP-3). Files are replaced atomically, so each read sees
    /// either the old or the new version.
    // ponytail: reads every file each time; a cache keyed by modification date would serve large folders.
    @concurrent
    public nonisolated func summaries(in folder: URL? = nil) async -> [NoteSummary] {
        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey]
        return Self.noteFiles(in: folder ?? self.folder, prefetching: keys).compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), let data = try? Data(contentsOf: url)
            else { return nil }
            let modified = values.contentModificationDate ?? Date()
            let text = String(validating: data, as: UTF8.self).map(NoteText.init(parsing:)) ?? NoteText(body: "")
            return NoteSummary(
                url: url, text: text, fileCreated: values.creationDate ?? modified, fileModified: modified)
        }
    }

    /// Every note outside the archive and the trash: the notes folder's own, then each notebook's.
    @concurrent
    public nonisolated func allSummaries() async -> [NoteSummary] {
        var all = await summaries()
        for notebook in notebooks() { all += await summaries(in: notebook) }
        return all
    }

    // MARK: Encryption (ADR-0018)

    /// Encrypts the note under `key` (`NoteCipher.newLock`) and saves it sealed; it stays unlocked in memory. The hint
    /// goes into the frontmatter on one line, where it can be read without the password.
    public func encrypt(_ note: Note, with key: NoteLock, hint: String?, holdingBack originals: [URL] = []) throws
        -> Note
    {
        var note = note
        note.lock = key
        note.text[NoteCipher.hintKey] = Self.oneLine(hint)
        return try save(note, holdingBack: originals)
    }

    /// Writes an unlocked note sealed under `key` (`NoteCipher.changingPassword`) with its new hint; a version on disk
    /// is opened with the note's old key for the merge. It stays unlocked in memory, under `key`.
    public func changeLock(_ note: Note, to key: NoteLock, hint: String?, holdingBack originals: [URL] = []) throws
        -> Note
    {
        guard let old = note.lock else { throw NoteStoreError.locked(note.url) }
        var changed = note
        changed.lock = key
        changed.text[NoteCipher.hintKey] = Self.oneLine(hint)
        return try writeNote(changed, opening: old, holdingBack: originals)
    }

    /// A hint on one line, or nil when nothing is left of it.
    private static func oneLine(_ hint: String?) -> String? {
        let hint = hint?.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return hint?.isEmpty == false ? hint : nil
    }

    /// Opens a locked note with its key (`NoteCipher.lock(opening:password:)`), so it can be shown and edited. The note
    /// comes back under `key.sealingWhole`, so a version 2 note is sealed whole from its next save on; a version 1 note
    /// keeps its key, and its frontmatter plain (whole-note encryption design, 2026-12-06).
    public func unlock(_ note: Note, with key: NoteLock) throws -> Note {
        var unlocked = note
        unlocked.text = try note.text.opened(with: key)
        unlocked.lock = key.sealingWhole ?? key
        // The base is the file's own version, opened: the version the merge's change check names, without the lines
        // `open` added in memory (an id). Its plain lines go only with its own block, never with the note's: a block
        // sealed anew (`Note.locked`) may hold lines the file has plain, and both together would hold them twice. A
        // block this key does not open stays sealed, so a merge keeps a copy rather than guess. The file's text is kept
        // for when the note locks again. A plain base is already opened, or was written plain since (Remove
        // Encryption): then the file is not counted as sealed again, or every save of the plain note would be refused
        // (whole-note encryption design, 2026-12-06).
        let file = baseTexts[note.id] ?? note.text.text
        let base = NoteText(parsing: file)
        if NoteCipher.isSealed(base.body) {
            encrypted.insert(note.id)
            if let opened = try? base.opened(with: key) {
                baseTexts[note.id] = opened.text
                sealedTexts[note.id] = file
            }
        }
        return unlocked
    }

    /// Takes back an unlock whose note never showed (the sheet hid, or another note came, while it ran), or the unlock
    /// of a note the sheet has locked again (`Note.locked`): the plain text leaves the store, and the base is again
    /// the file's sealed text (`lockedBase`). A version read from disk and not shown goes too: its plain text is in it,
    /// and the base it would replace stays, so the next `reloadIfChanged` reads the file again.
    public func forgetUnlock(of locked: Note) {
        pendingDisk[locked.id] = nil
        // A save since the unlock (a pin of the locked note) left a sealed base already, and a plain version read from
        // disk meanwhile (the encryption taken away elsewhere) is the base it should be: neither keeps a sealed text.
        guard NoteCipher.isSealed(locked.body), encrypted.contains(locked.id),
            let file = sealedTexts.removeValue(forKey: locked.id)
        else { return }
        baseTexts[locked.id] = Self.lockedBase(file, showing: locked)
    }

    /// The note locked again: sealed with its key, the plain text and the key gone from the store. Save it first; a
    /// save of the locked note changes only its frontmatter.
    public func lock(_ note: Note) throws -> Note {
        guard note.lock != nil else { return note }
        let locked = try note.locked(notesFolder: folder)
        if let file = sealedTexts.removeValue(forKey: note.id) {
            baseTexts[note.id] = Self.lockedBase(file, showing: locked)
        }
        pendingDisk[note.id] = nil  // a version read from disk and not shown, as in `forgetUnlock`
        return locked
    }

    /// The base of a note locked again: the file's text as last read or written, with the block `locked` holds when
    /// both have the same plain lines. `Note.locked` seals anew, and a pin of it merges only over its own block; a
    /// note whose lines go inside only now (a version 2 note not saved since its unlock) keeps the file's block, so a
    /// change made elsewhere is kept as a conflict copy rather than merged over lines it never had (whole-note
    /// encryption design, 2026-12-06).
    private static func lockedBase(_ file: String, showing locked: Note) -> String {
        var base = NoteText(parsing: file)
        if base.frontmatter == locked.text.frontmatter { base.body = locked.body }
        return base.text
    }

    /// Writes an unlocked note in plain text again, without its hint or the `plain-links` list: Leaf's frontmatter
    /// lines first, then the person's, as an unlock gives them (whole-note encryption design, 2026-12-06).
    public func removeEncryption(_ note: Note) throws -> Note {
        guard let key = note.lock else { return note }
        var plain = note
        plain.text = try note.text.sealed(with: key, keepingPlain: Self.ownKeys).opened(with: key)
        plain.lock = nil
        plain.text[NoteCipher.hintKey] = nil
        plain.text[PictureSealing.plainLinksKey] = nil
        return try writeNote(plain, opening: key)
    }

    // MARK: Notebooks

    /// `note` at the place the store knows its file to be, after a move made through the store.
    public func current(_ note: Note) -> Note {
        var note = note
        if let known = urls[note.id] { note.url = known }
        return note
    }

    /// The notebooks: folders directly inside the notes folder, sorted by name. Hidden folders (the trash), the
    /// pictures' `attachments` folder and the archive are not notebooks.
    public nonisolated func notebooks() -> [URL] {
        let items = Self.items(in: folder, prefetching: [.isDirectoryKey, .isPackageKey])
        return
            items
            .filter { url in
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                return values?.isDirectory == true && values?.isPackage != true
                    && url.lastPathComponent != Attachments.folderName && !Self.isSameFolder(url, archiveFolder)
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Whether `notebook` is where this folder keeps its notebooks, directly inside it, even when it was deleted
    /// meanwhile. One of another notes folder, nested in this one or holding it, is not.
    public nonisolated func holdsNotebook(_ notebook: URL) -> Bool {
        Self.isSameFolder(notebook.deletingLastPathComponent(), folder)
    }

    /// Makes a notebook, or answers the one of that name that is already there.
    public func createNotebook(named name: String) throws -> URL {
        let fileName = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: "Notebook")
        let url = folder.appending(path: (fileName as NSString).deletingPathExtension, directoryHint: .isDirectory)
        guard url.lastPathComponent != Attachments.folderName, !Self.isSameFolder(url, archiveFolder) else {
            throw NoteStoreError.notANotebook(url)
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Gives a notebook a new name. Its notes move with it, so the notes open in Leaf and any journal entries
    /// follow them. A name another folder already has is refused; a new spelling of its own name ("Work" to
    /// "work") is a rename, also on a volume that ignores letter case.
    public func renameNotebook(_ notebook: URL, to name: String) throws -> URL {
        guard notebooks().contains(where: { Self.isSameFolder($0, notebook) }) else {
            throw NoteStoreError.notANotebook(notebook)
        }
        let fileName = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: "Notebook")
        let target = folder.appending(path: (fileName as NSString).deletingPathExtension, directoryHint: .isDirectory)
        guard target.lastPathComponent != Attachments.folderName, !Self.isSameFolder(target, archiveFolder) else {
            throw NoteStoreError.notANotebook(target)
        }
        // Resolving a path spells it as the disk does, so only the name itself tells a new spelling apart.
        if Self.isSameFolder(target, notebook),
            target.lastPathComponent == notebook.resolvingSymlinksInPath().lastPathComponent
        {
            return notebook
        }
        try coordinatedMove(notebook, to: target)
        for (id, url) in urls where Self.isSameFolder(url.deletingLastPathComponent(), notebook) {
            urls[id] = target.appending(path: url.lastPathComponent)
        }
        return target
    }

    /// Deletes a notebook: its notes move into the notes folder (`keepingNotes`) or go to the trash as its stack,
    /// then the folder goes, once nothing else is in it.
    /// - Returns: false when other files (not notes) kept the folder.
    @discardableResult
    public func deleteNotebook(_ notebook: URL, keepingNotes: Bool) throws -> Bool {
        guard notebooks().contains(where: { Self.isSameFolder($0, notebook) }) else {
            throw NoteStoreError.notANotebook(notebook)
        }
        for note in Self.noteFiles(in: notebook) {
            _ = keepingNotes ? try move(note, toNotebook: nil) : try moveToTrash(note)
        }
        return try removeIfEmpty(notebook)
    }

    /// Moves a note into a notebook, or back into the notes folder itself (`notebook` nil), keeping its name (with
    /// a number when the name is taken). The file moves byte for byte, like archiving.
    public func move(_ url: URL, toNotebook notebook: URL?) throws -> URL {
        let target = notebook ?? folder
        guard holdsNotesByTitle(target) else { throw NoteStoreError.notANotebook(target) }
        if Self.isSameFolder(url.deletingLastPathComponent(), target) { return url }
        let destination = NoteNaming.availableURL(for: url.lastPathComponent, in: target)
        let id = id(of: url)
        try coordinatedMove(url, to: destination)
        if let id { urls[id] = destination }
        return destination
    }

    /// The id of the note the store knows at `url`. Asked before a move: once the file is gone, its path no longer
    /// resolves, and `/var/…` and `/private/var/…` would not be taken for the same place.
    private func id(of url: URL) -> UUID? {
        urls.first { Self.isSameFile($0.value, url) }?.key
    }

    /// The notes folder or one of its notebooks: the places whose notes are named after their titles.
    nonisolated func holdsNotesByTitle(_ folder: URL) -> Bool {
        Self.isSameFolder(folder, self.folder) || notebooks().contains { Self.isSameFolder($0, folder) }
    }

    /// The notes in a folder: regular `.md` files at the top level, hidden files skipped.
    public static func noteFiles(in folder: URL, prefetching keys: [URLResourceKey] = []) -> [URL] {
        items(in: folder, prefetching: keys + [.isRegularFileKey]).filter {
            $0.pathExtension.lowercased() == "md"
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        }
    }

    /// The items of `folder`, hidden ones left out, listed through its resolved path: a folder that is itself a link
    /// (a notes folder chosen through one) lists nothing otherwise. Listings name resolved paths anyway (`/private/var`
    /// for `/var`).
    static func items(in folder: URL, prefetching keys: [URLResourceKey]) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
    }

    /// Pins or unpins a note (the `pinned` frontmatter key) and saves it. The file keeps its modification date:
    /// pinning is not an edit, so "Date Modified" order does not change. (Sync and conflict checks compare content.)
    public func setPinned(_ pinned: Bool, for note: Note) throws -> Note {
        try setOwnKey("pinned", to: pinned ? "true" : nil, for: note)
    }

    /// Gives a note a colour label (the `color` frontmatter key), or takes it away. Like pinning, not an edit: the
    /// file keeps its modification date, and everything else in it stays as it was.
    public func setColor(_ color: NoteColor?, for note: Note) throws -> Note {
        try setOwnKey("color", to: color?.rawValue, for: note)
    }

    /// Sets or removes one of Leaf's own frontmatter keys and saves, keeping the file's modification date.
    private func setOwnKey(_ key: String, to value: String?, for note: Note) throws -> Note {
        try changeOwnKeys(of: note) { text in
            var text = text
            text[key] = value
            return text
        }
    }

    /// Changes Leaf's own frontmatter keys and saves, keeping the file's modification date.
    private func changeOwnKeys(of note: Note, _ change: (NoteText) -> NoteText) throws -> Note {
        let path = (urls[note.id] ?? note.url).path
        let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        var note = note
        note.text = change(note.text)
        let saved = try save(note)
        if let modified {
            try? FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: saved.url.path)
        }
        return saved
    }

    /// Delete When Unused: the note goes to the trash after `days` without an edit, or never (nil). Like a pin, not an
    /// edit: the file keeps its modification date.
    public func setSelfDelete(after days: Int?, for note: Note, today: Date = Date()) throws -> Note {
        try changeOwnKeys(of: note) { SelfDelete.setting(days, on: $0, today: today) }
    }

    /// Moves a self-deleting note whose day has come into the trash. The file is read again here, so an edit saved
    /// since the caller looked keeps it; a pinned note, or one in the archive or the trash, stays.
    /// - Returns: where it went, or nil when it stays.
    public func trashIfDue(_ url: URL, today: Date = Date(), calendar: Calendar = .current) throws -> URL? {
        guard !Backups.isInside(url, archiveFolder), !Backups.isInside(url, trashFolder),
            let data = try? coordinatedRead(url), let string = String(validating: data, as: UTF8.self),
            SelfDelete.isDue(NoteText(parsing: string), today: today, calendar: calendar)
        else { return nil }
        return try moveToTrash(url)
    }

    /// Frontmatter keys Leaf writes itself.
    public static let ownKeys: Set<String> = [
        "id", "created", "pinned", "color", "archived", SelfDelete.periodKey, SelfDelete.dateKey, NoteCipher.hintKey,
        PictureSealing.plainLinksKey,
    ]

    /// Deletes the file of a note that holds nothing a person wrote: whitespace only, and no frontmatter besides
    /// Leaf's own keys, both in `note` and in the file on disk (a sync may have added text meanwhile).
    /// Returns whether a file was deleted. Used when the user moves on from an emptied note.
    @discardableResult
    public func deleteIfBlank(_ note: Note) throws -> Bool {
        guard note.text.isBlank(allowingKeys: Self.ownKeys) else { return false }
        let url = urls[note.id] ?? note.url
        defer {
            bases[note.id] = nil
            baseTexts[note.id] = nil
            sealedTexts[note.id] = nil
            urls[note.id] = nil
            encrypted.remove(note.id)
            // Only Leaf's own blank text goes with the note: text a save did not write waits for the next launch.
            let journal = journalURL(for: note.id)
            if let data = try? Data(contentsOf: journal),
                let entry = try? JSONDecoder().decode(RecoveryEntry.self, from: data),
                NoteText(parsing: entry.text).isBlank(allowingKeys: Self.ownKeys)
            {
                try? FileManager.default.removeItem(at: journal)
            }
        }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        var deleted = false
        var coordinationError: NSError?
        var deleteError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
            guard let data = try? Data(contentsOf: url), let string = String(validating: data, as: UTF8.self),
                NoteText(parsing: string).isBlank(allowingKeys: Self.ownKeys)
            else { return }
            do {
                try FileManager.default.removeItem(at: url)
                deleted = true
            } catch {
                deleteError = error
            }
        }
        if let error = coordinationError ?? deleteError { throw error }
        return deleted
    }

    /// Makes `note`'s text the base again, so the file on disk counts as changed outside Leaf at the next save.
    public func setBase(_ note: Note) {
        bases[note.id] = SHA256.hash(data: Data(note.text.text.utf8))
        baseTexts[note.id] = note.text.text
    }

    /// Makes the version `reloadIfChanged` answered with as `reloaded` the new base, once the editor shows it. A version
    /// read since by another reader is not the one in view: it stays a change made outside, merged at the next save.
    public func acceptDiskVersion(of reloaded: Note) {
        let id = reloaded.id
        guard let disk = pendingDisk[id], disk.shown == reloaded.text else { return }
        pendingDisk[id] = nil
        bases[id] = disk.digest
        baseTexts[id] = disk.text
        sealedTexts[id] = disk.file
        if disk.isSealed { encrypted.insert(id) } else { encrypted.remove(id) }
    }

    /// Finds the file of a note by its `id`: where the store last put it, else by reading the notes folder and its
    /// notebooks.
    // ponytail: reads every note file when the id is not known yet; an id → path cache if large folders make it slow.
    public func url(forNoteID id: UUID) -> URL? {
        if let url = urls[id], FileManager.default.fileExists(atPath: url.path) { return url }
        let files = ([folder] + notebooks()).flatMap { Self.noteFiles(in: $0) }
        for file in files {
            guard let data = try? Data(contentsOf: file), let string = String(validating: data, as: UTF8.self),
                NoteText(parsing: string)["id"] == id.uuidString
            else { continue }
            return file
        }
        return nil
    }

    // MARK: Recovery

    /// Replays saves that were interrupted by a crash. Call once at launch, before opening notes.
    /// Throws when the journal cannot be listed, or a parked entry's date cannot be read: the entries wait for the
    /// next launch, and a later save moves the note's old entry aside before writing its own.
    public func recoverPendingSaves() throws -> [RecoveryOutcome] {
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: recoveryFolder, includingPropertiesForKeys: nil)
        } catch {
            if !FileManager.default.fileExists(atPath: recoveryFolder.path) { return [] }  // nothing journaled yet
            recoveryIncomplete = true
            throw error
        }
        var outcomes: [RecoveryOutcome] = []
        // A note's current entry goes before its parked ones, and parked ones go newest first: the newest text
        // must win the note while older ones are kept as copies beside it (review RV-3). Parked names are random,
        // so their order comes from their dates (a move keeps the date the entry was written).
        func parked(_ url: URL) -> Bool { url.lastPathComponent.contains("-unrecovered-") }
        // A parked entry without a date could be the newest: none is taken on a guess. They wait for the next launch,
        // and later saves set the notes' entries aside first.
        var written: [URL: Date] = [:]
        do {
            for file in entries where parked(file) { written[file] = try entryDate(file) }
        } catch {
            recoveryIncomplete = true
            throw error
        }
        let ordered = entries.sorted { a, b in
            if parked(a) != parked(b) { return !parked(a) }
            if let first = written[a], let second = written[b], first != second { return first > second }
            return a.path < b.path
        }
        // Notes one of whose entries was not recovered: their older entries wait with it, so an older text never wins
        // the note while a newer one is out of reach.
        var heldBack: Set<UUID> = []
        for file in ordered where file.pathExtension == "json" {
            let name = file.deletingPathExtension().lastPathComponent
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                // Gone since the listing: another store finished that save.
                guard FileManager.default.fileExists(atPath: file.path) else { continue }
                // It may hold text: it waits for the next launch, under a name no save writes to. Its id begins its
                // name; a current entry's name is its id alone.
                if let id = UUID(uuidString: String(name.prefix(36))) {
                    heldBack.insert(id)
                    if name.count == 36 {
                        do { try park(id) } catch { unparked.insert(id) }
                    }
                }
                outcomes.append(.notRecovered(file))
                continue
            }
            // Entries are written atomically, so one that does not decode is not ours; leave it alone.
            guard let entry = try? JSONDecoder().decode(RecoveryEntry.self, from: data) else { continue }
            if heldBack.contains(entry.id) {  // a parked entry, already under a name no save writes to
                outcomes.append(.notRecovered(entry.url))
                continue
            }
            do {
                let outcome = try recover(entry)
                // Its text is on disk now, so the originals it unlinked are listed, as its save would have.
                try? list(entry.held ?? [])  // not listed, they only stay in place
                try? FileManager.default.removeItem(at: file)  // if it stays, the next launch finds it already saved
                outcomes.append(outcome)
            } catch {
                // Kept for the next launch under a name no later save writes to, so it is never overwritten.
                heldBack.insert(entry.id)
                if file.lastPathComponent == journalURL(for: entry.id).lastPathComponent {
                    do { try park(entry.id) } catch { unparked.insert(entry.id) }
                }
                outcomes.append(.notRecovered(entry.url))
            }
        }
        return outcomes
    }

    private func recover(_ entry: RecoveryEntry) throws -> RecoveryOutcome {
        let data = Data(entry.text.utf8)
        let disk = try existingData(at: entry.url)
        if disk == data { return .alreadySaved(entry.url) }
        if disk == nil || (entry.base != nil && entry.base == disk.map({ SHA256.hash(data: $0).hex })) {
            // Its folder may be gone: made again, the text is back where it was (audit DS-15).
            try FileManager.default.createDirectory(
                at: entry.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try coordinatedWrite(entry.url) { try Self.safeWrite(data, to: $0) }
            return .restored(entry.url)
        }
        var text = NoteText(parsing: entry.text)
        text["id"] = UUID().uuidString
        let copy = NoteNaming.conflictURL(for: entry.url, date: Date())
        try coordinatedWrite(copy) { try Self.safeWrite(Data(text.text.utf8), to: $0) }
        return .savedAsConflictCopy(copy)
    }

    struct RecoveryEntry: Codable {
        var id: UUID
        var url: URL
        var text: String
        /// Hex SHA-256 of the file before this save; `nil` if unknown or the note was new.
        var base: String?
        /// The plain originals this save unlinks (`save(_:holdingBack:)`), listed once its text is on disk.
        var held: [HeldBackEntry]? = nil
    }

    func journalURL(for id: UUID) -> URL {
        recoveryFolder.appending(path: "\(id.uuidString).json")
    }

    func writeJournal(_ entry: RecoveryEntry) throws {
        defer { countJournalChange() }  // once the entry is there: a sweep that reads the count after it finds it
        try FileManager.default.createDirectory(at: recoveryFolder, withIntermediateDirectories: true)
        // A failed recovery's text: moved aside, or this save fails instead.
        if unparked.contains(entry.id) || (recoveryIncomplete && !journaledHere.contains(entry.id)) {
            if FileManager.default.fileExists(atPath: journalURL(for: entry.id).path) { try park(entry.id) }
            unparked.remove(entry.id)
        }
        try Self.safeWrite(JSONEncoder().encode(entry), to: journalURL(for: entry.id))
        journaledHere.insert(entry.id)
    }

    /// Moves the note's journal entry to a name of its own, which no save writes to.
    private func park(_ id: UUID) throws {
        defer { countJournalChange() }  // once the entry has moved: a sweep that reads the count after it finds it
        let parked = recoveryFolder.appending(path: "\(id.uuidString)-unrecovered-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: journalURL(for: id), to: parked)
    }

    // MARK: File primitives

    /// The file's bytes, or `nil` when there is no file. A file that is there but cannot be read (an I/O error, an
    /// iCloud file that cannot download) throws: taking it for a missing file would write over a version we never
    /// saw. The journal keeps our text, and the next save tries again.
    private func existingData(at url: URL) throws -> Data? {
        do {
            return try readFile(url)
        } catch {
            if !FileManager.default.fileExists(atPath: url.path) { return nil }
            throw error
        }
    }

    private static func writeConflictCopy(_ data: Data, of url: URL) throws {
        var copy = data
        if let string = String(validating: data, as: UTF8.self) {
            var text = NoteText(parsing: string)
            if text["id"] != nil { text["id"] = UUID().uuidString }  // the copy is a separate note
            // Kept for good: a copy that trashed itself could go before anyone saw it.
            for key in [SelfDelete.periodKey, SelfDelete.dateKey] where text[key] != nil { text[key] = nil }
            copy = Data(text.text.utf8)
        }
        try Self.safeWrite(copy, to: NoteNaming.conflictURL(for: url, date: Date()))
    }

    /// Temp file on the same volume → full flush to storage → atomic replace. `replaceItemAt` keeps the
    /// original's creation date, Finder tags and extended attributes, unlike `Data.write(options: .atomic)`.
    static func safeWrite(_ data: Data, to url: URL) throws {
        let fileManager = FileManager.default
        let temporaryFolder = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url.deletingLastPathComponent(),
            create: true)
        defer { try? fileManager.removeItem(at: temporaryFolder) }
        let temporary = temporaryFolder.appending(path: url.lastPathComponent)
        try writeFlushed(data, to: temporary)
        _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
    }

    private static func writeFlushed(_ data: Data, to url: URL) throws {
        let fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(fd) }
        try data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            var offset = 0
            while offset < buffer.count {
                let written = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                offset += written
            }
        }
        // F_FULLFSYNC asks the drive to flush its cache; some file systems (e.g. SMB) only support fsync.
        if fcntl(fd, F_FULLFSYNC) != 0, fsync(fd) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private func coordinatedRead(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try Data(contentsOf: url) }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    /// Only a file this store holds moves: one of another notes folder, shown by a gallery that still holds the folder
    /// left in Settings, would leave that folder for this one's trash, archive or notebooks.
    private func requireHeld(_ url: URL) throws {
        guard Backups.isInside(url, folder) || Backups.isInside(url, archiveFolder) else {
            throw NoteStoreError.notInStore(url)
        }
    }

    private func coordinatedMove(_ source: URL, to target: URL) throws {
        try requireHeld(source)
        // The journal's entries go first: when one cannot follow the note, the note stays where it is, and recovery
        // still finds it there (audit DS-8).
        var retargeted: [(file: URL, data: Data)] = []
        do {
            try retargetJournal(from: source, to: target, changed: &retargeted)
            var coordinationError: NSError?
            var moveError: Error?
            let coordinator = NSFileCoordinator()
            coordinator.coordinate(
                writingItemAt: source, options: .forMoving, writingItemAt: target, options: .forReplacing,
                error: &coordinationError
            ) { source, destination in
                do {
                    try FileManager.default.moveItem(at: source, to: destination)
                    coordinator.item(at: source, didMoveTo: destination)
                } catch { moveError = error }
            }
            if let error = coordinationError ?? moveError { throw error }
        } catch {
            // Each entry gets back what it held. One that cannot is recovered into a new note at `target`, beside the
            // note: nothing is lost.
            for (file, data) in retargeted { try? Self.safeWrite(data, to: file) }
            throw error
        }
    }

    /// A journal entry left behind by a failed save names the file where it was. When the file moves (rename,
    /// archive, trash, put back), the entry moves with it, so recovery writes the text into the note where it is
    /// now instead of bringing a copy back at the old place (audit DS-8). A moved folder (a renamed notebook) takes
    /// the entries of the notes in it along. The folder is almost always empty.
    ///
    /// Throws when the journal, or an entry in it, cannot be read or rewritten: an entry that may name the note
    /// cannot follow it then. `changed` gets each rewritten entry's file and what it held before.
    private func retargetJournal(from source: URL, to target: URL, changed: inout [(file: URL, data: Data)]) throws {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: recoveryFolder, includingPropertiesForKeys: nil)
        } catch {
            if !FileManager.default.fileExists(atPath: recoveryFolder.path) { return }  // nothing journaled yet
            throw error
        }
        for file in files where file.pathExtension == "json" {
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                guard FileManager.default.fileExists(atPath: file.path) else { continue }  // gone since the listing
                // An entry set aside keeps its extension, so one that stays unreadable stops every move: the error
                // names it, under the folder's own path, so the person can move it away.
                throw NoteStoreError.unreadableJournalEntry(recoveryFolder.appending(path: file.lastPathComponent))
            }
            // Entries are written atomically, so one that does not decode is not ours.
            guard var entry = try? JSONDecoder().decode(RecoveryEntry.self, from: data) else { continue }
            if Self.isSameFile(entry.url, source) {
                entry.url = target
            } else if Self.isSameFolder(entry.url.deletingLastPathComponent(), source) {
                entry.url = target.appending(path: entry.url.lastPathComponent)
            } else {
                continue
            }
            try Self.safeWrite(JSONEncoder().encode(entry), to: file)
            changed.append((file, data))
        }
    }

    private static func isSameFile(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// Whether two folder URLs name the same folder, however their paths are spelled (/var vs /private/var).
    private static func isSameFolder(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func coordinatedWrite(
        _ url: URL, options: NSFileCoordinator.WritingOptions = .forReplacing, _ body: (URL) throws -> Void
    ) throws {
        var coordinationError: NSError?
        var bodyError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &coordinationError) { url in
            do { try body(url) } catch { bodyError = error }
        }
        if let error = coordinationError ?? bodyError { throw error }
    }
}

extension SHA256.Digest {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
