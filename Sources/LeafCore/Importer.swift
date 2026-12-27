// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import UniformTypeIdentifiers

/// Brings notes in from elsewhere. It only ever adds: each note becomes a new file in a new notebook, under a name
/// no file had, and the source is only read. A file is written in full or not at all (claimed empty with
/// `O_EXCL`, then replaced by the safe write), so a crash leaves at most an empty note behind.
public enum Importer {
    /// A note from another app: Markdown and its dates.
    public struct Incoming: Sendable {
        /// The note's text.
        public var markdown: String
        /// When it was made; nil counts as now.
        public var created: Date?
        /// When it was last changed; nil counts as now.
        public var modified: Date?

        /// A note to import.
        public init(markdown: String, created: Date? = nil, modified: Date? = nil) {
            self.markdown = markdown
            self.created = created
            self.modified = modified
        }
    }

    /// What an import did.
    public struct Report: Sendable, Equatable {
        /// The new notebook the notes are in.
        public var notebook: URL
        /// How many notes came in.
        public var imported = 0
        /// Files left out, not UTF-8 text or unreadable.
        public var skipped: [URL] = []
        /// Chosen folders, or folders in them, that could not be listed, so nothing in them came in.
        public var unreadableFolders: [URL] = []
        /// Pictures the notes had that could not be read or saved, or are in a format Leaf does not take.
        public var lostPictures = 0
    }

    /// The extensions of the files an import copies.
    public static let textExtensions: Set<String> = ["md", "markdown", "txt"]

    // MARK: Choosing files

