// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// Links: ⌘-clicked ones, wiki links, `leaf:` links, Shortcuts and Spotlight.
extension SheetController {
    /// Follows a ⌘-clicked link as `LinkPolicy` decided (audit SEC-1): web and mail links open, a file is only
    /// shown in Finder, a note opens in the sheet, and anything else asks first with Cancel as the default.
    func follow(_ action: LinkAction) {
        switch action {
        case .open(let url):
            openElsewhere(url)
        case .revealInFinder(let url):
            showInFinder(url)
        case .openNote(let name):
            Task { [weak self] in await self?.openWikiLink(name) }
        case .leafCommand(let url, let asksFirst):
            guard let link = LeafLink(url) else {
                Log.sheet.error("Could not read a leaf: link")
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = String(localized: "Leaf cannot read this link")
                alert.informativeText = url.absoluteString
                return presentAlert(alert)
            }
            guard asksFirst else {
                Task { [weak self] in await self?.perform(link) }
                return
            }
            // Starting a note writes, so it asks first, like other schemes (audit ED-15).
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Start a note with this link’s text?")
            alert.informativeText = url.absoluteString
            alert.addButton(withTitle: String(localized: "Cancel"))  // first: the default, taken by Return
            alert.addButton(withTitle: String(localized: "Follow Link")).keyEquivalent = ""
            alert.buttons[0].keyEquivalent = "\r"
            presentAlert(alert) { [weak self] response in
                guard response == .alertSecondButtonReturn else { return }
                Task { await self?.perform(link) }
            }
        case .confirm(let url):
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Open this link in another app?")
            alert.informativeText = url.absoluteString
            alert.addButton(withTitle: String(localized: "Cancel"))  // first: the default, taken by Return
            let open = alert.addButton(withTitle: String(localized: "Open Link"))
            open.keyEquivalent = ""
            alert.buttons[0].keyEquivalent = "\r"
            presentAlert(alert) { [weak self] response in
                guard response == .alertSecondButtonReturn else { return }
                self?.openElsewhere(url)
            }
        }
    }

    /// Carries out a `leaf:` link or a Shortcuts action, after the ones before it. Text goes in through the editor,
    /// like pasting, so it is journaled and saved like typing.
    func perform(_ link: LeafLink) async {
        guard store != nil, note != nil else { return pendingLinks.append { [weak self] in await self?.perform(link) } }
        let previous = linkInProgress
        let current = Task { [weak self] in
            await previous?.value
            await self?.followLink(link)
        }
        linkInProgress = current
        await current.value
    }

    /// A click on a reminder's notification: the sheet shows its note with the item's line chosen. The note is found
    /// by its id, else where it was. A click that starts Leaf waits for the notes folder, as links do.
    func openReminder(noteID: UUID?, path: String?, line: String?) async {
        guard let store, note != nil else {
            return pendingLinks.append { [weak self] in
                await self?.openReminder(noteID: noteID, path: path, line: line)
            }
        }
        var url = path.map { URL(filePath: $0) }
        if let noteID, let found = await store.url(forNoteID: noteID) { url = found }
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return reportMissingNote() }
        await open(url, selecting: { text in line.flatMap { FindMatches.line($0, in: text) } })
    }

    /// A private pasteboard holding only `text`; the capture that takes it releases it.
    static func pasteboard(holding text: String) -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard
    }

    /// A note chosen in Spotlight: its file, if it is still one of this folder's notes.
    func openFromSpotlight(_ path: String) async {
        guard let store, note != nil else {
            return pendingLinks.append { [weak self] in await self?.openFromSpotlight(path) }
        }
        let url = URL(filePath: path)
        // By the path alone: the index keys each note by the path the store lists it at (`SpotlightIndex`).
        guard await store.allSummaries().contains(where: { $0.url.path == url.path }) else {
            return reportMissingNote()
        }
        await open(url)
    }

    /// A ⌘-clicked `[[wiki link]]`: the note with that title, or a new note under that name.
    private func openWikiLink(_ name: String) async {
        guard let store else { return }
        let wanted = name.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return }
        if let existing = await Self.note(titled: wanted, in: store) { return await open(existing.url) }
        await flush(renames: true)
        guard !hasUnsavedChanges else { return }  // saving failed: keep the text in view
        do {
            var fresh = try await store.createNote(untitledPrefix: String(localized: "Untitled"))
            fresh.body = "# \(wanted)\n\n"
            guard
                await switchTo(
                    fresh, in: store, selection: NSRange(location: (fresh.body as NSString).length, length: 0))
            else { return }
            autosaver.noteChanged()  // the text came from the link, not from typing, so nothing marked it unsaved
        } catch {
            reportError(String(localized: "Leaf could not create the note"), error)
        }
    }

    /// The first note with that title, whatever its case, or else the first one that had it in an earlier build.
    private static func note(titled title: String, in store: NoteStore) async -> NoteSummary? {
        let notes = await store.allSummaries()
        func isWanted(_ candidate: String) -> Bool {
            candidate.localizedCaseInsensitiveCompare(title) == .orderedSame
        }
        return notes.first { isWanted($0.title) }
            ?? notes.first { isWanted(NoteNaming.titleInOlderLinks($0.title)) }
    }

    private func followLink(_ link: LeafLink) async {
        guard let store else { return }
        switch link {
        case .openNote(let title):
            if let wanted = await Self.note(titled: title, in: store) {
                await open(wanted.url)
            } else {
                await searchGallery(for: title)
            }
        case .openNoteID(let id):
            guard let url = await store.url(forNoteID: id) else { return reportMissingNote() }
            await open(url)
        case .newNote(let text):
            if text.isEmpty { await newNote() } else { await captureNewNote(copy: Self.pasteboard(holding: text)) }
        case .search(let query):
            await searchGallery(for: query)
        }
    }

    /// A link, a reminder or a Spotlight result named a note the notes folder no longer holds (CV-6.1).
    private func reportMissingNote() {
        reportError(String(localized: "Leaf could not open the note"), SheetError.noteNotFound)
    }
}
