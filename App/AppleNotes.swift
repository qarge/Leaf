// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import LeafCore

/// Every note in Apple Notes, read through its scripting interface (macOS asks once for permission). Notes locked
/// with a password and the Recently Deleted folder are left out.
enum AppleNotes {
    /// A note as the script gives it.
    struct Note: Decodable, Sendable {
        /// The folder it is in, by name.
        let folder: String
        /// Its name in Apple Notes: the first line.
        let title: String
        /// Its text, as HTML.
        let body: String
        /// Milliseconds since 1970.
        let created: Double
        /// The last change, in milliseconds since 1970.
        let modified: Double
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

    /// Notes that stops answering would otherwise leave the import working until Leaf quits (audit PERF-2).
    private static let patience = Duration.seconds(300)

    /// Asks Apple Notes for its notes; the first time macOS asks the person. Runs off the main thread, for as long as
    /// `patience` allows.
    @concurrent nonisolated static func read() async throws -> [Note] {
        let result: ExternalProgram.Output
        do {
            result = try await ExternalProgram.run(
                URL(filePath: "/usr/bin/osascript"), arguments: ["-l", "JavaScript", "-e", script], timeout: patience)
        } catch ExternalProgramError.timedOut {
            throw AppleNotesError.timedOut
        }
        let data = result.output
        guard result.status == 0 else {
            let text = String(decoding: result.errors, as: UTF8.self)
            throw text.contains("-1743")
                ? AppleNotesError.notAllowed
                : AppleNotesError.scriptFailed(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return try JSONDecoder().decode([Note].self, from: data)
    }
}

/// Why Apple Notes could not be read.
enum AppleNotesError: LocalizedError, Sendable {
    /// Notes did not answer within `AppleNotes.patience`.
    case timedOut
    /// macOS does not let Leaf script Notes (Automation, error -1743).
    case notAllowed
    /// The script failed, in osascript's own words.
    case scriptFailed(String)

    var errorDescription: String? {
        switch self {
        case .timedOut:
            String(localized: "Apple Notes did not answer for 5 minutes, so Leaf stopped asking. Try again later.")
        case .notAllowed:
            String(
                localized:
                    "Leaf may not read Apple Notes. Allow it in System Settings → Privacy & Security → Automation.")
        case .scriptFailed(let text): text
        }
    }
}
