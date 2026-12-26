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

    /// The note links to a picture before it is written, so its name is claimed at once and never handed out twice,
    /// even while the first picture is still being written (audit CP-10).
    @Test func aReservedNameIsClaimedAtOnceAndNeverHandedOutTwice() throws {
        let folder = try TemporaryFolder()
        let existing = Attachments.folder(in: folder.notes).appending(path: "Shot.png")
        try FileManager.default.createDirectory(
            at: existing.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("someone else's".utf8).write(to: existing)

        let first = try Attachments.reserve(
            preferredName: "Shot", untitledPrefix: "Image", fileExtension: "png", in: folder.notes)
        let second = try Attachments.reserve(
            preferredName: "Shot", untitledPrefix: "Image", fileExtension: "png", in: folder.notes)
        #expect(first.relativePath == "attachments/Shot 2.png")
        #expect(second.relativePath == "attachments/Shot 3.png", "the first claim holds before anything is written")
        #expect(try Data(contentsOf: first.url).isEmpty)
        #expect(try Data(contentsOf: existing) == Data("someone else's".utf8), "never overwritten")

        try Attachments.write(Data("picture".utf8), to: first.url)
        #expect(try Data(contentsOf: first.url) == Data("picture".utf8))
    }

    /// A disk allows 255 bytes per name, and an emoji can take 18 of them (audit DS-10).
    @Test func longEmojiNamesStillFitOnDisk() throws {
        let folder = try TemporaryFolder()
        let name = String(repeating: "👨‍👩‍👧", count: 80)
        let saved = try Attachments.save(Data("x".utf8), preferredName: name, fileExtension: "png", in: folder.notes)
        #expect(saved.url.lastPathComponent.utf8.count <= 255)
        #expect(try Data(contentsOf: saved.url) == Data("x".utf8))
        let again = try Attachments.save(Data("y".utf8), preferredName: name, fileExtension: "png", in: folder.notes)
        #expect(again.url != saved.url, "the numbered twin fits too")
    }

    /// An extension comes from outside (the type of a `data:` picture in an import), so it is a name too: one with a
    /// separator or a dot could climb out of the attachments folder, here through a folder that happens to be there.
    @Test(arguments: ["png/../../../escaped", "png/../../escaped", "..", "png\0", "p ng", "pñg"])
    func anExtensionThatIsNotPlainLettersIsRefused(fileExtension: String) throws {
        let folder = try TemporaryFolder()
        try FileManager.default.createDirectory(
            at: Attachments.folder(in: folder.notes).appending(path: "x.png"), withIntermediateDirectories: true)
        #expect(throws: CocoaError(.fileWriteInvalidFileName)) {
            try Attachments.save(Data("x".utf8), preferredName: "x", fileExtension: fileExtension, in: folder.notes)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.url.appending(path: "escaped").path))
        #expect(!FileManager.default.fileExists(atPath: folder.notes.appending(path: "escaped").path))
    }

    @Test func anExtensionInCapitalsIsKept() throws {
        let folder = try TemporaryFolder()
        let saved = try Attachments.save(Data("x".utf8), preferredName: "x", fileExtension: "HEIC", in: folder.notes)
        #expect(saved.relativePath == "attachments/x.HEIC")
    }

    @Test func namesAreSafeOnDisk() {
        let now = Date(timeIntervalSince1970: 1_758_000_000)
        #expect(Attachments.name(from: "holiday/photo:1", untitledPrefix: "Image", now: now) == "holiday-photo-1")
        #expect(Attachments.name(from: "  .hidden  ", untitledPrefix: "Image", now: now) == "hidden")
        #expect(
            Attachments.name(from: "", untitledPrefix: "Image", now: now) == "Image \(DateStamp.minute(now))",
            "an unnamed image is dated, the year first and the hour of 24")
        #expect(
            Attachments.name(from: String(repeating: "x", count: 300), untitledPrefix: "Image", now: now).count == 80)
    }
}
