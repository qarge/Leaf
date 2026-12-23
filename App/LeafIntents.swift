// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppIntents
import AppKit
import LeafCore

/// Leaf's actions in the Shortcuts app. Each is a `LeafLink` carried out by the sheet, like a `leaf:` link: they
/// open, search or start a note, and never delete or overwrite.
@MainActor
private func carryOutIntent(_ link: LeafLink) {
    (NSApp.delegate as? AppDelegate)?.perform(link)
}

/// New Note, in the Shortcuts app.
struct NewNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "New Note"
    static let description = IntentDescription("Starts a note in Leaf, with this text if there is any.")

    /// The new note's text.
    @Parameter(title: "Text") var text: String?

    @MainActor func perform() async throws -> some IntentResult {
        carryOutIntent(.newNote(text: text ?? ""))
        return .result()
    }
}

/// Open Note, in the Shortcuts app.
struct OpenNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Note"
    static let description = IntentDescription(
        "Shows the note with this title in Leaf, or searches for it when there is none.")

    /// The title to look for.
    @Parameter(title: "Title") var noteTitle: String

    @MainActor func perform() async throws -> some IntentResult {
        carryOutIntent(.openNote(title: noteTitle))
        return .result()
    }
}

/// Search Notes, in the Shortcuts app.
struct SearchNotesIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Notes"
    static let description = IntentDescription("Shows Leaf’s gallery searching for this text.")

    /// The words to search for.
    @Parameter(title: "Text") var query: String

    @MainActor func perform() async throws -> some IntentResult {
        carryOutIntent(.search(query))
        return .result()
    }
}
