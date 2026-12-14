// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import LeafCore
import UniformTypeIdentifiers

/// Settings → Import: a folder of Markdown or text files (an export from Bear, Obsidian and the like), or notes from
/// Apple Notes. The notes found are listed first, and only the ones chosen come in. Imports only add: a new notebook
/// each time, and the source is only read.
@Observable
final class ImportModel {
    /// One note offered for import, under the folder it is in.
    struct Candidate: Identifiable {
        let id: Int
        let folder: String
        let title: String
    }

    /// The notes found, waiting for the owner to choose which come in.
    struct Choice {
        let candidates: [Candidate]
        var chosen: Set<Int>
        /// Imports the chosen notes, by their ids.
        let importing: ([Int]) -> @Sendable () async throws -> Importer.Report

        /// The candidates by folder, in the order they were found.
        var folders: [(name: String, notes: [Candidate])] {
            var folders: [(name: String, notes: [Candidate])] = []
            for candidate in candidates {
                if let index = folders.firstIndex(where: { $0.name == candidate.folder }) {
                    folders[index].notes.append(candidate)
                } else {
                    folders.append((candidate.folder, [candidate]))
                }
            }
            return folders
        }
    }

    struct Message: Equatable {
        let text: String
        var isError = false
        let id = UUID()
    }

    private(set) var isWorking = false
    var choice: Choice?
    /// The outcome of the last import, shown under the buttons. A success fades away after a few seconds.
    private(set) var message: Message?

    // MARK: Finding notes

    /// Markdown or text files, folders of them, or both (the owner's request, 2026-12-14). The notebook is named after
    /// the folder they share, and pictures they link are taken from inside it.
    func importFiles() {
        let notes = Preferences.notesFolder
        let chosen = OpenPanel.chooseFiles(
            String(localized: "Choose Markdown or text files, or folders of them, to copy into Leaf"),
            of: Importer.textExtensions.compactMap { UTType(filenameExtension: $0) }, includesFolders: true)
        guard !chosen.isEmpty else { return }
        // Importing the notes folder into itself, or a folder holding it, would copy notes into their own folder.
        guard chosen.allSatisfy({ !Backups.isInside($0, notes) && !Backups.isInside(notes, $0) }) else {
            return show(
                Message(text: String(localized: "Choose files or folders outside the notes folder."), isError: true))
        }
        let source = Self.sharedFolder(of: chosen)
        let untitled = String(localized: "Untitled")
        find {
            let files = await Self.textFiles(in: chosen)
            let top = source.standardizedFileURL.path
            let candidates = files.enumerated().map { index, file in
                let folder = file.deletingLastPathComponent().standardizedFileURL.path
                return Candidate(
                    id: index,
                    folder: folder == top ? source.lastPathComponent : String(folder.dropFirst(top.count + 1)),
                    title: file.deletingPathExtension().lastPathComponent)
            }
            return Choice(candidates: candidates, chosen: Set(candidates.map(\.id))) { ids in
                let chosen = ids.map { files[$0] }
                return { try await Self.importFolder(source, files: chosen, into: notes, untitled: untitled) }
            }
        }
    }

    func importAppleNotes() {
        let notes = Preferences.notesFolder
        let untitled = String(localized: "Untitled")
        let notebook = String(localized: "Apple Notes", comment: "The notebook the notes from Apple Notes come into")
        find {
            let incoming = try await AppleNotes.read()
            let candidates = incoming.enumerated().map { index, note in
                Candidate(id: index, folder: note.folder, title: note.title.isEmpty ? untitled : note.title)
            }
            return Choice(candidates: candidates, chosen: Set(candidates.map(\.id))) { ids in
                let chosen = ids.map { incoming[$0] }
                return { try await Self.importNotes(chosen, into: notes, notebook: notebook, untitled: untitled) }
            }
        }
    }

    // MARK: Importing

    func importChosen() {
        guard let choice, !choice.chosen.isEmpty else { return }
        self.choice = nil
        let work = choice.importing(choice.chosen.sorted())
        run {
            let report = try await work()
            let notebook = report.notebook.lastPathComponent
            let text =
                report.skipped.isEmpty
                ? String(localized: "\(report.imported) notes imported into “\(notebook)”.")
                : String(
                    localized:
                        "\(report.imported) notes imported into “\(notebook)”. Left out, not text: \(report.skipped.count)."
                )
            self.show(Message(text: text))
        }
    }

    // MARK: Running

    /// Looks for notes to offer.
    private func find(_ work: @escaping () async throws -> Choice) {
        run {
            let found = try await work()
            if found.candidates.isEmpty {
                self.show(Message(text: String(localized: "There are no notes to import there."), isError: true))
            } else {
                self.choice = found
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        choice = nil
        // The import writes, so nothing cancels it, and it keeps the model until it is done (CV-7.6).
        Task { [weak self] in
            guard let self else { return }
            defer { isWorking = false }
            do {
                try await work()
            } catch {
                show(
                    Message(
                        text: String(localized: "Leaf could not import the notes: \(error.localizedDescription)"),
                        isError: true))
            }
        }
    }

    private func show(_ message: Message) {
        self.message = message
        guard !message.isError else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))  // nothing cancels it; cancelled, it would only clear sooner
            if self?.message?.id == message.id { self?.message = nil }
        }
    }

    // MARK: Off the main actor

    /// The chosen files, and the text files in the chosen folders.
    @concurrent nonisolated private static func textFiles(in chosen: [URL]) async -> [URL] {
        chosen.flatMap { isFolder($0) ? Importer.textFiles(in: $0) : [$0] }
    }

    /// A folder chosen alone is its own; otherwise the deepest folder that holds everything chosen.
    private static func sharedFolder(of chosen: [URL]) -> URL {
        if chosen.count == 1, isFolder(chosen[0]) { return chosen[0] }
        let paths = chosen.map { $0.deletingLastPathComponent().standardizedFileURL.pathComponents }
        let shared = paths.dropFirst().reduce(paths[0]) { shared, path in
            Array(zip(shared, path).prefix { $0 == $1 }.map(\.0))
        }
        return URL(filePath: NSString.path(withComponents: shared), directoryHint: .isDirectory)
    }

    private nonisolated static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true  // unreadable: a file, left out later
    }

    @concurrent nonisolated private static func importFolder(
        _ source: URL, files: [URL], into notes: URL, untitled: String
    )
        async throws -> Importer.Report
    {
        try Importer.importFolder(source, files: files, into: notes, untitledPrefix: untitled)
    }

    @concurrent nonisolated private static func importNotes(
        _ incoming: [AppleNotes.Note], into notes: URL, notebook: String, untitled: String
    ) async throws -> Importer.Report {
        let converted = incoming.map { note in
            Importer.Incoming(
                markdown: HTMLToMarkdown.convert(note.body) { data, fileExtension in
                    Importer.savePicture(data, fileExtension: fileExtension, in: notes)
                },
                created: Date(timeIntervalSince1970: note.created / 1000),
                modified: Date(timeIntervalSince1970: note.modified / 1000))
        }
        return try Importer.importNotes(converted, notebookName: notebook, into: notes, untitledPrefix: untitled)
    }
}
