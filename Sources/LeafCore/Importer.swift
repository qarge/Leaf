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
        public var markdown: String
        public var created: Date?
        public var modified: Date?

        public init(markdown: String, created: Date? = nil, modified: Date? = nil) {
            self.markdown = markdown
            self.created = created
            self.modified = modified
        }
    }

    public struct Report: Sendable, Equatable {
        public var notebook: URL
        public var imported = 0
        /// Files left out: not UTF-8 text, or unreadable.
        public var skipped: [URL] = []
    }

    /// The extensions of the files an import copies.
    public static let textExtensions: Set<String> = ["md", "markdown", "txt"]

    /// A new notebook named `name`, or `name 2`, `name 3`… when that one is taken, so an import never mixes with
    /// notes already there.
    public static func newNotebook(named name: String, in notesFolder: URL) throws -> URL {
        let base = NoteNaming.fileName(title: name, created: Date(), untitledPrefix: "Imported")
        let stem = (base as NSString).deletingPathExtension
        var suffix = 1
        while true {
            let candidate = notesFolder.appending(
                path: suffix == 1 ? stem : "\(stem) \(suffix)", directoryHint: .isDirectory)
            do {
                try FileManager.default.createDirectory(at: candidate, withIntermediateDirectories: false)
                return candidate
            } catch CocoaError.fileWriteFileExists {
                suffix += 1
            }
        }
    }

    /// Every Markdown or text file in `source` and its subfolders, hidden ones left out, in a stable order.
    public static func textFiles(in source: URL) -> [URL] {
        let files = FileManager.default.enumerator(
            at: source, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        return (files?.allObjects as? [URL] ?? [])
            .filter { textExtensions.contains($0.pathExtension.lowercased()) }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.path < $1.path }
    }

    /// The files an import of `chosen` copies, each with the folder its pictures may come from: the text files of a
    /// chosen folder with that folder, a file chosen on its own with the folder it is in. A file reached twice is
    /// listed once, with the widest chosen folder that lists it, so chosen folders go first, the widest first. A
    /// folder's listing leaves hidden folders out, so a file in one, chosen on its own, keeps its own folder.
    public static func files(choosing chosen: [URL]) -> [(file: URL, root: URL)] {
        let depth = { (url: URL) in url.standardizedFileURL.pathComponents.count }
        let ordered = chosen.map { (url: $0, isFolder: isFolder($0)) }
            .sorted { $0.isFolder != $1.isFolder ? $0.isFolder : $0.isFolder && depth($0.url) < depth($1.url) }
        var listed = Set<String>()
        return ordered.flatMap { item in
            item.isFolder
                ? textFiles(in: item.url).map { ($0, item.url) } : [(item.url, item.url.deletingLastPathComponent())]
        }
        .filter { listed.insert($0.file.resolvingSymlinksInPath().path).inserted }
    }

    /// What each folder is listed under, keyed by its standardized URL: as much of its path's end as no other folder's
    /// shares, and at least `least[folder]` components, so two chosen folders called Notes read `Bear/Notes` and
    /// `Obsidian/Notes`, and a name nothing shares stays alone.
    public static func shortNames(of folders: [URL], atLeast least: [URL: Int] = [:]) -> [URL: String] {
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

    public static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true  // unreadable: a file, left out later
    }

    /// Copies the text files of `source` (or only `files` of them) into a new notebook named after it, with pictures
    /// from anywhere in it (`importFiles`).
    public static func importFolder(
        _ source: URL, files: [URL]? = nil, into notesFolder: URL, untitledPrefix: String = "Untitled"
    ) throws -> Report {
        try importFiles(
            (files ?? textFiles(in: source)).map { ($0, source) }, notebookName: source.lastPathComponent,
            into: notesFolder, untitledPrefix: untitledPrefix)
    }

    /// Copies text files into a new notebook, byte for byte but for links to local pictures, which are copied into
    /// `attachments` and linked there, each file's only from inside its `root`: the folder chosen, or the folder of a
    /// file chosen on its own. Each keeps its file dates.
    public static func importFiles(
        _ files: [(file: URL, root: URL)], notebookName: String, into notesFolder: URL,
        untitledPrefix: String = "Untitled"
    ) throws -> Report {
        var report = Report(notebook: try newNotebook(named: notebookName, in: notesFolder))
        for (file, root) in files {
            guard let data = try? Data(contentsOf: file), let text = String(validating: data, as: UTF8.self) else {
                report.skipped.append(file)
                continue
            }
            let dates = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            let markdown = relinkPictures(
                in: text, from: file.deletingLastPathComponent(), within: root, notesFolder: notesFolder)
            try write(
                Incoming(markdown: markdown, created: dates?.creationDate, modified: dates?.contentModificationDate),
                into: report.notebook, untitledPrefix: untitledPrefix)
            report.imported += 1
        }
        return report
    }

    /// Writes notes from another app into a new notebook.
    public static func importNotes(
        _ notes: [Incoming], notebookName: String, into notesFolder: URL, untitledPrefix: String = "Untitled"
    ) throws -> Report {
        var report = Report(notebook: try newNotebook(named: notebookName, in: notesFolder))
        for note in notes {
            try write(note, into: report.notebook, untitledPrefix: untitledPrefix)
            report.imported += 1
        }
        return report
    }

    /// A picture for a note being imported, saved in `attachments`; the path to link.
    public static func savePicture(_ data: Data, fileExtension: String, in notesFolder: URL) -> String? {
        guard
            let reserved = try? Attachments.reserve(
                preferredName: "Imported", fileExtension: fileExtension, in: notesFolder),
            (try? Attachments.write(data, to: reserved.url)) != nil
        else { return nil }
        return reserved.relativePath
    }

    /// One note as a new file named after its title, with the note's own dates.
    static func write(_ note: Incoming, into notebook: URL, untitledPrefix: String) throws {
        let created = note.created ?? Date()
        let name = NoteNaming.fileName(
            title: NoteNaming.title(of: NoteText(parsing: note.markdown).body), created: created,
            untitledPrefix: untitledPrefix)
        let url = try claim(name, in: notebook)
        try NoteStore.safeWrite(Data(note.markdown.utf8), to: url)
        var dates: [FileAttributeKey: Any] = [.creationDate: created]
        if let modified = note.modified { dates[.modificationDate] = modified }
        try? FileManager.default.setAttributes(dates, ofItemAtPath: url.path)
    }

    /// Creates an empty file under `name`, or the first free `name 2`, `name 3`…, and never over an existing one.
    static func claim(_ name: String, in folder: URL) throws -> URL {
        var candidate = NoteNaming.availableURL(for: name, in: folder)
        while true {
            let descriptor = open(candidate.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            if descriptor >= 0 {
                close(descriptor)
                return candidate
            }
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            candidate = NoteNaming.availableURL(for: name, in: folder)
        }
    }

    /// `![alt](path)` links to picture files in the imported folder (`root`), relative to the note's own `folder`,
    /// copied into `attachments` and linked there, as Leaf links pasted pictures. Web addresses, missing files and
    /// files outside `root` stay as they were.
    static func relinkPictures(in text: String, from folder: URL, within root: URL, notesFolder: URL) -> String {
        guard text.contains("![") else { return text }
        let pattern = /!\[([^\]\n]*)\]\(([^)\s]+)((?:\s+"[^"\n]*")?)\)/
        return text.replacing(pattern) { match in
            let written = String(match.2)
            let path = written.removingPercentEncoding ?? written
            let original = String(match.0)
            guard !path.contains("://"), !path.hasPrefix("/"), !path.hasPrefix("data:") else { return original }
            let file = folder.appending(path: path).standardizedFileURL
            // Inside the imported folder by whole path components, links followed: never a file from beside or
            // outside it (audit SEC-7); anywhere in it, such as a vault's `attachments` (review RV-18). A picture only:
            // a key or a document beside a chosen note stays where it is.
            guard UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true,
                Backups.isInside(file, root), let data = try? Data(contentsOf: file),
                let reserved = try? Attachments.reserve(
                    preferredName: file.deletingPathExtension().lastPathComponent,
                    fileExtension: file.pathExtension, in: notesFolder),
                (try? Attachments.write(data, to: reserved.url)) != nil
            else { return original }
            return "![\(match.1)](\(reserved.relativePath)\(match.3))"
        }
    }
}
