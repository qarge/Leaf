// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct AttachmentsTests {
    @Test func savingPutsTheFileNextToTheNotesAndNeverOverwrites() throws {
        let folder = try TemporaryFolder()
        let first = try Attachments.save(
            Data("one".utf8), preferredName: "Shot", fileExtension: "png", in: folder.notes)
        #expect(first.relativePath == "attachments/Shot.png")
        #expect(first.url.path.hasSuffix("attachments/Shot.png"))
        #expect(try Data(contentsOf: first.url) == Data("one".utf8))

        let second = try Attachments.save(
            Data("two".utf8), preferredName: "Shot", fileExtension: "png", in: folder.notes)
        #expect(second.relativePath == "attachments/Shot 2.png")
        #expect(try Data(contentsOf: first.url) == Data("one".utf8), "the first file is untouched")
    }

    /// Audit DS-10: a disk allows 255 bytes per name, and an emoji can take 18 of them.
    @Test func longEmojiNamesStillFitOnDisk() throws {
        let folder = try TemporaryFolder()
        let name = String(repeating: "👨‍👩‍👧", count: 80)
        let saved = try Attachments.save(Data("x".utf8), preferredName: name, fileExtension: "png", in: folder.notes)
        #expect(saved.url.lastPathComponent.utf8.count <= 255)
        #expect(try Data(contentsOf: saved.url) == Data("x".utf8))
        let again = try Attachments.save(Data("y".utf8), preferredName: name, fileExtension: "png", in: folder.notes)
        #expect(again.url != saved.url, "the numbered twin fits too")
    }

    @Test func namesAreSafeOnDisk() {
        let now = Date(timeIntervalSince1970: 1_758_000_000)
        #expect(Attachments.name(from: "holiday/photo:1", now: now) == "holiday-photo-1")
        #expect(Attachments.name(from: "  .hidden  ", now: now) == "hidden")
        #expect(Attachments.name(from: "", now: now).hasPrefix("Image "), "an unnamed image is dated")
        #expect(!Attachments.name(from: "", now: now).contains("/"))
        #expect(Attachments.name(from: String(repeating: "x", count: 300), now: now).count == 80)
    }
}
