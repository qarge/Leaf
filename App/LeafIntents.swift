// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppIntents
import AppKit
import LeafCore

/// Leaf's actions in the Shortcuts app. Each is a `LeafLink` carried out by the sheet, like a `leaf:` link: they
/// open, search, start a note or add to the Inbox, and never delete or overwrite.
@MainActor
private func carryOut(_ link: LeafLink) {
    (NSApp.delegate as? AppDelegate)?.perform(link)
}

struct NewNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "New Note"
    static let description = IntentDescription("Starts a note in Leaf, with this text if there is any.")

    @Parameter(title: "Text") var text: String?

    @MainActor func perform() async throws -> some IntentResult {
        carryOut(.newNote(text: text ?? ""))
        return .result()
    }
}

struct AddToInboxIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to Inbox"
    static let description = IntentDescription(
        "Adds the text to the end of Leaf's Inbox note, under the date and time.")

    @Parameter(title: "Text") var text: String

    @MainActor func perform() async throws -> some IntentResult {
        carryOut(.appendToInbox(text: text))
        return .result()
    }
}

struct OpenNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Note"
    static let description = IntentDescription(
        "Shows the note with this title in Leaf, or searches for it when there is none.")

    @Parameter(title: "Title") var noteTitle: String

    @MainActor func perform() async throws -> some IntentResult {
        carryOut(.openNote(title: noteTitle))
        return .result()
    }
}

struct SearchNotesIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Notes"
    static let description = IntentDescription("Shows Leaf's gallery searching for this text.")

    @Parameter(title: "Text") var query: String

    @MainActor func perform() async throws -> some IntentResult {
        carryOut(.search(query))
        return .result()
    }
}
