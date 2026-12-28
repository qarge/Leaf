// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import os

/// Reads and writes notes as Markdown files without ever losing text. See docs/adr/0005-storage.md.
///
/// Every save: (1) recovery journal entry → (2) coordinated safe write that first copies away a version
/// changed by someone else → (3) journal entry deleted.
public actor NoteStore {
    /// One version of a note's file, as `reloadIfChanged` read it.
    private struct DiskVersion {
        /// The hash of the file's bytes.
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

    /// A version of a file iCloud keeps beside the one it chose, after two Macs wrote the file apart.
    struct ConflictVersion {
        /// Where its contents are.
        let url: URL
        /// Tells iCloud it is taken care of: it is not listed again.
        let markResolved: () -> Void
    }

    /// Which file one is on this Mac, for as long as no program replaces it: a rename or a move on its disk keeps both
    /// numbers, and a copy has its own. The creation date tells it from a later file on a disk that uses numbers
    /// again.
    private struct FileIdentity {
        private let disk: Int
        private let file: Int
        private let created: Date?
        /// When it was last written.
        let modified: Date

        /// Nil for a file that cannot be looked at: nothing is known by it.
        init?(of url: URL) {
            let attributes = try? FileManager.default.attributesOfItem(  // as said above
                atPath: url.resolvingSymlinksInPath().path)
            guard let disk = attributes?[.systemNumber] as? Int, let file = attributes?[.systemFileNumber] as? Int,
                let modified = attributes?[.modificationDate] as? Date
            else { return nil }
            (self.disk, self.file, self.modified) = (disk, file, modified)
            created = attributes?[.creationDate] as? Date
        }

        /// Whether both are one file, written in between or not.
        func isSameFile(as other: FileIdentity?) -> Bool {
            disk == other?.disk && file == other?.file && created == other?.created
        }
    }

    /// A save as the recovery journal holds it.
    struct RecoveryEntry: Codable {
        /// The note's own identifier.
        var id: UUID
        /// The file the save writes.
        var url: URL
        /// The text it writes, sealed when the note is encrypted.
        var text: String
        /// Hex SHA-256 of the file before this save; `nil` if unknown or the note was new.
        var base: String?
        /// The plain originals this save unlinks (`save(_:holdingBack:)`), listed once its text is on disk.
        var held: [HeldBackEntry]? = nil
    }

    /// Frontmatter keys Leaf writes itself, those of a feature beside its code.
    static let ownKeys: Set<String> = [
        idKey, createdKey, pinnedKey, colorKey, archivedKey, SelfDelete.periodKey, SelfDelete.dateKey,
        NoteCipher.hintKey, PictureSealing.plainLinksKey,
    ]
    /// The note's own identifier.
    static let idKey = "id"
    /// When the note was made (`DateStamp`).
    static let createdKey = "created"
    /// `true` for a note kept at the top.
    static let pinnedKey = "pinned"
    /// The colour label (`NoteColor`).
    static let colorKey = "color"
    /// Written by earlier builds; the archive is a folder.
    private static let archivedKey = "archived"

    /// The extended attribute that records when a note went into the trash. The file's own dates are left alone,
    /// so a note put back keeps its modification date.
    private static let trashStampAttribute = "io.github.qarge.Leaf.trashed"
    /// The bytes read of that attribute: seconds written in full take about 20.
    private static let trashStampLength = 64

    private static let trashDateKeys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]

    /// The characters of a note's id, a UUID, which begins the name of its journal entry.
    private static let idLength = 36

    /// The permissions of a new file, as macOS makes one: the person writes it, others may read it.
    static let newFileMode: mode_t = 0o644

    /// Journal entries written, moved aside or removed after a save, by recovery folder, counted by every store of this
    /// run: the folder opened again makes a new store, and the old one may still save. A sweep that sees the
    /// count change while it looks for links holds every picture back. A count, not the journal folder's time, which
    /// moves in whole seconds on some disks.
    private static let journalChanges = OSAllocatedUnfairLock(initialState: [String: Int]())
    /// The stores opened for each recovery folder in this run. Only the last one removes pictures: an older one walks
    /// the archive it was opened with, and a note the newer one moved into its own goes unread.
    private static let storesOpened = OSAllocatedUnfairLock(initialState: [String: Int]())
    /// Held while a store reads and writes the held-back list: a store for each notes folder shares the one list, as
    /// when the folder changes during a sweep, and neither may write over the other's entries.
    // ponytail: one lock for every list in the process; one per list file if tests or folders ever contend on it
    private static let listChange = OSAllocatedUnfairLock()

    /// The notes folder.
    public nonisolated let folder: URL
    /// Where the recovery journal is, outside the notes folder.
    public nonisolated let recoveryFolder: URL

    /// The last content hash we read or wrote for each note; `nil` for a note that is not on disk yet.
    private var bases: [UUID: SHA256.Digest?] = [:]
    /// The text of that same version, the common ancestor for a three-way merge.
    private var baseTexts: [UUID: String] = [:]
    /// The version `reloadIfChanged` read last of each note, which becomes the base once the editor shows it
    /// (`acceptDiskVersion`).
    private var pendingDisk: [UUID: DiskVersion] = [:]
    /// The file's text, as last read or written, while `baseTexts` holds it opened (an unlocked note): `forgetUnlock`
    /// and `lock` make it the base again, so no line the person wrote stays in the store (ADR-0020).
    private var sealedTexts: [UUID: String] = [:]
    private var urls: [UUID: URL] = [:]
    /// Each note's file as last read or written. The id in the file may be missing, or that of the note it is a copy
    /// of, until the note's first save.
    private var identities: [UUID: FileIdentity] = [:]
    /// The notes sealed on disk, as last read or written: `save` never writes one of them in plain text (ADR-0018).
    private var encrypted: Set<UUID> = []
    /// The conflict copies made of iCloud's versions, by the note's place and the version's bytes: one listed again
    /// gets no other while its copy is there.
    private var keptVersions: [URL: [SHA256.Digest: URL]] = [:]
    /// The notes whose title a save changed since their file was last named after it.
    private var retitled: Set<UUID> = []
    /// Notes whose entry could not be recovered nor moved aside, so it still has the note's own journal name: the
    /// next journal write moves it first.
    private var unparked: Set<UUID> = []
    /// The launch's recovery could not look at every entry, so any of them may still hold text: until the store
    /// writes a note's entry itself, it moves one found under the note's name aside first.
    private var isRecoveryIncomplete = false
    /// The notes whose journal entry this store has written: theirs is never an entry a failed recovery left.
    private var journaledHere: Set<UUID> = []
    /// This store's recovery folder, as `journalChanges` and `storesOpened` name it.
    private nonisolated let journalKey: String
    /// Which store of its recovery folder this is, counting from 1.
    private nonisolated let opening: Int
    /// The sealed copies of a note's pictures written for a sealed save that failed while its journal entry stayed:
    /// the next launch may write that text back, so they wait until a later save of the note takes its place.
    private var failedSaveCopies: [UUID: [URL]] = [:]

    // File coordination and F_FULLFSYNC block, so they run on our own queue, not the shared thread pool.
    private let queue = DispatchSerialQueue(label: "Leaf.NoteStore")
    /// The store's own queue.
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Where archived notes go: `Archive` inside the notes folder unless another folder was chosen.
    public nonisolated let archiveFolder: URL
    /// The archive folders used before this one: notes already archived stay where they are (Settings says so), and
    /// may link a picture.
    nonisolated let pastArchives: [URL]
    /// Every folder archived notes may be in: the one in use, those used before, and `Archive` in the notes folder,
    /// where they go unless another was chosen.
    private nonisolated var archives: [URL] {
        [archiveFolder, folder.appending(path: Self.archiveName, directoryHint: .isDirectory)] + pastArchives
    }
    /// The archive's own name in the notes folder.
    private static let archiveName = "Archive"
    /// Deleted notes wait here, hidden inside the notes folder so they sync with it, until the trash is emptied.
    public nonisolated var trashFolder: URL { folder.appending(path: ".trash", directoryHint: .isDirectory) }
    /// The plain originals of sealed pictures held back until no note may name them: a JSON array of `HeldBackEntry`,
    /// beside the recovery folder (never in it: recovery lists that folder), so shared by every notes folder. Losing it
    /// leaves those originals in place, and one another notes folder shows through a link is no longer known to be
    /// shared (ADR-0020).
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
    /// The versions iCloud holds in conflict with a file. Tests replace it: a real conflict takes two Macs.
    let conflictVersions: @Sendable (URL) -> [ConflictVersion]

    /// A store for one notes folder. The one opened last for a recovery folder is the one that removes the
    /// originals of sealed pictures.
    public init(
        folder: URL, recoveryFolder: URL, archiveFolder: URL? = nil, pastArchives: [URL] = [], heldBackList: URL? = nil
    ) {
        self.init(
            folder: folder, recoveryFolder: recoveryFolder, archiveFolder: archiveFolder, pastArchives: pastArchives,
            heldBackList: heldBackList
        ) { try Data(contentsOf: $0) }
    }

    /// The same, with what the tests replace.
    init(
        folder: URL, recoveryFolder: URL, archiveFolder: URL? = nil, pastArchives: [URL] = [],
        heldBackList: URL? = nil, readFile: @escaping @Sendable (URL) throws -> Data,
        discardPicture: @escaping @Sendable (URL) throws -> Void = NoteStore.moveToSystemTrash,
        entryDate: @escaping @Sendable (URL) throws -> Date = NoteStore.modificationDate,
        beforeRemovingOriginal: @escaping @Sendable (URL) -> Void = { _ in },
        lookingForLinks: @escaping @Sendable () -> Void = {},
        conflictVersions: @escaping @Sendable (URL) -> [ConflictVersion] = NoteStore.unresolvedConflictVersions
    ) {
        self.folder = folder
        self.recoveryFolder = recoveryFolder
        let journalKey = recoveryFolder.standardizedFileURL.path
        self.journalKey = journalKey
        opening = Self.storesOpened.withLock { stores in
            stores[journalKey, default: 0] += 1
            return stores[journalKey, default: 0]
        }
        self.archiveFolder = archiveFolder ?? folder.appending(path: Self.archiveName, directoryHint: .isDirectory)
        self.pastArchives = pastArchives
        self.heldBackList =
            heldBackList ?? recoveryFolder.deletingLastPathComponent().appending(path: "Held-back pictures.json")
        self.readFile = readFile
        self.discardPicture = discardPicture
        self.entryDate = entryDate
        self.beforeRemovingOriginal = beforeRemovingOriginal
        self.lookingForLinks = lookingForLinks
        self.conflictVersions = conflictVersions
    }

    // MARK: Notes

    /// A new, empty note in the notes folder, or in `notebook`. Nothing is written until the first `save`.
    public func createNote(untitledPrefix: String, in notebook: URL? = nil, now: Date = Date()) throws -> Note {
        let folder = notebook ?? self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var text = NoteText(body: "")
        let id = UUID()
        text[Self.idKey] = id.uuidString
        text[Self.createdKey] = DateStamp.moment(now)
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
        keepConflictVersions(of: url, besides: data)
        guard let string = String(validating: data, as: UTF8.self) else { throw NoteStoreError.notUTF8(url) }
        var text = NoteText(parsing: string)
        var ownID = text[Self.idKey].flatMap(UUID.init(uuidString:))
        if let taken = ownID, let other = urls[taken], !other.isSameFile(as: url),  // through a link too
            FileManager.default.fileExists(atPath: other.path)
        {
            ownID = nil
        }
        let id = ownID ?? UUID()
        if ownID == nil { text[Self.idKey] = id.uuidString }
        if text[Self.createdKey] == nil {
            // A disk that keeps no creation date: the note counts as made now.
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            text[Self.createdKey] = DateStamp.moment(created)
        }
        bases[id] = SHA256.hash(data: data)
        baseTexts[id] = string
        sealedTexts[id] = nil
        urls[id] = url
        identities[id] = FileIdentity(of: url)
        if NoteCipher.isSealed(text.body) { encrypted.insert(id) } else { encrypted.remove(id) }
        return Note(id: id, url: url, text: text)
    }

    /// Writes the note to disk durably. If the file was changed by someone else since we last read or wrote it,
    /// the two are merged line by line when they touched different lines, and the returned note holds the merged
    /// text; otherwise the other version is first preserved as a conflict copy.
    ///
    /// `originals` are the plain pictures this save unlinks, sealed (`PictureSealing.sealLinks`): they go on the
    /// held-back list once the text is on disk, and never for a save that fails, whose note may still show them. The
    /// list is checked first: when it cannot take them, nothing is written (`NoteStoreError.heldBackListUnavailable`).
    @discardableResult
    public func save(_ note: Note, holdingBack originals: [URL] = []) throws -> Note {
        // An empty editor over a locked note, or a stale copy of it, must not replace the sealed text (ADR-0018).
        if note.lock == nil, encrypted.contains(note.id), !NoteCipher.isSealed(note.body) {
            throw NoteStoreError.locked(urls[note.id] ?? note.url)
        }
        return try writeNote(note, opening: note.lock, holdingBack: originals)
    }

    /// `save` without its guard. `key` opens a sealed version found on disk, so it can be merged.
    private func writeNote(_ given: Note, opening key: NoteLock?, holdingBack originals: [URL] = []) throws -> Note {
        var note = current(given)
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
        var hasMoved = false
        // A folder removed outside Leaf comes back with the note, so nothing typed is left out of reach (audit DS-15).
        try FileManager.default.createDirectory(
            at: note.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.coordinated(writing: note.url) { url in
            let disk = try existingData(at: url)
            if disk == nil,
                movedFile(of: note.id, from: url, base: base.flatMap({ $0 })?.hex, text: plainBase(of: note.id)) != nil
            {
                hasMoved = true  // while the save waited: nothing is written under the old name
                return
            }
            if let disk, disk != data, base.flatMap({ $0 }) != SHA256.hash(data: disk) {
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
        if hasMoved { return try writeNote(given, opening: key, holdingBack: originals) }
        try? list(held)  // checked a moment ago; not written now, `removeOriginals` tries again and says so
        if let stale = failedSaveCopies.removeValue(forKey: note.id) {  // their text can no longer come back
            removeSealedCopies(stale.filter { !Attachments.names($0.lastPathComponent, in: note.text.text) })
        }
        if let merged { note.text = NoteText(parsing: merged) }
        let title = baseTexts[note.id].flatMap {
            NoteNaming.title(of: NoteText(parsing: $0).body, isEncrypted: note.isEncrypted)
        }
        if title != NoteNaming.title(of: note.body, isEncrypted: note.isEncrypted) { retitled.insert(note.id) }
        bases[note.id] = SHA256.hash(data: written)
        baseTexts[note.id] = note.text.text
        sealedTexts[note.id] = note.lock == nil ? nil : String(decoding: written, as: UTF8.self)
        pendingDisk[note.id] = nil
        urls[note.id] = note.url
        identities[note.id] = FileIdentity(of: note.url)  // written, it is a new file
        if note.isEncrypted { encrypted.insert(note.id) } else { encrypted.remove(note.id) }
        try? FileManager.default.removeItem(at: journalURL(for: note.id))
        countJournalChange()  // also once it ends: another store's sweep may have begun during it
        return current(note)  // a mover that coordinates hands its new place to the write above
    }

    /// The note's text as it is written, and the file's text: the note's own, sealed when it carries a key
    /// (`sealing`).
    private func sealed(_ text: NoteText, with key: NoteLock?) throws -> (text: NoteText, file: String) {
        guard let key else { return (text, text.text) }
        let sealing = try Self.sealing(text, with: key, notesFolder: folder)
        return (sealing.marked, sealing.sealed.text)
    }

    /// `text` sealed under `lock`, only Leaf's own frontmatter lines left plain (ADR-0020). A version 3 block's
    /// `PictureSealing.plainLinksKey` lists the names of the files in `attachments` that `text` links plain, written
    /// again on every write, empty (`plain-links:`) when there are none and left out when the folder cannot be listed
    /// (`plainLinks(of:notesFolder:)`): the sweep cannot read the links in the block, and keeps the files listed. A
    /// version 3 note without the key, or with an older build's `true`, is not trusted. The body is read on its own as
    /// well, as the editor reads it: a frontmatter line can open a code fence that would hide its links. `marked` is
    /// `text` with that list, in the order the sealed text opens to (`NoteText.inOpenedOrder`).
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
    /// tell what the note names, and the sweep keeps every picture, as it does for `PictureSealing.unlistedMark`.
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
        // Not opened, it is plain already (its encryption was removed) and merges as it is, or another key sealed it:
        // a conflict copy, below.
        if let key, let opened = try? theirs.opened(with: key) { theirs = opened }
        let isSealed = NoteCipher.isSealed(ours.body)
        guard isSealed == NoteCipher.isSealed(theirs.body),
            !isSealed || NoteText(parsing: ancestor).body == ours.body
        else { return nil }
        // The `plain-links` list is made again from the merged text (`sealing`): left in, two sides that link other
        // files would both change its one line and never merge.
        func unlisted(_ text: NoteText) -> String {
            guard key?.version == 3 else { return text.text }
            var text = text
            text[PictureSealing.plainLinksKey] = nil
            return text.text
        }
        guard let sides = SelfDelete.settled(base: NoteText(parsing: ancestor), ours: ours, theirs: theirs) else {
            return nil
        }
        return TextMerge.merge(
            base: unlisted(sides.base), ours: unlisted(sides.ours), theirs: unlisted(sides.theirs))
    }

    /// Renames the file to match the note title. Call when the sheet hides or the note is switched,
    /// never while the user is typing. Archived notes keep their dated name. A number after the title is taken for the
    /// one a name in use gets, so the file keeps it, until the title is edited: "Budget 2025" made "Budget" is renamed.
    public func renameToMatchTitle(_ note: Note, untitledPrefix: String) throws -> Note {
        var note = current(note)
        guard holdsNotesByTitle(note.url.deletingLastPathComponent()) else { return note }
        // Locked, its title cannot be read (and an empty editor's would be none): it keeps its name.
        guard !note.isLocked, note.lock != nil || !encrypted.contains(note.id) else { return note }
        let name = Self.fileName(of: note, at: note.url, untitledPrefix: untitledPrefix)
        guard retitled.contains(note.id) || !NoteNaming.matches(note.url, fileName: name) else { return note }
        let folder = note.url.deletingLastPathComponent()
        let target = NoteNaming.availableURL(for: name, in: folder, current: note.url)
        guard target.lastPathComponent != note.url.lastPathComponent else {
            retitled.remove(note.id)
            return note
        }
        guard FileManager.default.fileExists(atPath: note.url.path) else {
            note.url = target  // not saved yet: just pick the new name
            urls[note.id] = target
            return note
        }
        try coordinatedMove(note.url, to: target)
        retitled.remove(note.id)
        note.url = target
        urls[note.id] = target
        return note
    }

    /// The name `note`, whose file is at `url`, gets from its title. An encrypted one with no title to show keeps the
    /// name it has, unless that holds part of a picture's key.
    private static func fileName(of note: Note, at url: URL, untitledPrefix: String) -> String {
        let title = NoteNaming.title(of: note.body, isEncrypted: note.isEncrypted)
        if title == nil, note.isEncrypted, !NoteNaming.showsKey(url) { return url.lastPathComponent }
        return NoteNaming.fileName(title: title, created: note.created ?? Date(), untitledPrefix: untitledPrefix)
    }

    /// `note` where its file is now, after a move made through the store or outside Leaf: written at its old place
    /// again, a note renamed or moved in Finder or on another Mac would be there twice. The folders are read only when
    /// no file is at the place the store knows.
    public func current(_ note: Note) -> Note {
        var note = note
        if let known = urls[note.id] { note.url = known }
        let base = bases[note.id].flatMap { $0 }?.hex
        if let place = movedFile(of: note.id, from: note.url, base: base, text: plainBase(of: note.id)) {
            note.url = place
            urls[note.id] = place
        }
        return note
    }

    /// The base of a note that is plain on disk; nil for a sealed one, and one not read yet.
    private func plainBase(of id: UUID) -> String? { encrypted.contains(id) ? nil : baseTexts[id] }

    /// Where the note's file is now that none is at `url`: in the notes folder, a notebook or an archive, never the
    /// trash. Nil when it is still there, was never written (no `base`), or is found nowhere.
    ///
    /// It is the very file Leaf read or wrote last, whatever was written in it since. Another program or a sync may
    /// have put a new file there, known by the note's id. A copy has that id too, and may be older than the note, or
    /// sealed where the note is plain: the file is the one with the bytes Leaf read or wrote last, of the hash `base`,
    /// or else one written later with lines added, or with the same lines but for Leaf's own keys (`text`, nil when
    /// they are sealed or not known), so that a merge takes nothing out of the note. A date tells a copy from before
    /// lines were deleted, unless the copy was written since: then they come back. A file that deletes itself
    /// sooner than the note is a copy from before Delete When Unused was changed or the note was edited: it would take
    /// the note into the trash. Of several files, one that kept the note's name comes first: a copy or a second hard
    /// link beside it has another one.
    private func movedFile(of id: UUID, from url: URL, base: String?, text: String?) -> URL? {
        let manager = FileManager.default
        let evicted = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
        guard let base, !manager.fileExists(atPath: url.path), !manager.fileExists(atPath: evicted.path) else {
            return nil
        }
        let places = [folder] + notebooks() + archives
        let own = identities[id]
        let name = url.lastPathComponent
        // Before the copies below, and whichever other note this file was opened as: a file without an id is another
        // one each time. Of two hard links to it, the one that is not where another note is.
        if let own {
            let others = urls.filter { $0.key != id }.values
            let links = Self.noteFiles(in: places).filter { own.isSameFile(as: FileIdentity(of: $0)) }
            let free = links.filter { file in !others.contains { file.isSameFile(as: $0) } }
            if let file = free.first(where: { $0.lastPathComponent == name }) ?? free.first ?? links.first {
                return file
            }
        }
        // A copy open as a note of its own is not this one, though its file holds this id until its next save.
        let taken = identities.filter { $0.key != id }.values
        var best: (file: URL, rank: Int)?  // the lowest rank, the first one found of two equal
        for file in files(ofNoteID: id, in: places) {
            let found = FileIdentity(of: file)
            guard !taken.contains(where: { $0.isSameFile(as: found) }),
                let data = try? Data(contentsOf: file)  // gone since it was found: not the one
            else { continue }
            let string = String(decoding: data, as: UTF8.self)
            var rank = file.lastPathComponent == name ? 0 : 3
            if SHA256.hash(data: data).hex != base {
                guard let text, let own, let found, Self.holdsEveryLine(of: text, data),
                    Self.selfDeleteDay(of: string) >= Self.selfDeleteDay(of: text)
                else { continue }
                rank += 1
                if found.modified <= own.modified {
                    guard Self.holdsEveryLine(of: string, Data(text.utf8)) else { continue }
                    // A pin or a colour set on another Mac keeps the date; an older file is rather a copy.
                    rank += own.modified.timeIntervalSince(found.modified) < 1 ? 1 : 5
                }
            }
            if rank == 0 { return file }
            if rank < best?.rank ?? .max { best = (file, rank) }
        }
        return best?.file
    }

    /// The day a note that says `text` deletes itself, the distant future for one that never does.
    private static func selfDeleteDay(of text: String) -> Date {
        SelfDelete.date(of: NoteText(parsing: text)) ?? .distantFuture
    }

    /// Whether the note file `data`, not sealed, holds every line a person wrote in `text`, in the same order.
    private static func holdsEveryLine(of text: String, _ data: Data) -> Bool {
        guard let string = String(validating: data, as: UTF8.self) else { return false }
        func lines(_ note: NoteText) -> [String] {
            var note = note
            for key in ownKeys { note[key] = nil }  // a pin or a colour set elsewhere takes nothing from the note
            return note.text.components(separatedBy: "\n")
        }
        let found = NoteText(parsing: string)
        guard !NoteCipher.isSealed(found.body) else { return false }
        var rest = lines(found)[...]
        return lines(NoteText(parsing: text)).allSatisfy { line in
            guard let place = rest.firstIndex(of: line) else { return false }
            rest = rest[(place + 1)...]
            return true
        }
    }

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
            // Only Leaf's own blank text goes with the note: text a save did not write, and an entry that cannot be
            // read, wait for the next launch.
            let journal = journalURL(for: note.id)
            if let data = try? Data(contentsOf: journal),  // unreadable: it stays
                let entry = try? JSONDecoder().decode(RecoveryEntry.self, from: data),  // not ours to drop
                NoteText(parsing: entry.text).isBlank(allowingKeys: Self.ownKeys)
            {
                try? FileManager.default.removeItem(at: journal)
            }
        }
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        var isDeleted = false
        try Self.coordinated(writing: url, options: .forDeleting) { url in
            guard let data = try? Data(contentsOf: url),  // one that cannot be read may hold text: it stays
                let string = String(validating: data, as: UTF8.self),
                NoteText(parsing: string).isBlank(allowingKeys: Self.ownKeys)
            else { return }
            try FileManager.default.removeItem(at: url)
            isDeleted = true
        }
        return isDeleted
    }

    // MARK: Archive

    /// Moves a saved note into the Archive folder, its name stamped with the day: "Groceries 2026-09-18.md".
    /// The file moves as it is, byte for byte.
    public func archive(_ note: Note, now: Date = Date()) throws -> URL {
        let source = urls[note.id] ?? note.url
        // Archived already, by a press before this one: moved again, its name would end in a second day.
        guard !source.isInside(archiveFolder) else { return source }
        try FileManager.default.createDirectory(at: archiveFolder, withIntermediateDirectories: true)
        let name = NoteNaming.archivedFileName(for: source, date: now, isEncrypted: note.isEncrypted)
        let target = NoteNaming.availableURL(for: name, in: archiveFolder)
        try coordinatedMove(source, to: target)
        urls[note.id] = target
        return target
    }

    /// Moves an archived note back to the notes folder, named after its title again.
    public func unarchive(_ url: URL, untitledPrefix: String) throws -> URL {
        try moveOut(url, into: folder, untitledPrefix: untitledPrefix)
    }

    /// `unarchive` for the note an editor shows, its text saved first. It is not read again: the base stays the version
    /// the editor holds, so its next save still merges an edit made elsewhere, and a file with no id stays the same
    /// note. Answers the note at its new place, with what a save on the way merged in.
    public func unarchive(_ note: Note, untitledPrefix: String) throws -> Note {
        let url = urls[note.id] ?? note.url
        try requireHeld(url)  // before the note is renewed: nothing of another folder is touched
        var note = try renewed(note)
        note.url = try moveOut(url, of: note, into: folder, untitledPrefix: untitledPrefix)
        return note
    }

    /// Moves a note out of the archive or the trash into `place`, named after its title again.
    private func moveOut(_ url: URL, into place: URL, untitledPrefix: String) throws -> URL {
        try requireHeld(url)  // before the note is opened or renewed: nothing of another folder is touched
        // Not text Leaf can read, or not readable at all: it keeps its own name, and still moves (audit DS-13).
        let note = try (try? open(url)).map(renewed)
        return try moveOut(url, of: note, into: place, untitledPrefix: untitledPrefix)
    }

    /// Moves the file at `url`, which holds `note` (nil for one that could not be read), into `place`.
    private func moveOut(_ url: URL, of note: Note?, into place: URL, untitledPrefix: String) throws -> URL {
        var name = url.lastPathComponent
        // A locked note's title cannot be read: it keeps its name, like a file that is not text.
        if let note, !note.isLocked { name = Self.fileName(of: note, at: url, untitledPrefix: untitledPrefix) }
        let target = NoteNaming.availableURL(for: name, in: place)
        try coordinatedMove(url, to: target)
        // Out of the trash, the note forgets when it went in (review RV-6).
        removexattr(target.path, Self.trashStampAttribute, 0)
        if let note { urls[note.id] = target }
        return target
    }

    /// A self-deleting note about to be put back gets its whole period again, or the next check would trash it at once.
    /// It is renewed where it is, before it moves: one that cannot be renewed stays, and the caller hears why.
    private func renewed(_ note: Note) throws -> Note {
        guard SelfDelete.period(of: note.text) != nil else { return note }
        return try changeOwnKeys(of: note) { SelfDelete.renewed($0, today: Date()) }
    }

    // MARK: Trash

    /// Moves a note file into the trash, keeping its name (with a number if the name is taken there). A note from a
    /// notebook goes into the notebook's stack, a folder of the same name in the trash, so it can go back there
    /// (ADR-0014); any other note lies loose in the trash.
    public func moveToTrash(_ url: URL) throws -> URL {
        let from = url.deletingLastPathComponent()
        let place =
            notebooks().first { $0.isSameFile(as: from) }
            .map { trashFolder.appending(path: $0.lastPathComponent, directoryHint: .isDirectory) } ?? trashFolder
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        let target = NoteNaming.availableURL(for: url.lastPathComponent, in: place)
        let id = id(of: url)
        try coordinatedMove(url, to: target)
        Self.stampTrashDate(on: target)
        if let id { urls[id] = target }
        return target
    }

    /// Writes on `url` when it went into the trash.
    static func stampTrashDate(on url: URL, now: Date = Date()) {
        let value = String(now.timeIntervalSince1970)
        _ = value.withCString { pointer in
            setxattr(url.path, trashStampAttribute, pointer, strlen(pointer), 0, 0)
        }
    }

    /// When `url` went into the trash; nil when nothing says so.
    static func trashStamp(of url: URL) -> Date? {
        var buffer = [UInt8](repeating: 0, count: trashStampLength)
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

    private static func trashedDate(of url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: Set(trashDateKeys))  // no date: never old enough to go
        return trashedDate(
            stamp: trashStamp(of: url), added: values?.addedToDirectoryDate, modified: values?.contentModificationDate)
    }

    /// The stacks in the trash, the one trashed into last first, to show them: none when the trash cannot be listed.
    public nonisolated func trashStacks() -> [TrashStack] {
        (try? listedStacks()) ?? []  // nothing is done to what is not shown
    }

    private nonisolated func listedStacks() throws -> [TrashStack] {
        try trashFolder.items(prefetching: [.isDirectoryKey])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }  // else left alone
            .map { stack in
                let notes = (try? Self.noteFiles(in: stack, prefetching: Self.trashDateKeys)) ?? []  // only its order
                return TrashStack(
                    url: stack, trashed: notes.compactMap(Self.trashedDate(of:)).max() ?? .distantPast)
            }
            .sorted { $0.trashed > $1.trashed }
    }

    /// A folder directly inside the trash.
    private nonisolated func isStack(_ url: URL) -> Bool {
        url.deletingLastPathComponent().isSameFile(as: trashFolder)
    }

    /// Puts a note from the trash back, named after its title. A note from a stack goes into its notebook, made
    /// again when it is gone, or into the notes folder when `returnsToNotebook` is false; a loose note always goes into
    /// the notes folder. A stack left empty is removed.
    public func restoreFromTrash(_ url: URL, returnsToNotebook: Bool = true, untitledPrefix: String) throws -> URL {
        let stack = url.deletingLastPathComponent()
        let isStacked = isStack(stack)
        let place =
            isStacked && returnsToNotebook ? try notebook(of: stack, untitledPrefix: untitledPrefix) : folder
        let back = try moveOut(url, into: place, untitledPrefix: untitledPrefix)
        if isStacked { _ = try? removeIfEmpty(stack) }  // left, it is an empty stack
        return back
    }

    /// The notebook the notes of `stack` go back into, made again when it is gone; the notes folder when they come from
    /// one of Leaf's own folders, which is no notebook.
    private func notebook(of stack: URL, untitledPrefix: String) throws -> URL {
        let name = stack.lastPathComponent
        guard !isOwnFolder(folder.appending(path: name)) else { return folder }
        return try createNotebook(named: name, untitledPrefix: untitledPrefix)
    }

    /// Puts every note of a stack back into its notebook, made again when it is gone (`notebook(of:untitledPrefix:)`).
    /// - Returns: the notebook.
    public func restoreStack(_ stack: URL, untitledPrefix: String) throws -> URL {
        guard isStack(stack) else { throw NoteStoreError.notInTrash(stack) }
        let notes = try Self.noteFiles(in: stack)  // first: a stack that cannot be listed makes no notebook
        let notebook = try notebook(of: stack, untitledPrefix: untitledPrefix)
        for note in notes {
            _ = try moveOut(note, into: notebook, untitledPrefix: untitledPrefix)
        }
        _ = try? removeIfEmpty(stack)  // left, it is an empty stack
        return notebook
    }

    /// Puts everything in the trash back: loose notes into the notes folder, each stack into its notebook.
    /// - Returns: how many notes went back.
    @discardableResult
    public func restoreAll(untitledPrefix: String) throws -> Int {
        var restored = 0
        for note in try Self.noteFiles(in: trashFolder) {
            _ = try moveOut(note, into: folder, untitledPrefix: untitledPrefix)
            restored += 1
        }
        for stack in try listedStacks() {
            restored += try Self.noteFiles(in: stack.url).count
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
        guard from.isSameFile(as: trashFolder) || isStack(from) else { throw NoteStoreError.notInTrash(url) }
        try requireHeld(url)  // a trash that is a link out of the notes folder: what it leads to is not Leaf's
        // One that cannot be read still goes, as asked; the pictures it links are not known, and stay.
        let text = (try? coordinatedRead(url)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        try Self.coordinated(writing: url, options: .forDeleting) { try FileManager.default.removeItem(at: $0) }
        if isStack(from) { _ = try? removeIfEmpty(from) }  // left, it is an empty stack
        return text
    }

    /// The pictures in `attachments` that deleted notes linked to go to the macOS Trash once no file in the notes
    /// folder (notebooks, archive and trash included), the archives or the recovery journal names them (ADR-0015). A
    /// picture another note still links to stays, and so does one another notes folder may show (`shared(among:)`), and
    /// every picture when that cannot be known for sure.
    private func discardPictures(linkedFrom texts: [String]) {
        let pictures = Attachments.files(linkedFrom: texts, notesFolder: folder)
        guard !pictures.isEmpty else { return }
        guard
            let named = Attachments.stillNamed(
                pictures, inFilesUnder: linkPlaces, journal: recoveryFolder, skipping: Attachments.folder(in: folder))
        else { return }
        let kept = named.union(shared(among: pictures))
        for picture in pictures where !kept.contains(picture) {
            try? discardPicture(picture)  // one the macOS Trash does not take stays
        }
    }

    /// The macOS Trash, under file coordination, so a picture removed by mistake can still be put back.
    static func moveToSystemTrash(_ url: URL) throws {
        try coordinated(writing: url, options: .forDeleting) {
            try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
        }
    }

    /// Deletes every note of a stack for good, then the stack, once nothing else is in it.
    public func deleteStack(_ stack: URL) throws {
        guard isStack(stack) else { throw NoteStoreError.notInTrash(stack) }
        var texts: [String] = []
        defer { discardPictures(linkedFrom: texts) }  // one look for links, after every note has gone
        for note in try Self.noteFiles(in: stack) { texts.append(try remove(note)) }
    }

    /// Deletes for good the notes that went into the trash before `date` (all of them by default), in stacks too.
    /// - Returns: how many were deleted.
    @discardableResult
    public func emptyTrash(trashedBefore date: Date = .distantFuture) throws -> Int {
        let notes =
            try Self.noteFiles(in: trashFolder, prefetching: Self.trashDateKeys)
            + listedStacks().flatMap { try Self.noteFiles(in: $0.url, prefetching: Self.trashDateKeys) }
        var texts: [String] = []
        defer { discardPictures(linkedFrom: texts) }
        for url in notes {
            guard let trashed = Self.trashedDate(of: url), trashed < date else { continue }
            texts.append(try remove(url))
        }
        return texts.count
    }

    /// Removes a folder once nothing but Finder's `.DS_Store` is left in it, never with what comes into it meanwhile.
    /// - Returns: false when something else kept it.
    @discardableResult
    private func removeIfEmpty(_ folder: URL) throws -> Bool {
        let left = try folder.items(options: [])
        guard left.allSatisfy({ $0.lastPathComponent == ".DS_Store" }) else { return false }
        var isRemoved = true
        try Self.coordinated(writing: folder, options: .forDeleting) { folder in
            try? FileManager.default.removeItem(at: folder.appending(path: ".DS_Store"))  // left, the folder stays
            // Refuses a folder that holds anything. Of a link only the link goes, not the folder it leads to.
            guard Darwin.remove(folder.path) != 0 else { return }
            guard errno == ENOTEMPTY else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            isRemoved = false
        }
        return isRemoved
    }

    // MARK: Plain originals of sealed pictures

    /// Deletes for good each of `originals` that no file under the notes folder or the archive names, nor any text
    /// `openTexts` gives (the open notes, which the files cannot show yet), asked again after the walk: not to the
    /// macOS Trash, where a readable copy would defeat the encryption. While any file may name one and cannot be read
    /// (a version 1 or 2 note among them), they all stay, held back and remembered on the list unless `remembers` is
    /// false (ADR-0020).
    public func removeOriginals(
        _ originals: [URL], keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String],
        remembers: Bool = true
    ) async -> PictureRemovalReport {
        // Each original as it is before the check: only that file is removed. Remembered, every one is on the list
        // before any is removed, so a quit midway leaves a record the next retry finishes; afterwards the list keeps
        // only those still held back. One that cannot be looked at now only stays in place, and so
        // does every one when the list cannot take them: none is removed with no record.
        let entries = entries(of: originals)
        let areListed = remembers && (try? list(entries)) != nil  // else none is removed, as above
        var removal = await sweep(
            originals, keepingThoseNamedIn: openTexts, heldAs: remembers && !areListed ? [] : entries)
        if areListed {
            settle(checked(entries, against: removal))
        } else if remembers {
            removal.unrecorded = removal.shared + removal.heldBack
            (removal.shared, removal.heldBack, removal.olderNotes, removal.partlyListedNotes) = ([], [], [], [])
        }
        return removal
    }

    /// After a sealed save that failed: removes the sealed `copies` its pictures were written to, which only its text
    /// links, once nothing can write that text: no journal entry of the note waits. One waits when the write itself
    /// failed, and the next launch may write it back: they wait with it, until a later save of the note replaces it.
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
            // One left is unreadable without its key.
            try? Self.coordinated(writing: copy, options: .forDeleting) { url in
                guard isOriginal(url) else { throw CocoaError(.fileNoSuchFile) }
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Throws `heldBackListUnavailable` unless the list can take entries now: it can be read (or there is none yet),
    /// and the file, or the folder it is written in, can be written. The app asks before it seals a note's pictures at
    /// a switch or a hide: a save that holds originals back would be refused, and the copies thrown away, every time.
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
        originals.filter(isOriginal).compactMap {
            // One that cannot be looked at only stays in place.
            try? HeldBackEntry.current(at: HeldBackEntry.path(of: $0), heldBackIn: folder)
        }
    }

    /// The entries of `held` that leave the list after the check that gave `removal`: removed, named by another note
    /// (its picture now), or not a file to remove at all. One held back through a link stays listed: it tells the notes
    /// folder the picture lies in that notes it does not read may show it.
    private func checked(_ held: [HeldBackEntry], against removal: PictureRemovalReport) -> Set<HeldBackEntry> {
        let stillHeld = Set((removal.shared + removal.heldBack).map(HeldBackEntry.path))
        return Set(
            held.filter {
                !stillHeld.contains(HeldBackEntry.path(of: URL(filePath: $0.path))) && !$0.isPossiblyShared
            })
    }

    /// Runs the same check on this notes folder's originals on the list, each still the file that was held back, and
    /// removes what now passes. Called whenever a note is upgraded, deleted forever or leaves the folder (ADR-0020).
    @discardableResult
    public func retryHeldBack(keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String]) async
        -> PictureRemovalReport
    {
        let read = try? Self.listChange.withLockUnchecked { try heldBackEntries() }  // unreadable: it waits
        guard let listed = read else { return PictureRemovalReport() }
        let attachments = Attachments.folder(in: folder)
        var settled: Set<HeldBackEntry> = []
        var same: [HeldBackEntry] = []
        // Another notes folder's entries are not this store's to judge: they stay as they are.
        for entry in listed
        where !entry.isOwn(ofAnotherThan: folder) && URL(filePath: entry.path).isInside(attachments) {
            do {
                if try HeldBackEntry.current(at: entry.path)?.isSameFile(as: entry) == true {
                    same.append(entry)
                } else if !entry.isPossiblyShared, entry.isDeleted {
                    // It leaves the list once it is deleted, not while it is only moved: another notes folder may have
                    // it now. One another notes folder may show stays: those notes show what is
                    // put back under its name.
                    settled.insert(entry)
                }
            } catch {
                continue  // cannot be looked at now: it stays listed, for a later try
            }
        }
        let removal = await sweep(
            same.map { URL(filePath: $0.path) }, keepingThoseNamedIn: openTexts, heldAs: same)
        settle(settled.union(checked(same, against: removal)))
        return removal
    }

    /// After a Remove Encryption whose write failed: deletes for good the plain `pictures` unsealing wrote for `note`,
    /// but only while nothing can link them: the note's file is still sealed, and no journal entry of the note waits,
    /// whose plain text the next launch would put back with their names in it. Answers those kept.
    public func removeWrittenBack(_ pictures: [URL], of note: Note) -> [URL] {
        guard !pictures.isEmpty, !hasJournalEntry(for: note.id),
            let disk = try? coordinatedRead(urls[note.id] ?? note.url),  // gone or unreadable: they stay
            NoteCipher.isSealed(NoteText(parsing: String(decoding: disk, as: UTF8.self)).body)
        else { return pictures }
        return pictures.filter { picture in
            do {
                try Self.coordinated(writing: picture, options: .forDeleting) { url in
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
    /// hold one; a file that does not decode is no entry.
    private func hasJournalEntry(for id: UUID) -> Bool {
        guard let files = try? recoveryFolder.items(options: []) else { return true }  // it may hold one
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

    /// Sorts `originals` into removed, named elsewhere, shared and held back. Only a regular file in `attachments` is
    /// ever looked at, judged on the file itself and never on a link's target: the list is a file anyone can edit. An
    /// original with an entry (in `entries`, read before the check) is removed only while it is still that file.
    private func sweep(
        _ originals: [URL], keepingThoseNamedIn openTexts: @MainActor @Sendable () -> [String],
        heldAs entries: [HeldBackEntry]
    ) async -> PictureRemovalReport {
        let held = Dictionary(
            entries.map { (HeldBackEntry.path(of: URL(filePath: $0.path)), $0) },
            uniquingKeysWith: { first, _ in first })
        let texts = await openTexts()
        var removal = PictureRemovalReport()
        var seen: Set<String> = []
        var unnamed: [URL] = []
        for original in originals where isOriginal(original) && seen.insert(HeldBackEntry.path(of: original)).inserted {
            if texts.contains(where: { Attachments.names(original.lastPathComponent, in: $0) }) {
                removal.namedElsewhere.append(original)
            } else {
                unnamed.append(original)
            }
        }
        guard !unnamed.isEmpty else { return removal }
        let shared = shared(among: unnamed)
        removal.shared = unnamed.filter(shared.contains)
        unnamed.removeAll(where: shared.contains)
        guard !unnamed.isEmpty else { return removal }
        // A save meanwhile may write a note the walk has passed, and let go of its editor before the open texts are
        // read again; a failed one leaves its entry, unread. A newer store may have moved a note out of this one's
        // places.
        let changes = journalChangeCount
        guard let named = await lookForLinks(to: unnamed) else {
            removal.heldBack += unnamed
            (removal.olderNotes, removal.partlyListedNotes) = await notesWithUnknownLinks()
            return removal
        }
        // Read again: a link pasted into an open note during the walk keeps its picture.
        let textsNow = await openTexts()
        guard journalChangeCount == changes, isNewestStore else {
            removal.heldBack += unnamed
            return removal
        }
        let sharedNow = self.shared(among: unnamed)
        for original in unnamed {
            guard !named.contains(original),
                !textsNow.contains(where: { Attachments.names(original.lastPathComponent, in: $0) })
            else {
                removal.namedElsewhere.append(original)
                continue
            }
            guard !sharedNow.contains(original) else {
                removal.shared.append(original)
                continue
            }
            // Which file it was could not be read before the check: it stays in place.
            guard let entry = held[HeldBackEntry.path(of: original)] else {
                removal.heldBack.append(original)
                continue
            }
            beforeRemovingOriginal(original)
            do {
                try Self.coordinated(writing: original, options: .forDeleting) { url in
                    // Changed since it was checked: no longer a regular file in `attachments`, another file in its
                    // place while the folder was read, or a link in the folder's place.
                    guard isOriginal(url), entry.isFile(at: url.path), !Attachments.mayBeShared(in: folder) else {
                        throw CocoaError(.fileNoSuchFile)
                    }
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

    /// `Attachments.stillNamed` over the notes folder, the archives and the recovery journal: off the store's queue,
    /// since it reads every file, so a save never waits for it.
    @concurrent
    private nonisolated func lookForLinks(to pictures: [URL]) async -> Set<URL>? {
        Attachments.stillNamed(
            pictures, inFilesUnder: linkPlaces, journal: recoveryFolder, skipping: Attachments.folder(in: folder),
            trustsVersion3: true, walking: lookingForLinks)
    }

    /// The folders whose files may link a picture: the notes folder, and each archive that lies elsewhere, the one in
    /// use and those used before.
    private nonisolated var linkPlaces: [URL] {
        var places = [folder]
        for archive in [archiveFolder] + pastArchives
        where !places.contains(where: { archive.isInside($0) }) && Self.mayHoldNotes(archive) {
            places.append(archive)
        }
        return places
    }

    /// Whether an archive folder may hold notes. One not made yet, in a folder that is there, holds nothing; one whose
    /// folder is missing too may be on a disk that is not there now, and is read as one that cannot be. So is one Leaf
    /// cannot look at, and one under `/Volumes`, where a disk not mounted leaves nothing or an empty mount point.
    private nonisolated static func mayHoldNotes(_ archive: URL) -> Bool {
        let manager = FileManager.default
        var isFolder: ObjCBool = false
        do {
            _ = try manager.attributesOfItem(atPath: archive.path)  // a link too, even to a disk not there now
        } catch CocoaError.fileReadNoSuchFile {
            if !archive.isInside(URL(filePath: "/Volumes")),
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

    /// Those of `pictures` that notes this store does not read may show: all of them while its folder of pictures is a
    /// link or the held-back list cannot be read, else those the held-back list says another notes folder may show
    /// through its own link.
    private func shared(among pictures: [URL]) -> Set<URL> {
        guard !Attachments.mayBeShared(in: folder),
            // Not known, as said above: any of them may be.
            let listed = try? Self.listChange.withLockUnchecked({ try heldBackEntries() })
        else { return Set(pictures) }
        return Set(pictures.filter { picture in listed.contains { $0.mayBeShown(at: picture) } })
    }

    /// Whether `url` is a regular file inside `attachments`, not a link: the only kind of file removed as an original.
    private nonisolated func isOriginal(_ url: URL) -> Bool {
        let attachments = Attachments.folder(in: folder)
        // One that cannot be looked at is none, and stays.
        let type = try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        return type == .typeRegular && url.isInside(attachments) && !url.isSameFile(as: attachments)
    }

    /// Whether no store was opened for this recovery folder after this one.
    private nonisolated var isNewestStore: Bool {
        Self.storesOpened.withLock { $0[journalKey] == opening }
    }

    /// The sealed notes that may link any plain picture, in the notes folder, its notebooks, the trash and its stacks,
    /// and the archives, the one in use and those used before. Those an older build wrote, of version 1 or 2, or of
    /// version 3 without a `plain-links` list this build trusts: one unlock each lets Leaf finish (one in an archive
    /// used before is named all the same). And those whose list a name was left out of (`PictureSealing.unlistedMark`),
    /// until the picture is there or the link changes. Off the store's queue, as `lookForLinks`.
    @concurrent
    private nonisolated func notesWithUnknownLinks() async -> (older: [URL], partlyListed: [URL]) {
        let places = [folder, trashFolder, archiveFolder] + pastArchives + notebooks() + trashStacks().map(\.url)
        var older: [URL] = []
        var partlyListed: [URL] = []
        // What cannot be listed is left out: this only names the notes to look at.
        for note in places.flatMap({ (try? Self.noteFiles(in: $0)) ?? [] }) {
            guard let data = try? Data(contentsOf: note) else { continue }  // left out too
            let text = NoteText(parsing: String(decoding: data, as: UTF8.self))
            guard let version = NoteCipher.version(of: text.body), (1...3).contains(version),
                !Attachments.listsItsPlainLinks(text)
            else { continue }
            if version == 3, let list = text[PictureSealing.plainLinksKey], PictureSealing.isPartial(list) {
                partlyListed.append(note)
            } else {
                older.append(note)
            }
        }
        return (older, partlyListed)
    }

    /// The entries on the held-back list, none when there is no list. Throws when it exists and cannot be read: its
    /// entries may still be needed, so it is never written over. One that reads but does not
    /// decode is set aside whole, beside it, and a new list starts: left in place, it would keep every later picture
    /// from being sealed. Called holding `listChange`: unheld, it could set aside a list
    /// another store has just written anew.
    private func heldBackEntries() throws -> [HeldBackEntry] {
        let data: Data
        do {
            data = try Data(contentsOf: heldBackList)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        do {
            let listed = try JSONDecoder().decode([HeldBackEntry].self, from: data)
            // Renamed or moved since, this notes folder is where its entries say from now on.
            let entries = listed.map { $0.following(folder) }
            if entries != listed { try? writeHeldBack(entries) }  // not written, they follow again at the next read
            return entries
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

    // MARK: Conflict versions iCloud keeps

    /// The versions iCloud holds in conflict with the file at `url`; none for a file outside iCloud.
    private static func unresolvedConflictVersions(of url: URL) -> [ConflictVersion] {
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: url.resolvingSymlinksInPath()) ?? []).map { version in
            ConflictVersion(url: version.url) { version.isResolved = true }
        }
    }

    /// Writes every version iCloud holds in conflict with the file at `url`, whose bytes are `data`, as a conflict copy
    /// beside it, and only then marks it resolved; one with the file's own bytes needs no copy. A version that cannot
    /// be read or written stays unresolved for the next time the note is read, and so does one of a note in the trash,
    /// where the copy would be deleted with it.
    private func keepConflictVersions(of url: URL, besides data: Data) {
        guard !url.isInside(trashFolder) else { return }
        for version in conflictVersions(url) {
            guard let theirs = try? coordinatedRead(version.url) else { continue }  // as said above
            let digest = SHA256.hash(data: theirs)
            let isKept = keptVersions[url]?[digest].map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            if theirs != data, !isKept {
                guard let copy = try? Self.writeConflictCopy(theirs, of: url) else { continue }  // as said above
                keptVersions[url, default: [:]][digest] = copy
            }
            version.markResolved()
        }
    }

    // MARK: Changes made on disk

    /// The note as it is now on disk, if the file changed since we last read or wrote it, or was renamed or moved
    /// outside Leaf since `note` was taken: its `url` is then the new place, and its text may be the same. Returns
    /// `nil` when unchanged or deleted. Only reload into the editor when there are no unsaved edits, then call
    /// `acceptDiskVersion`; if the editor could not take it, just save, which merges or keeps a conflict copy. An
    /// unlocked note comes back unlocked, its new version opened with its key (which throws when another password
    /// sealed it); a locked one comes back locked.
    public func reloadIfChanged(_ note: Note) throws -> Note? {
        let place = note.url
        let note = current(note)
        guard FileManager.default.fileExists(atPath: note.url.path) else { return nil }
        let data = try coordinatedRead(note.url)
        keepConflictVersions(of: note.url, besides: data)
        identities[note.id] = FileIdentity(of: note.url)  // written again by another program, it may be a new one
        let digest = SHA256.hash(data: data)
        guard bases[note.id].flatMap({ $0 }) != digest || note.url != place else { return nil }
        guard let string = String(validating: data, as: UTF8.self) else { throw NoteStoreError.notUTF8(note.url) }
        var disk = NoteText(parsing: string)
        let isSealed = NoteCipher.isSealed(disk.body)
        var lock: NoteLock?
        if isSealed, let key = note.lock {
            disk = try disk.opened(with: key)
            lock = key
        }
        var text = disk
        text[Self.idKey] = note.id.uuidString
        if text[Self.createdKey] == nil { text[Self.createdKey] = note.text[Self.createdKey] }
        pendingDisk[note.id] = DiskVersion(
            digest: digest, text: disk.text, isSealed: isSealed, shown: text, file: lock == nil ? nil : string)
        return Note(id: note.id, url: note.url, text: text, lock: lock)
    }

    /// Makes the version `reloadIfChanged` answered with as `reloaded` the new base, once the editor shows it. A
    /// version read since by another reader is not the one in view: it stays a change made outside, merged at the next
    /// save.
    public func acceptDiskVersion(of reloaded: Note) {
        let id = reloaded.id
        guard let disk = pendingDisk[id], disk.shown == reloaded.text else { return }
        pendingDisk[id] = nil
        bases[id] = disk.digest
        baseTexts[id] = disk.text
        sealedTexts[id] = disk.file
        if disk.isSealed { encrypted.insert(id) } else { encrypted.remove(id) }
    }

    /// Makes `note`'s text the base again, so the file on disk counts as changed outside Leaf at the next save.
    public func setBase(_ note: Note) {
        bases[note.id] = SHA256.hash(data: Data(note.text.text.utf8))
        baseTexts[note.id] = note.text.text
    }

    // MARK: Listing and finding notes

    /// Summaries of the notes in `folder` (the notes folder unless given; not subfolders or hidden files), unsorted.
    /// It reads files only and needs nothing of the store's state, so it runs off the store's queue: a save never
    /// waits behind a scan of the whole folder (audit CP-3). Files are replaced atomically, so each read sees
    /// either the old or the new version.
    @concurrent
    public nonisolated func summaries(in folder: URL? = nil) async -> [NoteSummary] {
        // ponytail: reads every file each time; a cache keyed by modification date would serve large folders.
        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey]
        // What cannot be listed or read is not shown, and never deletes itself; its notebook, deleted, takes it along.
        let files = (try? Self.noteFiles(in: folder ?? self.folder, prefetching: keys)) ?? []
        return files.compactMap { url in
            // One that cannot be read is not shown either.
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

    /// Finds the file of a note by its `id`: where the store last put it, else by reading the notes folder and its
    /// notebooks. Never one in the trash.
    public func url(forNoteID id: UUID) -> URL? {
        if let url = urls[id], FileManager.default.fileExists(atPath: url.path), !url.isInside(trashFolder) {
            return url
        }
        return files(ofNoteID: id, in: [folder] + notebooks()).first { _ in true }
    }

    /// The notes in `folders` whose frontmatter holds `id`, read one by one as they are asked for. What cannot be
    /// listed or read is passed over: the note is not found there.
    // ponytail: reads every note file until it is found; an id → path cache if large folders make it slow.
    private nonisolated func files(ofNoteID id: UUID, in folders: [URL]) -> some Sequence<URL> {
        Self.noteFiles(in: folders).lazy.filter { file in
            guard let data = try? Data(contentsOf: file),  // as said above
                let string = String(validating: data, as: UTF8.self)
            else { return false }
            return NoteText(parsing: string)[Self.idKey].flatMap(UUID.init(uuidString:)) == id
        }
    }

    /// The notes in each of `folders`, listed as they are asked for; one that cannot be listed is passed over.
    private static func noteFiles(in folders: [URL]) -> some Sequence<URL> {
        folders.lazy.flatMap { (try? noteFiles(in: $0)) ?? [] }  // as said above
    }

    /// The notes in a folder: regular `.md` files at the top level, hidden files skipped.
    private static func noteFiles(in folder: URL, prefetching keys: [URLResourceKey] = []) throws -> [URL] {
        try folder.items(prefetching: keys + [.isRegularFileKey]).filter {
            $0.pathExtension.lowercased() == "md"
                // One that cannot be looked at is left out, and stays as it is.
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        }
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
    /// keeps its key, and its frontmatter plain (ADR-0020).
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
        // (ADR-0020).
        let file = baseTexts[note.id] ?? note.text.text
        let base = NoteText(parsing: file)
        if NoteCipher.isSealed(base.body) {
            encrypted.insert(note.id)
            if let opened = try? base.opened(with: key) {  // else it stays sealed, as above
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
    /// change made elsewhere is kept as a conflict copy rather than merged over lines it never had (ADR-0020).
    private static func lockedBase(_ file: String, showing locked: Note) -> String {
        var base = NoteText(parsing: file)
        if base.frontmatter == locked.text.frontmatter { base.body = locked.body }
        return base.text
    }

    /// Writes an unlocked note in plain text again, without its hint or the `plain-links` list: Leaf's frontmatter
    /// lines first, then the person's, as an unlock gives them (ADR-0020).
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

    /// The notebooks: folders directly inside the notes folder, sorted by name. Hidden folders (the trash) and Leaf's
    /// own (`isOwnFolder`) are not notebooks. One of those that is not the archive in use shows while a note lies in
    /// it, put there in Finder or by an earlier build, so that no note is out of reach.
    public nonisolated func notebooks() -> [URL] {
        // What cannot be listed or looked at is not shown. A note deleted from it lies loose in the trash, in no stack.
        let items = (try? folder.items(prefetching: [.isDirectoryKey, .isPackageKey])) ?? []
        return
            items
            .filter { url in
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])  // as above
                guard values?.isDirectory == true, values?.isPackage != true else { return false }
                guard isOwnFolder(url) else { return true }
                return !url.isSameFile(as: archiveFolder) && (try? Attachments.holdsNotes(url)) == true  // as above
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Whether `notebook` is where this folder keeps its notebooks, directly inside it, even when it was deleted
    /// meanwhile. One of another notes folder, nested in this one or holding it, is not.
    public nonisolated func holdsNotebook(_ notebook: URL) -> Bool {
        notebook.deletingLastPathComponent().isSameFile(as: folder)
    }

    /// Whether `name` is that of a folder Leaf keeps in the notes folder, the pictures' or the archive, in any letter
    /// case: most disks do not tell it apart, and the folder may be synced to one that does not.
    static func isOwnFolderName(_ name: String) -> Bool {
        [Attachments.folderName, archiveName].contains { name.caseInsensitiveCompare($0) == .orderedSame }
    }

    /// Whether a folder directly inside the notes folder is one of Leaf's own, which no notebook may be: it has the
    /// name of one, or it is the archive in use.
    private nonisolated func isOwnFolder(_ url: URL) -> Bool {
        Self.isOwnFolderName(url.lastPathComponent) || url.isSameFile(as: archiveFolder)
    }

    /// Makes a notebook, or answers the one of that name that is already there.
    public func createNotebook(named name: String, untitledPrefix: String) throws -> URL {
        let fileName = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: untitledPrefix)
        let url = folder.appending(path: (fileName as NSString).deletingPathExtension, directoryHint: .isDirectory)
        guard !isOwnFolder(url) else { throw NoteStoreError.notANotebook(url) }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Gives a notebook a new name. Its notes move with it, so the notes open in Leaf and any journal entries
    /// follow them. A name another folder already has is refused; a new spelling of its own name ("Work" to
    /// "work") is a rename, also on a volume that ignores letter case.
    public func renameNotebook(_ notebook: URL, to name: String, untitledPrefix: String) throws -> URL {
        // The folder of pictures, shown for the notes in it, would take away the pictures every note links.
        guard notebooks().contains(where: { $0.isSameFile(as: notebook) }),
            !notebook.isSameFile(as: Attachments.folder(in: folder))
        else { throw NoteStoreError.notANotebook(notebook) }
        let fileName = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: untitledPrefix)
        let target = folder.appending(path: (fileName as NSString).deletingPathExtension, directoryHint: .isDirectory)
        guard !isOwnFolder(target) else { throw NoteStoreError.notANotebook(target) }
        // Resolving a path spells it as the disk does, so only the name itself tells a new spelling apart.
        if target.isSameFile(as: notebook),
            target.lastPathComponent == notebook.resolvingSymlinksInPath().lastPathComponent
        {
            return notebook
        }
        try coordinatedMove(notebook, to: target)
        for (id, url) in urls where url.deletingLastPathComponent().isSameFile(as: notebook) {
            urls[id] = target.appending(path: url.lastPathComponent)
        }
        return target
    }

    /// Deletes a notebook: its notes move into the notes folder (`keepsNotes`) or go to the trash as its stack,
    /// then the folder goes, once nothing else is in it.
    /// - Returns: false when other files (not notes) kept the folder.
    @discardableResult
    public func deleteNotebook(_ notebook: URL, keepsNotes: Bool) throws -> Bool {
        guard notebooks().contains(where: { $0.isSameFile(as: notebook) }) else {
            throw NoteStoreError.notANotebook(notebook)
        }
        for note in try Self.noteFiles(in: notebook) {
            _ = keepsNotes ? try move(note, toNotebook: nil) : try moveToTrash(note)
        }
        return try removeIfEmpty(notebook)
    }

    /// Moves a note into a notebook, or back into the notes folder itself (`notebook` nil), keeping its name (with
    /// a number when the name is taken). The file moves byte for byte, like archiving.
    public func move(_ url: URL, toNotebook notebook: URL?) throws -> URL {
        let target = notebook ?? folder
        guard holdsNotesByTitle(target) else { throw NoteStoreError.notANotebook(target) }
        if url.deletingLastPathComponent().isSameFile(as: target) { return url }
        let destination = NoteNaming.availableURL(for: url.lastPathComponent, in: target)
        let id = id(of: url)
        try coordinatedMove(url, to: destination)
        if let id { urls[id] = destination }
        return destination
    }

    /// The id of the note the store knows at `url`. Asked before a move: once the file is gone, its path no longer
    /// resolves, and `/var/…` and `/private/var/…` would not be taken for the same place.
    private func id(of url: URL) -> UUID? {
        urls.first { $0.value.isSameFile(as: url) }?.key
    }

    /// The notes folder or one of its notebooks: the places whose notes are named after their titles.
    private nonisolated func holdsNotesByTitle(_ folder: URL) -> Bool {
        folder.isSameFile(as: self.folder) || notebooks().contains { $0.isSameFile(as: folder) }
    }

    // MARK: Pins, colours and self-deletion

    /// Pins or unpins a note (the `pinned` frontmatter key) and saves it. The file keeps its modification date:
    /// pinning is not an edit, so "Date Modified" order does not change. (Sync and conflict checks compare content.)
    public func setPinned(_ isPinned: Bool, for note: Note) throws -> Note {
        try setOwnKey(Self.pinnedKey, to: isPinned ? "true" : nil, for: note)
    }

    /// Gives a note a colour label (the `color` frontmatter key), or takes it away. Like pinning, not an edit: the
    /// file keeps its modification date, and everything else in it stays as it was.
    public func setColor(_ color: NoteColor?, for note: Note) throws -> Note {
        try setOwnKey(Self.colorKey, to: color?.rawValue, for: note)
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
        // A date that cannot be kept only moves the note in "Date Modified" order.
        let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        var note = note
        note.text = change(note.text)
        let saved = try save(note)
        if let modified {
            try? FileManager.default.setAttributes(  // as above
                [.modificationDate: modified], ofItemAtPath: saved.url.path)
            identities[saved.id] = FileIdentity(of: saved.url)  // with the date it keeps
        }
        return saved
    }

    /// Delete When Unused: the note goes to the trash after `days` without an edit, or never (nil). Like a pin, not an
    /// edit: the file keeps its modification date.
    public func setSelfDelete(after days: Int?, for note: Note, today: Date = Date()) throws -> Note {
        try changeOwnKeys(of: note) { SelfDelete.setting(days, on: $0, today: today) }
    }

    /// Moves a self-deleting note whose day has come into the trash. The file is read again here, so an edit saved
    /// since the caller looked keeps it; a pinned note, or one in an archive, in use or not, or the trash, stays.
    /// - Returns: where it went, or nil when it stays.
    public func trashIfDue(_ url: URL, today: Date = Date(), calendar: Calendar = .current) throws -> URL? {
        // A folder that is or holds the notes folder makes nothing in there archived.
        let archives = url.isInside(folder) ? archives.filter { !folder.isInside($0) } : archives
        guard !(archives + [trashFolder]).contains(where: { url.isInside($0) }),
            let data = try? coordinatedRead(url),  // cannot be read: it stays
            let string = String(validating: data, as: UTF8.self),
            SelfDelete.isDue(NoteText(parsing: string), today: today, calendar: calendar)
        else { return nil }
        return try moveToTrash(url)
    }

    // MARK: Recovery

    /// Replays saves that were interrupted by a crash. Call once at launch, before opening notes.
    /// Throws when the journal cannot be listed, or a parked entry's date cannot be read: the entries wait for the
    /// next launch, and a later save moves the note's old entry aside before writing its own.
    public func recoverPendingSaves() throws -> [RecoveryOutcome] {
        let entries: [URL]
        do {
            entries = try recoveryFolder.items(options: [])
        } catch {
            isRecoveryIncomplete = true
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
            isRecoveryIncomplete = true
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
                if let id = UUID(uuidString: String(name.prefix(Self.idLength))) {
                    heldBack.insert(id)
                    if name.count == Self.idLength {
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
        var entry = entry
        // Only the hash is known of what the save began with: a file changed since is not taken for the note.
        if let place = movedFile(of: entry.id, from: entry.url, base: entry.base, text: nil) { entry.url = place }
        let data = Data(entry.text.utf8)
        let disk = try existingData(at: entry.url)
        if disk == data { return .alreadySaved(entry.url) }
        if disk == nil || (entry.base != nil && entry.base == disk.map({ SHA256.hash(data: $0).hex })) {
            // Its folder may be gone: made again, the text is back where it was (audit DS-15).
            try FileManager.default.createDirectory(
                at: entry.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.coordinated(writing: entry.url) { try Self.safeWrite(data, to: $0) }
            return .restored(entry.url)
        }
        var text = NoteText(parsing: entry.text)
        text[Self.idKey] = UUID().uuidString
        let copy = NoteNaming.conflictURL(
            for: entry.url, date: Date(), isEncrypted: NoteCipher.isSealed(text.body))
        try Self.coordinated(writing: copy) { try Self.safeWrite(Data(text.text.utf8), to: $0) }
        return .savedAsConflictCopy(copy)
    }

    /// The journal file of a note's own entry.
    func journalURL(for id: UUID) -> URL {
        recoveryFolder.appending(path: "\(id.uuidString).json")
    }

    /// Writes a save into the recovery journal, before the note's file is touched.
    func writeJournal(_ entry: RecoveryEntry) throws {
        defer { countJournalChange() }  // once the entry is there: a sweep that reads the count after it finds it
        try FileManager.default.createDirectory(at: recoveryFolder, withIntermediateDirectories: true)
        // A failed recovery's text: moved aside, or this save fails instead.
        if unparked.contains(entry.id) || (isRecoveryIncomplete && !journaledHere.contains(entry.id)) {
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

    /// This recovery folder's count in `journalChanges`.
    private nonisolated var journalChangeCount: Int {
        Self.journalChanges.withLock { $0[journalKey, default: 0] }
    }

    /// Counts a change of this recovery folder's journal.
    private nonisolated func countJournalChange() {
        Self.journalChanges.withLock { $0[journalKey, default: 0] += 1 }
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

    /// A file's modification date; a file system that keeps none throws.
    static func modificationDate(_ url: URL) throws -> Date {
        guard let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
            throw CocoaError(.fileReadUnknown)
        }
        return date
    }

    /// Keeps `data`, another version of the note at `url`, beside it as a note of its own.
    /// - Returns: the copy.
    @discardableResult
    private static func writeConflictCopy(_ data: Data, of url: URL) throws -> URL {
        var copy = data
        var isEncrypted = false
        if let string = String(validating: data, as: UTF8.self) {
            var text = NoteText(parsing: string)
            isEncrypted = NoteCipher.isSealed(text.body)
            if text[Self.idKey] != nil { text[Self.idKey] = UUID().uuidString }  // the copy is a separate note
            // Kept for good: a copy that trashed itself could go before anyone saw it.
            for key in [SelfDelete.periodKey, SelfDelete.dateKey] where text[key] != nil { text[key] = nil }
            copy = Data(text.text.utf8)
        }
        let target = NoteNaming.conflictURL(for: url, date: Date(), isEncrypted: isEncrypted)
        try Self.safeWrite(copy, to: target)
        return target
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
        let descriptor = Darwin.open(url.path, O_WRONLY | O_CREAT | O_TRUNC, newFileMode)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        try data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            guard let start = buffer.baseAddress else { return }  // no bytes to write
            var offset = 0
            while offset < buffer.count {
                let written = write(descriptor, start + offset, buffer.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                offset += written
            }
        }
        // F_FULLFSYNC asks the drive to flush its cache; some file systems (e.g. SMB) only support fsync.
        if fcntl(descriptor, F_FULLFSYNC) != 0, fsync(descriptor) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private func coordinatedRead(_ url: URL) throws -> Data {
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))  // until the coordinator answers
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try Data(contentsOf: url) }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    /// Only a file this store holds moves or is deleted for good: one of another notes folder, shown by a gallery that
    /// still holds the folder left in Settings, would leave that folder for this one's trash, archive or notebooks. Nor
    /// does one in an archive used before: it may be that folder's.
    private func requireHeld(_ url: URL) throws {
        guard url.isInside(folder) || url.isInside(archiveFolder) else {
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
        for file in try recoveryFolder.items(options: []) where file.pathExtension == "json" {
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
            if entry.url.isSameFile(as: source) {
                entry.url = target
            } else if entry.url.deletingLastPathComponent().isSameFile(as: source) {
                entry.url = target.appending(path: entry.url.lastPathComponent)
            } else {
                continue
            }
            try Self.safeWrite(JSONEncoder().encode(entry), to: file)
            changed.append((file, data))
        }
    }

    /// Runs `body`, which writes or deletes the file it is given, under file coordination, and throws its error or the
    /// coordinator's.
    static func coordinated(
        writing url: URL, options: NSFileCoordinator.WritingOptions = .forReplacing, _ body: (URL) throws -> Void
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
    /// The digest in hexadecimal.
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
