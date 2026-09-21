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

    @Test func namesAreSafeOnDisk() {
        let now = Date(timeIntervalSince1970: 1_758_000_000)
        #expect(Attachments.name(from: "holiday/photo:1", now: now) == "holiday-photo-1")
        #expect(Attachments.name(from: "  .hidden  ", now: now) == "hidden")
        #expect(Attachments.name(from: "", now: now).hasPrefix("Image "), "an unnamed image is dated")
        #expect(!Attachments.name(from: "", now: now).contains("/"))
        #expect(Attachments.name(from: String(repeating: "x", count: 300), now: now).count == 80)
    }
}
