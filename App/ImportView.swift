// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

/// Settings → Import: a folder of Markdown or text files (an export from Bear, Obsidian and the like), or notes from
/// Apple Notes. The notes found are listed first, and only the ones chosen come in. Imports only add: a new notebook
/// each time, and the source is only read.
@MainActor @Observable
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
            return show(Message(text: String(localized: "Choose a folder outside the notes folder."), isError: true))
        }
        let untitled = String(localized: "Untitled")
        find {
            let files = await Self.textFiles(in: source)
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
        find {
            let incoming = try await AppleNotes.read()
            let candidates = incoming.enumerated().map { index, note in
                Candidate(id: index, folder: note.folder, title: note.title.isEmpty ? untitled : note.title)
            }
            return Choice(candidates: candidates, chosen: Set(candidates.map(\.id))) { ids in
                let chosen = ids.map { incoming[$0] }
                return { try await Self.importNotes(chosen, into: notes, untitled: untitled) }
            }
        }
    }

    /// Brings in the chosen notes.
    func importChosen() {
        guard let choice, !choice.chosen.isEmpty else { return }
        self.choice = nil
        let work = choice.importing(choice.chosen.sorted())
        run {
            let report = try await work()
            var text =
                String(localized: "\(report.imported) notes imported") + " "
                + String(localized: "into “\(report.notebook.lastPathComponent)”")
            if !report.skipped.isEmpty {
                text += ". " + String(localized: "Left out, not text: \(report.skipped.count).")
            }
            self.show(Message(text: text))
        }
    }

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
        Task {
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
        Task {
            try? await Task.sleep(for: .seconds(6))
            if self.message?.id == message.id { self.message = nil }
        }
    }

    @concurrent private static func textFiles(in source: URL) async -> [URL] {
        Importer.textFiles(in: source)
    }

    @concurrent private static func importFolder(_ source: URL, files: [URL], into notes: URL, untitled: String)
        async throws -> Importer.Report
    {
        try Importer.importFolder(source, files: files, into: notes, untitledPrefix: untitled)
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
        let folder: String
        let title: String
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
          const bodies = notes.body(), names = notes.name(), folderName = folder.name();
          for (let i = 0; i < bodies.length; i++) {
            if (locked[i]) continue;
            out.push({folder: folderName, title: names[i], body: bodies[i],
                      created: created[i].getTime(), modified: modified[i].getTime()});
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

/// The notes found for import, by folder, each with a check: a folder's check takes all its notes. Import brings in
/// the checked ones.
struct ImportChooser: View {
    @Bindable var model: ImportModel

    var body: some View {
        if let choice = model.choice {
            let count = choice.chosen.count
            let everything = count == choice.candidates.count
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Choose what to import").font(.leafHeadline)
                    Spacer()
                    GlassTextButton(title: everything ? "Select None" : "Select All") {
                        model.choice?.chosen = everything ? [] : Set(choice.candidates.map(\.id))
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(choice.folders, id: \.name) { folder in
                            let ids = Set(folder.notes.map(\.id))
                            let chosen = ids.intersection(choice.chosen).count
                            check(
                                Text(verbatim: folder.name).fontWeight(.semibold),
                                icon: "folder",
                                state: chosen == ids.count ? .all : chosen == 0 ? .none : .some
                            ) {
                                if chosen == ids.count {
                                    model.choice?.chosen.subtract(ids)
                                } else {
                                    model.choice?.chosen.formUnion(ids)
                                }
                            }
                            ForEach(folder.notes) { note in
                                check(
                                    Text(verbatim: note.title), icon: "doc.text",
                                    state: choice.chosen.contains(note.id) ? .all : .none
                                ) {
                                    if choice.chosen.contains(note.id) {
                                        model.choice?.chosen.remove(note.id)
                                    } else {
                                        model.choice?.chosen.insert(note.id)
                                    }
                                }
                                .padding(.leading, 24)
                            }
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 280)
                .softInset(in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 10) {
                    Spacer()
                    GlassTextButton(title: "Cancel") { model.choice = nil }
                    GlassTextButton(title: "Import \(count) Notes", prominent: true, action: model.importChosen)
                        .disabled(count == 0)
                        .accessibilityIdentifier("importChosenButton")
                }
            }
            .accessibilityIdentifier("importChooser")
        }
    }

    private enum CheckState { case all, some, none }

    private func check(_ title: Text, icon: String, state: CheckState, toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                Image(
                    systemName: state == .all
                        ? "checkmark.circle.fill" : state == .some ? "minus.circle.fill" : "circle"
                )
                .font(.system(size: 15))
                .foregroundStyle(state == .none ? AnyShapeStyle(Look.faint) : AnyShapeStyle(Look.teal))
                Image(systemName: icon).foregroundStyle(Look.muted).frame(width: 16)
                title.font(.leafBody).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .accessibilityAddTraits(state == .all ? .isSelected : [])
    }
}

/// The outcome of an import, as a coloured capsule that catches the eye; a success fades away by itself.
struct ImportMessageCapsule: View {
    let message: ImportModel.Message

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: message.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(verbatim: message.text).lineLimit(3)
        }
        .font(.leafBody.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(message.isError ? AnyShapeStyle(Color.orange.gradient) : AnyShapeStyle(Look.brand)))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("importMessage")
    }
}