    /// Every Markdown or text file in `source` and its subfolders, hidden ones left out and links not followed, in a
    /// stable order, and the folders that could not be listed, each with why.
    static func textFiles(in source: URL) -> (files: [URL], unreadable: [(folder: URL, error: any Error)]) {
        var unreadable: [(folder: URL, error: any Error)] = []
        let walk = FileManager.default.enumerator(
            at: source, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles],
            errorHandler: { folder, error in
                unreadable.append((folder, error))
                return true
            })
        let files = (walk?.allObjects as? [URL] ?? [])
            .filter { textExtensions.contains($0.pathExtension.lowercased()) }
            // One that cannot be looked at is not offered.
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.path < $1.path }
        return (files, unreadable)
    }

    /// The files an import of `chosen` copies, each with the folder its pictures may come from: the text files of a
    /// chosen folder with that folder, a file chosen on its own with the folder it is in. A file reached twice is
    /// listed once, with the widest chosen folder that lists it, so chosen folders go first, the widest first. A
    /// folder's listing leaves hidden folders out, so a file in one, chosen on its own, keeps its own folder. The
    /// folders that could not be listed come beside them; with no file at all, the first one's error is thrown.
    public static func files(choosing chosen: [URL]) throws -> (files: [(file: URL, root: URL)], unreadable: [URL]) {
        let depth = { (url: URL) in url.standardizedFileURL.pathComponents.count }
        let ordered = chosen.map { (url: $0, isFolder: isFolder($0)) }
            .sorted { $0.isFolder != $1.isFolder ? $0.isFolder : $0.isFolder && depth($0.url) < depth($1.url) }
        var files: [(file: URL, root: URL)] = []
        var unreadable: [(folder: URL, error: any Error)] = []
        for item in ordered {
            guard item.isFolder else {
                files.append((item.url, item.url.deletingLastPathComponent()))
                continue
            }
            let found = textFiles(in: item.url)
            files += found.files.map { ($0, item.url) }
            unreadable += found.unreadable
        }
        if files.isEmpty, let first = unreadable.first { throw first.error }
        var listed = Set<String>()
        return (
            files.filter { listed.insert($0.file.resolvingSymlinksInPath().path).inserted },
            Set(unreadable.map(\.folder)).sorted { $0.path < $1.path }
        )
    }

    /// What each folder is listed under, keyed by its standardized URL: as much of its path's end as no other folder's
    /// shares, and at least `least[folder]` components, so two chosen folders called Notes read `Bear/Notes` and
    /// `Obsidian/Notes`, and a name nothing shares stays alone.
    static func shortNames(of folders: [URL], atLeast least: [URL: Int] = [:]) -> [URL: String] {
        let paths = Dictionary(
            folders.map { ($0.standardizedFileURL, Array($0.standardizedFileURL.pathComponents.dropFirst())) },
            uniquingKeysWith: { first, _ in first })
        return paths.reduce(into: [:]) { names, entry in
            let own = entry.value
            let others = paths.values.filter { $0 != own }
            let shortest = min(max(least[entry.key] ?? 1, 1), max(own.count, 1))
            let length = (shortest..<max(own.count, shortest)).first { n in
                others.allSatisfy { $0.suffix(n) != own.suffix(n) }
            }
            let name = own.suffix(length ?? own.count).joined(separator: "/")
            names[entry.key] = name.isEmpty ? "/" : name
        }
    }

    /// What each file is listed under: its folder, named from its chosen folder's name (`shortNames`) on, and longer
    /// where another file's folder would read the same, such as `2024` holding a `Notes` beside a chosen `2024/Notes`.
    /// Both paths are standardized, as the folder's listing may spell `/tmp` as `/private/tmp`.
    public static func headings(of files: [(file: URL, root: URL)]) -> [String] {
        let roots = shortNames(of: files.map(\.root))
        let folders = files.map { $0.file.deletingLastPathComponent().standardizedFileURL }
        var least: [URL: Int] = [:]
        for (item, folder) in zip(files, folders) {
            let root = item.root.standardizedFileURL
            let inside =
                folder.pathComponents.starts(with: root.pathComponents)
                ? folder.pathComponents.count - root.pathComponents.count : 0
            let name = roots[root]?.split(separator: "/").count ?? 1
            least[folder] = max(least[folder] ?? 1, name + inside)
        }
        let names = shortNames(of: folders, atLeast: least)
        return folders.map { names[$0] ?? $0.lastPathComponent }
    }

    /// Whether `url` is a folder.
    public static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true  // unreadable: a file, left out later
    }

    // MARK: Importing

    /// Copies text files into a new notebook, byte for byte but for links to local pictures, which are copied into
    /// `attachments` and linked there, each file's only from inside its `root`: the folder chosen, or the folder of a
    /// file chosen on its own. Each keeps its file dates.
    public static func importFiles(
        _ files: [(file: URL, root: URL)], notebookName: String, into notesFolder: URL, untitledPrefix: String
    ) throws -> Report {
        var report = Report(
            notebook: try newNotebook(named: notebookName, untitledPrefix: untitledPrefix, in: notesFolder))
        for (file, root) in files {
            // One that cannot be read is counted for the person.
            guard let data = try? Data(contentsOf: file), let text = String(validating: data, as: UTF8.self) else {
                report.skipped.append(file)
                continue
            }
            // Without them the note counts as made now.
            let dates = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            let (markdown, lost) = relinkPictures(
                in: text, from: file.deletingLastPathComponent(), within: root, notesFolder: notesFolder,
                untitledPrefix: untitledPrefix)
            report.lostPictures += lost
            try write(
                Incoming(markdown: markdown, created: dates?.creationDate, modified: dates?.contentModificationDate),
                into: report.notebook, untitledPrefix: untitledPrefix)
            report.imported += 1
        }
        return report
    }

    /// Writes notes from another app into a new notebook.
    public static func importNotes(
        _ notes: [Incoming], notebookName: String, into notesFolder: URL, untitledPrefix: String
    ) throws -> Report {
        var report = Report(
            notebook: try newNotebook(named: notebookName, untitledPrefix: untitledPrefix, in: notesFolder))
        for note in notes {
            try write(note, into: report.notebook, untitledPrefix: untitledPrefix)
            report.imported += 1
        }
        return report
    }

    /// A new notebook named `name`, or `name 2`, `name 3`… when that one is taken or is one of Leaf's own folders, so an
    /// import never mixes with notes already there.
    static func newNotebook(named name: String, untitledPrefix: String, in notesFolder: URL) throws -> URL {
        let base = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: untitledPrefix)
        let stem = (base as NSString).deletingPathExtension
        var number = NoteStore.isOwnFolderName(stem) ? 2 : 1
        while true {
            let candidate = notesFolder.appending(
                path: NoteNaming.numbered(stem, number, isFolder: true), directoryHint: .isDirectory)
            do {
                try FileManager.default.createDirectory(at: candidate, withIntermediateDirectories: false)
                return candidate
            } catch CocoaError.fileWriteFileExists {
                number += 1
            }
        }
    }

    /// One note as a new file named after its title, with the note's own dates.
    static func write(_ note: Incoming, into notebook: URL, untitledPrefix: String) throws {
        let created = note.created ?? Date()
        let name = NoteNaming.fileName(
            title: NoteNaming.title(of: NoteText(parsing: note.markdown).body, isEncrypted: false), created: created,
            untitledPrefix: untitledPrefix)
        let url = try NoteNaming.claim(name, in: notebook).url
        try NoteStore.safeWrite(Data(note.markdown.utf8), to: url)
        var dates: [FileAttributeKey: Any] = [.creationDate: created]
        if let modified = note.modified { dates[.modificationDate] = modified }
        try? FileManager.default.setAttributes(dates, ofItemAtPath: url.path)  // the text is in, dated today
    }

    // MARK: Pictures

    /// A picture for a note being imported, saved in `attachments`: under `untitledPrefix` and the time when the other
    /// app gives it no name.
    /// - Returns: the path, as a link writes it.
    public static func savePicture(
        _ data: Data, preferredName: String = "", untitledPrefix: String, fileExtension: String, in notesFolder: URL
    ) throws -> String {
        let reserved = try Attachments.reserve(
            preferredName: preferredName, untitledPrefix: untitledPrefix, fileExtension: fileExtension, in: notesFolder)
        do {
            try Attachments.write(data, to: reserved.url)
        } catch {
            try? FileManager.default.removeItem(at: reserved.url)  // left, it is an empty file no note links
            throw error
        }
        return Attachments.linkPath(reserved.relativePath)
    }

    /// `![alt](path)` links to picture files in the imported folder (`root`), relative to the note's own `folder`,
    /// copied into `attachments` and linked there, as Leaf links pasted pictures. Web addresses, missing files and
    /// files outside `root` stay as they were, and so does the link of a picture there that cannot be read or saved.
    /// - Returns: the text, and how many pictures were lost so.
    private static func relinkPictures(
        in text: String, from folder: URL, within root: URL, notesFolder: URL, untitledPrefix: String
    ) -> (text: String, lost: Int) {
        guard text.contains("![") else { return (text, 0) }
        // An embed (`![[a.png]]`) names a picture anywhere in Obsidian's vault, and shows none in Leaf.
        var note = NoteText(parsing: text)
        var lost = PictureSealing.embeddedNames(in: note.body).count { isPicture(URL(filePath: $0)) }
        let body = PictureSealing.replacingPictureSources(in: note.body) { written in
            let path = written.removingPercentEncoding ?? written
            guard !path.contains("://"), !path.hasPrefix("/"), !path.hasPrefix("data:") else { return nil }
            let file = folder.appending(path: path).standardizedFileURL
            // Inside the imported folder by whole path components, links followed: never a file from beside or
            // outside it (audit SEC-7); anywhere in it, such as a vault's `attachments` (review RV-18). A picture only:
            // a key or a document beside a chosen note stays where it is.
            guard isPicture(file), file.isInside(root) else { return nil }
            do {
                let data: Data
                do { data = try Data(contentsOf: file) } catch CocoaError.fileReadNoSuchFile { return nil }
                return try savePicture(
                    data, preferredName: file.deletingPathExtension().lastPathComponent,
                    untitledPrefix: untitledPrefix, fileExtension: file.pathExtension, in: notesFolder)
            } catch {
                lost += 1
                return nil
            }
        }
        guard body != note.body else { return (text, lost) }
        note.body = body
        return (note.text, lost)
    }

    /// Whether `file` is a picture by its name.
    private static func isPicture(_ file: URL) -> Bool {
        UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true
    }
}
