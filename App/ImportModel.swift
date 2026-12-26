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
        /// Its place in what was found.
        let id: Int
        /// The name of the folder it is in.
        let folder: String
        /// Its title, or the file's name.
        let title: String
    }

    /// The notes found, waiting for the owner to choose which come in.
    struct Choice {
        /// Every note found.
        let candidates: [Candidate]
        /// The notes with a check, by id.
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

    /// What an import came to, in words.
    struct Message: Equatable {
        /// The words.
        let text: String
        /// The import failed.
        var isError = false
        /// It tells of something left out, so it stays, as a failure does.
        var tellsOfLoss = false
        /// A new one for each message, so an older one's fading away never takes a newer one.
        let id = UUID()
    }

    /// How long the outcome of an import that all went well stays.
    private static let messageTime = Duration.seconds(6)
    /// Apple Notes gives its dates in milliseconds.
    nonisolated private static let millisecondsPerSecond: Double = 1000

    /// Notes are being looked for or imported; no other import starts meanwhile.
    private(set) var isWorking = false
    /// The list of notes found, while it is open.
    var choice: Choice?
    /// The outcome of the last import, shown under the buttons. One that all went well fades away after a few
    /// seconds.
    private(set) var message: Message?

    // MARK: Finding notes

    /// Markdown or text files, folders of them, or both (the owner's request, 2026-12-14), into a notebook named after
    /// the folder chosen alone, or else the folder of the first item chosen. Each note's pictures come only from
    /// inside what was chosen: its chosen folder, or the folder of a file chosen on its own.
    func importFiles() {
        let notes = Preferences.notesFolder
        let chosen = OpenPanel.chooseFiles(
            String(localized: "Choose Markdown or text files, or folders of them, to copy into Leaf"),
            of: Importer.textExtensions.compactMap { UTType(filenameExtension: $0) }, includesFolders: true)
        guard !chosen.isEmpty else { return }
        // Importing the notes folder into itself, or a folder holding it, would copy notes into their own folder.
        guard chosen.allSatisfy({ !$0.isInside(notes) && !notes.isInside($0) }) else {
            return show(
                Message(text: String(localized: "Choose files or folders outside the notes folder."), isError: true))
        }
        let notebook =
            chosen.count == 1 && Importer.isFolder(chosen[0])
            ? chosen[0].lastPathComponent : chosen[0].deletingLastPathComponent().lastPathComponent
        let untitled = String(localized: "Untitled")
        find {
            let (files, unreadable) = try await Self.textFiles(in: chosen)
            let headings = Importer.headings(of: files)  // two chosen folders called Notes listed apart
            let candidates = files.enumerated().map { index, item in
                Candidate(
                    id: index, folder: headings[index], title: item.file.deletingPathExtension().lastPathComponent)
            }
            return Choice(candidates: candidates, chosen: Set(candidates.map(\.id))) { ids in
                let chosen = ids.map { files[$0] }
                return {
                    var report = try await Self.importFiles(
                        chosen, notebook: notebook, into: notes, untitled: untitled)
                    report.unreadableFolders = unreadable
                    return report
                }
            }
        }
    }

    /// Finds the notes in Apple Notes, for a notebook of that name.
    func importAppleNotes() {
        let notes = Preferences.notesFolder
        let untitled = String(localized: "Untitled")
        let untitledPicture = String(localized: "Image")
        let notebook = String(
            localized: "notebook.apple-notes", defaultValue: "Apple Notes",
            comment: "The notebook the notes from Apple Notes come into; the report quotes its name (DS-4.9)")
        find {
            let incoming = try await AppleNotes.read()
            let candidates = incoming.enumerated().map { index, note in
                Candidate(id: index, folder: note.folder, title: note.title.isEmpty ? untitled : note.title)
            }
            return Choice(candidates: candidates, chosen: Set(candidates.map(\.id))) { ids in
                let chosen = ids.map { incoming[$0] }
                return {
                    try await Self.importNotes(
                        chosen, into: notes, notebook: notebook, untitled: untitled, untitledPicture: untitledPicture)
                }
            }
        }
    }

    // MARK: Importing

    /// Imports the notes with a check, and closes the list.
    func importChosen() {
        guard let choice, !choice.chosen.isEmpty else { return }
        self.choice = nil
        let work = choice.importing(choice.chosen.sorted())
        run {
            let report = try await work()
            let notebook = report.notebook.lastPathComponent
            var lines = [String(localized: "\(report.imported) notes imported into “\(notebook)”.")]
            if !report.skipped.isEmpty {
                lines.append(String(localized: "Files left out, not readable as text: \(report.skipped.count)."))
            }
            if !report.unreadableFolders.isEmpty {
                lines.append(String(localized: "Folders Leaf could not open: \(report.unreadableFolders.count)."))
            }
            if report.lostPictures > 0 {
                lines.append(String(localized: "Pictures Leaf could not bring in: \(report.lostPictures)."))
            }
            self.show(Message(text: lines.joined(separator: "\n"), tellsOfLoss: lines.count > 1))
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
                Log.storage.error("Could not import the notes: \(error.localizedDescription, privacy: .private)")
                show(
                    Message(
                        text: String(localized: "Leaf could not import the notes: \(error.localizedDescription)"),
                        isError: true))
            }
        }
    }

    private func show(_ message: Message) {
        self.message = message
        guard !message.isError, !message.tellsOfLoss else { return }
        Task { [weak self] in
            try? await Task.sleep(for: Self.messageTime)  // nothing cancels it; cancelled, it would only clear sooner
            if self?.message?.id == message.id { self?.message = nil }
        }
    }

    // MARK: Off the main actor

    /// The files the chosen items bring in, each with where its pictures may come from (`Importer.files(choosing:)`).
    @concurrent nonisolated private static func textFiles(in chosen: [URL]) async throws
        -> (files: [(file: URL, root: URL)], unreadable: [URL])
    {
        try Importer.files(choosing: chosen)
    }

    @concurrent nonisolated private static func importFiles(
        _ files: [(file: URL, root: URL)], notebook: String, into notes: URL, untitled: String
    ) async throws -> Importer.Report {
        try Importer.importFiles(files, notebookName: notebook, into: notes, untitledPrefix: untitled)
    }

    @concurrent nonisolated private static func importNotes(
        _ incoming: [AppleNotes.Note], into notes: URL, notebook: String, untitled: String, untitledPicture: String
    ) async throws -> Importer.Report {
        var lostPictures = 0
        let converted = incoming.map { note in
            Importer.Incoming(
                markdown: HTMLToMarkdown.convert(
                    note.body,
                    picture: { data, fileExtension in
                        do {
                            return try Importer.savePicture(
                                data, untitledPrefix: untitledPicture, fileExtension: fileExtension, in: notes)
                        } catch {
                            lostPictures += 1  // the note comes in without it, and the message says so
                            return nil
                        }
                    }, onUnreadablePicture: { lostPictures += 1 }),
                created: Date(timeIntervalSince1970: note.created / Self.millisecondsPerSecond),
                modified: Date(timeIntervalSince1970: note.modified / Self.millisecondsPerSecond))
        }
        var report = try Importer.importNotes(
            converted, notebookName: notebook, into: notes, untitledPrefix: untitled)
        report.lostPictures = lostPictures
        return report
    }
}
