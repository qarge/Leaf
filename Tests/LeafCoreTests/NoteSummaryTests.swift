// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing
import os

@testable import LeafCore

@Suite struct NoteSummaryTests {
    // MARK: The preview

    @Test func previewSkipsTheTitleAndMarkdown() {
        let body = "# Groceries\n\n- [ ] **milk**\n- bread `x`\n> quote\n```\ncode\n```\n---\nend"
        #expect(NoteSummary.preview(of: body, skipsTitle: true) == "milk bread x quote code end")
        #expect(NoteSummary.preview(of: "only a title", skipsTitle: true) == "")
        #expect(NoteSummary.preview(of: String(repeating: "word ", count: 100), skipsTitle: false).count == 200)
    }

    /// The first line, a sealed picture alone, says no title (ADR-0020), so the second one is it.
    @Test func thePreviewStartsAfterTheLineOfTheTitle() {
        let body = "![](attachments/x.leafpic#key=\(String(repeating: "a", count: 43)))\nTrip\nto the sea"
        #expect(NoteSummary.preview(of: body, skipsTitle: true) == "to the sea")
    }

    @Test func aSearchHitIsShownAroundTheMatch() throws {
        let body = String(repeating: "filler words here. ", count: 30) + "the ferry leaves at six"
        let summary = NoteSummary(
            url: URL(filePath: "/tmp/Trip.md"), noteID: nil, title: "Trip", preview: String(body.prefix(200)),
            created: Date(), modified: Date(), isPinned: false, body: body)
        let shown = try #require(summary.preview(matching: "ferry"))
        let match = try #require(shown.range(of: "ferry"))
        #expect(shown.hasPrefix("…"), "the line is cut before the match, not after it")
        #expect(shown.distance(from: shown.startIndex, to: match.lowerBound) < 50, "the match is near the start")
        #expect(summary.preview(matching: "") == summary.preview, "without a query the usual preview shows")
        #expect(summary.preview(matching: "Trip") == summary.preview, "a title-only match keeps the preview")
    }

    // MARK: The scan

    /// Reading every note (the gallery, the suggestions) runs beside the store, so a save, which writes the recovery
    /// journal only once it runs, never queues behind it (audit CP-3).
    @Test func aFolderScanRunsBesideABusyStore() async throws {
        let folder = try TemporaryFolder()
        try Data("# Read".utf8).write(to: folder.notes.appending(path: "Read.md"))
        let isBusy = OSAllocatedUnfairLock(initialState: false)
        let release = DispatchSemaphore(value: 0)
        let store = NoteStore(
            folder: folder.notes, recoveryFolder: folder.recovery,
            readFile: { url in
                isBusy.withLock { $0 = true }
                _ = release.wait(timeout: .now() + 60)  // a scan that queues behind this one finds it over
                isBusy.withLock { $0 = false }
                return try Data(contentsOf: url)
            })
        let note = try await store.createNote(untitledPrefix: "Untitled")
        let saving = Task { try await store.save(note) }
        try #require(await eventually { isBusy.withLock { $0 } })

        #expect(await store.summaries().map(\.title) == ["Read"])

        #expect(isBusy.withLock { $0 }, "the scan did not wait for the store")
        release.signal()
        _ = try await saving.value
    }

    // MARK: The notes of a folder

    @Test func summariesShowTheNotesOfTheFolderItself() async throws {
        let folder = try TemporaryFolder()
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        var note = try await store.createNote(untitledPrefix: "Untitled", now: Date(timeIntervalSince1970: 1_000))
        note.body = "# Plans 🍃\nTrip to the sea"
        note = try await store.setPinned(true, for: try await store.save(note))
        try Data("no frontmatter here".utf8).write(to: folder.notes.appending(path: "Loose.md"))
        try Data("".utf8).write(to: folder.notes.appending(path: "Empty file.md"))
        try Data("x".utf8).write(to: folder.notes.appending(path: ".hidden.md"))
        try Data("x".utf8).write(to: folder.notes.appending(path: "image.png"))
        try FileManager.default.createDirectory(
            at: folder.notes.appending(path: "Sub.md"), withIntermediateDirectories: true)

        let summaries = await store.summaries()
        #expect(Set(summaries.map(\.title)) == ["Empty file", "no frontmatter here", "Plans 🍃"])
        let plans = try #require(summaries.first { $0.title == "Plans 🍃" })
        #expect(plans.noteID == note.id)
        #expect(plans.preview == "Trip to the sea")
        #expect(plans.isPinned)
        #expect(plans.created == Date(timeIntervalSince1970: 1_000))
        #expect(summaries.contains { $0.title == "Empty file" }, "a note without text is titled by its file name")
        #expect(summaries.first { $0.title == "no frontmatter here" }?.noteID == nil)
    }

