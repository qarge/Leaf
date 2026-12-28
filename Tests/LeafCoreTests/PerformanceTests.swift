// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

/// Budgets are for release builds; `swift test` builds debug code, several times slower, so the assertions are loose
/// and the real numbers are printed (as in MarkdownEngineTests).
@Suite struct PerformanceTests {
    /// The `plain-links` list is made on every write of an encrypted note: read where the text points into the folder,
    /// never by searching the text for each file, which takes seconds for a long note and a folder of a thousand
    /// pictures.
    @Test func listingPlainLinksStaysQuickWithAThousandPictures() throws {
        let folder = try TemporaryFolder()
        let attachments = Attachments.folder(in: folder.notes)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        for index in 0..<1_000 { try Data([1]).write(to: attachments.appending(path: "Pasted \(index).png")) }
        let line =
            "Text with **bold**, `code`, [a link](https://example.com), ![[Pasted 7.png]], an \\_escape\\_ и кириллица."
        let text = NoteText(parsing: (0..<2_000).map { "\($0) \(line)" }.joined(separator: "\n"))
        var list: String?
        let took = ContinuousClock().measure { list = NoteStore.plainLinks(of: text, notesFolder: folder.notes) }
        print("plain-links of a 2,000-line note, 1,000 pictures: \(took)")
        #expect(list == "Pasted%207.png")
        #expect(took < .seconds(2))
    }

    /// Deleting a note forever looks for its pictures in every note on the store's own queue, where a save waits for
    /// it: `String`'s search without letter case took 12 seconds for these. About 0.4 s in a release build.
    @Test func lookingForTenPicturesInAThousandNotesStaysQuick() throws {
        let folder = try TemporaryFolder()
        let line = "Text with **bold**, [a link](https://example.com/a%20b), an \\_escape\\_ и кириллица.\n"
        for index in 0..<1_000 {
            try folder.write(String(repeating: line, count: 35), to: "Note \(index).md")
        }
        let pictures = try (0..<10).map { try folder.picture("Pasted \($0)") }
        var named: Set<URL>?
        let took = ContinuousClock().measure {
            named = Attachments.stillNamed(
                pictures, inFilesUnder: [folder.notes], skipping: Attachments.folder(in: folder.notes))
        }
        print("ten pictures looked for in 1,000 notes of 3 KB: \(took)")
        #expect(named == [])
        #expect(took < .seconds(5))
    }

    /// One long file among the notes is read as fast as many short ones: a letter that is two without its case, as `ß`
    /// is, moved the rest of the text, and 2 MB of German took 7 seconds. About 0.3 s in a release build.
    @Test func lookingForAPictureInALongFileStaysQuick() {
        let text = String(repeating: "Größe & Maß der Straße\n", count: 80_000)
        var isNamed = true
        let took = ContinuousClock().measure { isNamed = Attachments.names("Fuß.png", in: text) }
        print("a picture looked for in 2 MB of German: \(took)")
        #expect(!isNamed)
        #expect(took < .seconds(5))
    }

    /// Thousands of accents on one letter are one `Character`, and putting them in order took a text of 256 kB 18
    /// seconds.
    @Test func lookingForAPictureUnderManyAccentsStaysQuick() {
        let accents = String(repeating: "\u{301}\u{327}", count: 64_000)
        var isNamed = false
        let took = ContinuousClock().measure {
            isNamed = Attachments.names("b.png", in: "a\(accents)&amp;%20a\(accents) b.png")
        }
        print("a picture looked for under 256,000 accents: \(took)")
        #expect(isNamed)
        #expect(took < .seconds(5))
    }

    /// The same on a line of the frontmatter or at the body's start, which every reader of a note looks at.
    @Test(arguments: ["A", "---\nA\n---\n", "---\nA: 1\n---\n", "---\nid: A\n---\n", "---\nid: 1\n-A\n---\n"])
    func aNoteWithManyAccentsIsReadQuickly(layout: String) {
        let text = layout.replacing("A", with: "a" + String(repeating: "\u{301}\u{327}", count: 32_000))
        let took = ContinuousClock().measure {
            let note = NoteText(parsing: text)
            _ = (note["id"], NoteCipher.isSealed(note.body))
        }
        #expect(took < .seconds(2))
    }

    /// Every save of an unlocked encrypted note seals it again and writes its `plain-links` list: the text is parsed
    /// twice, its links into the folder resolved and the folder listed. Measured for a long note with a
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
        let took = try await ContinuousClock().measure { note = try await store.save(unlocked) }
        print("save of an unlocked 2,000-line encrypted note, 20 of 1,000 pictures linked: \(took)")
        #expect(
            NoteText(parsing: try readString(note.url))[PictureSealing.plainLinksKey]?.split(separator: " ").count == 20
        )
        #expect(took < .seconds(2))
    }
}
