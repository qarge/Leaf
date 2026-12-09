// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// Budgets are for release builds; `swift test` builds debug code, several times slower, so the assertions are loose
/// and the real numbers are printed (as in MarkdownEngineTests).
@Suite struct PerformanceTests {
    /// The `plain-links` list is made on every write of an encrypted note: read where the text points into the folder,
    /// never by searching the text for each file, which took seconds for a long note and a folder of a thousand
    /// pictures (final review).
    @Test func listingPlainLinksStaysQuickWithAThousandPictures() throws {
        let folder = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        for index in 0..<1_000 { try Data([1]).write(to: attachments.appending(path: "Pasted \(index).png")) }
        let line = "Text with **bold**, `code`, [a link](https://example.com), ![[Pasted 7.png]] и кириллица."
        let text = NoteText(parsing: (0..<2_000).map { "\($0) \(line)" }.joined(separator: "\n"))
        var list: String?
        let took = ContinuousClock().measure { list = NoteStore.plainLinks(of: text, notesFolder: folder.notes) }
        print("plain-links of a 2,000-line note, 1,000 pictures: \(took)")
        #expect(list == "Pasted%207.png")
        #expect(took < .seconds(2))
    }

    /// Every save of an unlocked encrypted note seals it again and writes its `plain-links` list: the text is parsed
    /// twice, its links into the folder resolved and the folder listed (final review). Measured for a long note with a
    /// picture every hundred lines in a folder of a thousand pictures: in a release build about 50 ms, against 18 ms
    /// for the same note plain, on the store's actor and never on the main thread. A link costs about 70 µs more, so a
    /// note of two thousand picture links takes about 0.3 s.
    @Test func savingALongEncryptedNoteStaysQuick() async throws {
        let folder = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        for index in 0..<1_000 { try Data([1]).write(to: attachments.appending(path: "Pasted \(index).png")) }
        let store = NoteStore(folder: folder.notes, recoveryFolder: folder.recovery)
        var note = try await store.createNote(untitledPrefix: "Untitled")
        let line = "Text with **bold**, `code`, [a link](https://example.com) и кириллица."
        note.body = (0..<2_000).map { $0 % 100 == 0 ? "![](attachments/Pasted%20\($0 / 100).png)" : "\($0) \(line)" }
            .joined(separator: "\n")
        note = try await store.save(note)
        note = try await store.encrypt(note, with: NoteCipher.newLock(password: "pw", rounds: 1_000), hint: nil)
        note.body += "\nOne more line."
        let unlocked = note
        let start = ContinuousClock.now
        note = try await store.save(unlocked)
        let took = ContinuousClock.now - start
        print("save of an unlocked 2,000-line encrypted note, 20 of 1,000 pictures linked: \(took)")
        #expect(
            NoteText(parsing: try readString(note.url))[PictureSealing.plainLinksKey]?.split(separator: " ").count == 20
        )
        #expect(took < .seconds(2))
    }
}
