// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

/// Settings → Import: a folder of Markdown or text files (an export from Bear, Obsidian and the like), or every note
/// in Apple Notes. Imports only add: a new notebook each time, and the source is only read.
@MainActor @Observable
final class ImportModel {
    private(set) var isWorking = false
    /// The outcome of the last import, shown under the buttons.
    var message: String?

    func importFolder() {
        let notes = Preferences.notesFolder
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = String(localized: "Choose a folder of Markdown or text files to copy into Leaf")
        NSApp.activate()  // a modal open panel needs the app active
        guard panel.runModal() == .OK, let source = panel.url else { return }
        // Importing the notes folder into itself, or a folder holding it, would copy notes into their own folder.
        guard !Backups.isInside(source, notes), !Backups.isInside(notes, source) else {
            message = String(localized: "Choose a folder outside the notes folder.")
            return
        }
        run {
            try await Self.importFolder(source, into: notes, untitled: String(localized: "Untitled"))
        }
    }

    func importAppleNotes() {
        let notes = Preferences.notesFolder
        let untitled = String(localized: "Untitled")
        run {
            let incoming = try await AppleNotes.read()
            return try await Self.importNotes(incoming, into: notes, untitled: untitled)
        }
    }

    private func run(_ work: @escaping () async throws -> Importer.Report) {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        Task {
            defer { isWorking = false }
            do {
                let report = try await work()
                var text = String(
                    localized:
                        "Imported \(report.imported) notes into the notebook “\(report.notebook.lastPathComponent)”.")
                if !report.skipped.isEmpty {
                    text += " " + String(localized: "Left out, not text: \(report.skipped.count).")
                }
                message = text
            } catch {
                message = String(localized: "Leaf could not import the notes: \(error.localizedDescription)")
            }
        }
    }

    @concurrent private static func importFolder(_ source: URL, into notes: URL, untitled: String) async throws
        -> Importer.Report
    {
        try Importer.importFolder(source, into: notes, untitledPrefix: untitled)
    }

    @concurrent private static func importNotes(_ incoming: [AppleNotes.Note], into notes: URL, untitled: String)
        async throws -> Importer.Report
    {
        let converted = incoming.map { note in
            Importer.Incoming(
                markdown: HTMLToMarkdown.convert(note.body) { data, fileExtension in
                    Importer.savePicture(data, fileExtension: fileExtension, in: notes)
                },
                created: Date(timeIntervalSince1970: note.created / 1000),
                modified: Date(timeIntervalSince1970: note.modified / 1000))
        }
        return try Importer.importNotes(converted, notebookName: "Apple Notes", into: notes, untitledPrefix: untitled)
    }
}

/// Every note in Apple Notes, read through its scripting interface (macOS asks once for permission). Notes locked
/// with a password and the Recently Deleted folder are left out.
enum AppleNotes {
    struct Note: Decodable, Sendable {
        let body: String
        /// Milliseconds since 1970.
        let created: Double
        let modified: Double
    }

    struct ScriptFailed: LocalizedError {
        let errorDescription: String?
    }

    // ponytail: Recently Deleted is recognised by its English and Russian names only; other languages import it too.
    private nonisolated static let script = """
        const app = Application('Notes');
        const skip = ['Recently Deleted', 'Недавно удаленные', 'Недавно удалённые'];
        const out = [];
        for (const folder of app.folders()) {
          if (skip.includes(folder.name())) continue;
          const notes = folder.notes;
          const locked = notes.passwordProtected(), created = notes.creationDate(), modified = notes.modificationDate();
          const bodies = notes.body();
          for (let i = 0; i < bodies.length; i++) {
            if (locked[i]) continue;
            out.push({body: bodies[i], created: created[i].getTime(), modified: modified[i].getTime()});
          }
        }
        JSON.stringify(out);
        """

    @concurrent static func read() async throws -> [Note] {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()  // before waiting: a full pipe would block it
        let problem = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(decoding: problem, as: UTF8.self)
            throw ScriptFailed(
                errorDescription: text.contains("-1743")
                    ? String(
                        localized:
                            "Leaf may not read Apple Notes. Allow it in System Settings → Privacy & Security → Automation."
                    )
                    : text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return try JSONDecoder().decode([Note].self, from: data)
    }
}
