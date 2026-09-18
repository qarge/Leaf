// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import LeafCore

@Suite struct VersionHistoryTests {
    let folder: TemporaryFolder
    let history: VersionHistory
    let id = UUID()
    let t0 = Date(timeIntervalSince1970: 1_790_000_000)

    init() throws {
        folder = try TemporaryFolder()
        history = VersionHistory(folder: folder.url.appending(path: "history"))
    }

    @Test func recordsAndReadsTextBack() throws {
        let text = "---\nid: x\n---\n# Привет 👋🏽\r\nline"
        try history.record(text, for: id, at: t0)
        let versions = history.versions(of: id)
        #expect(versions.map(\.date) == [t0])
        #expect(try history.text(of: versions[0]) == text)
    }

    @Test func aNewVersionNeedsTimeOrForceAndNewText() throws {
        try history.record("one", for: id, at: t0)
        try history.record("two", for: id, at: t0 + 60)
        #expect(history.versions(of: id).count == 1, "saves within the interval share a version")

        try history.record("two", for: id, at: t0 + 90, force: true)
        #expect(history.versions(of: id).count == 2, "a forced version is always kept")

        try history.record("two", for: id, at: t0 + 1000, force: true)
        #expect(history.versions(of: id).count == 2, "the same text is not stored twice")

        try history.record("three", for: id, at: t0 + 1000)
        #expect(try history.versions(of: id).map { try history.text(of: $0) } == ["three", "two", "one"])
    }

    @Test func notesDoNotShareHistory() throws {
        try history.record("mine", for: id, at: t0)
        #expect(history.versions(of: UUID()).isEmpty)
    }

    @Test func oldVersionsAreThinnedOut() {
        let now = t0
        let hour: TimeInterval = 3600
        let day: TimeInterval = 86_400
        let recent = [now - hour, now - 2 * hour]
        let sameDay = [now - 3 * day, now - 3 * day - 2 * hour]  // the later one stays
        let sameWeek = [now - 60 * day, now - 60 * day - day]  // one of them stays
        let keep = VersionHistory.versionsToKeep(recent + sameDay + sameWeek, now: now)

        #expect(keep.isSuperset(of: recent), "everything from the last day stays")
        #expect(keep.contains(sameDay[0]) && !keep.contains(sameDay[1]), "one per day for a month")
        #expect(keep.intersection(sameWeek).count == 1, "one per week after that")
    }

    @Test func savingANoteRecordsItsHistory() async throws {
        var history = self.history
        history.interval = 0
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery, history: history)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        note.body = "first"
        note = try await store.save(note)
        note.body = "second"
        note = try await store.save(note)

        let versions = await store.versions(of: note.id)
        #expect(versions.count == 2)
        #expect(try await store.text(of: versions[0]).hasSuffix("second"))
    }
}