    // MARK: Pins and colours

    @Test func pinningKeepsTheRestOfTheFile() async throws {
        let folder = try TemporaryFolder()
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let url = folder.notes.appending(path: "Kept.md")
        try Data("---\nid: 6F9619FF-8B86-D011-B42D-00CF4FC964FF\ntags: a\n---\nBody\n".utf8).write(to: url)
        let pinned = try await store.setPinned(true, for: try await store.open(url))
        let text = try readString(url)
        #expect(text.contains("\ntags: a\n") && text.contains("\npinned: true\n") && text.hasSuffix("---\nBody\n"))
        _ = try await store.setPinned(false, for: pinned)
        let unpinned = try readString(url)
        #expect(unpinned.contains("\ntags: a\n") && !unpinned.contains("pinned") && unpinned.hasSuffix("---\nBody\n"))
    }

    /// A colour label is one frontmatter line; the rest of the file, unknown keys and all, stays byte for byte, and
    /// so does its modification date.
    @Test func aColourLabelChangesOneLineAndNothingElse() async throws {
        let folder = try TemporaryFolder()
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        let url = folder.notes.appending(path: "Kept.md")
        let head =
            "---\nid: 6F9619FF-8B86-D011-B42D-00CF4FC964FF\ncreated: 2023-11-14T22:13:20Z\ntags: [a, b]  # mine\n"
        let tail = "---\nBody\r\n  ✨\n"
        let original = head + tail
        try Data(original.utf8).write(to: url)
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)

        let colored = try await store.setColor(.blue, for: try await store.open(url))
        #expect(try readString(url) == head + "color: blue\n" + tail)
        #expect(await store.summaries().first?.color == .blue)
        let modified = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        #expect(modified == old)

        _ = try await store.setColor(nil, for: colored)
        #expect(try readString(url) == original, "taking the label away gives the file back as it was")
    }

    @Test func aColourLeafDoesNotKnowIsLeftAlone() async throws {
        let folder = try TemporaryFolder()
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        try Data("---\ncolor: teal\n---\nBody\n".utf8).write(to: folder.notes.appending(path: "Teal.md"))
        #expect(await store.summaries().first?.color == nil)
        #expect(try readString(folder.notes.appending(path: "Teal.md")) == "---\ncolor: teal\n---\nBody\n")
    }

    @Test func pinningKeepsTheModificationDate() async throws {
        let folder = try TemporaryFolder()
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "Older note"
        note = try await store.save(note)
        let past = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: note.url.path)

        note = try await store.setPinned(true, for: note)
        let modified = try FileManager.default.attributesOfItem(atPath: note.url.path)[.modificationDate] as? Date
        #expect(modified == past)
        #expect(await store.summaries().first?.isPinned == true)
        #expect(await store.summaries().first?.modified == past)
    }

    // MARK: Order and search

    @Test func sortingPutsPinnedFirst() {
        func summary(_ title: String, created: Double, modified: Double, isPinned: Bool = false) -> NoteSummary {
            NoteSummary(
                url: URL(filePath: "/n/\(title).md"), noteID: nil, title: title, preview: "",
                created: Date(timeIntervalSince1970: created), modified: Date(timeIntervalSince1970: modified),
                isPinned: isPinned)
        }
        let notes = [
            summary("b note 10", created: 1, modified: 5), summary("A note 2", created: 3, modified: 1),
            summary("pinned", created: 0, modified: 0, isPinned: true), summary("c", created: 2, modified: 9),
        ]
        #expect(NoteSortOrder.modified.sorted(notes).map(\.title) == ["pinned", "c", "b note 10", "A note 2"])
        #expect(NoteSortOrder.created.sorted(notes).map(\.title) == ["pinned", "A note 2", "c", "b note 10"])
        #expect(NoteSortOrder.title.sorted(notes).map(\.title) == ["pinned", "A note 2", "b note 10", "c"])
    }

    @Test func galleryMatchesEveryWordInTitleOrBody() {
        let note = NoteSummary(
            url: URL(filePath: "/tmp/a.md"), noteID: nil, title: "Café plans", preview: "", created: .now,
            modified: .now, isPinned: false, body: "Café plans\nBook the train to Ёлкино")
        #expect(note.matches("cafe"))
        #expect(note.matches("TRAIN plans"))
        #expect(note.matches("ёлкино"))
        #expect(!note.matches("train bus"))
    }
}
