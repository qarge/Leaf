// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing

@testable import LeafCore

/// Sealing and unsealing a note's picture links (whole-note encryption design, 2026-12-06).
@Suite struct PictureSealingTests {
    let a = Data([1, 2, 3, 4, 5])
    let b = Data([9, 8, 7])

    func notes() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "leaf-sealing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: Attachments.folder(in: folder), withIntermediateDirectories: true)
        return folder
    }

    func put(_ data: Data, _ name: String, in notes: URL) throws -> URL {
        let url = Attachments.folder(in: notes).appending(path: name)
        try data.write(to: url)
        return url
    }

    /// The sources of every `](…)` in a body.
    func sources(_ body: String) -> [String] {
        body.components(separatedBy: "](").dropFirst().map { String($0.prefix { $0 != ")" }) }
    }

    func sealedFiles(in notes: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: Attachments.folder(in: notes), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == SealedPicture.fileExtension }
    }

    /// What a version 3 note's `plain-links` lists (review of Task 8): the name of every file in `attachments` a link
    /// of any kind names, the file there or not, unless the link is sealed; encoded as Leaf writes links, so a name
    /// with spaces stays one word, sorted, each once.
    @Test func thePlainLinksIntoAttachmentsAreListedByName() throws {
        let notes = try notes()
        let sealed = SealedPicture.link(to: "attachments/x.leafpic", key: SealedPicture.newKey())
        let names = { (text: String) in PictureSealing.plainLinkNames(in: text, notesFolder: notes) }
        #expect(names("![](attachments/a.png)") == ["a.png"], "the file need not exist")
        #expect(
            names("[dl](attachments/doc.pdf) ![](attachments/a.png) ![](attachments/a.png)") == ["a.png", "doc.pdf"])
        #expect(names("![](\(sealed)) and ![](attachments/Shot%20(1)%202.png)") == ["Shot%20%281%29%202.png"])
        #expect(names("![](attachments/Folder/b,%20c.png)") == ["b,%20c.png"])
        #expect(names("![](\(notes.path)/attachments/a.png)") == ["a.png"])
        #expect(names("![](\(sealed))").isEmpty)
        #expect(names("![](https://example.com/a.png) [site](https://example.com)").isEmpty)
        #expect(
            names("![](elsewhere/a.png)\n```\n![](attachments/a.png)\n```").isEmpty,
            "text in a code block links nothing")
    }

    @Test func eachFileIsSealedOnce() throws {
        let notes = try notes()
        let aURL = try put(a, "a.png", in: notes)
        let bURL = try put(b, "b.png", in: notes)
        _ = try put(Data("pdf".utf8), "doc.pdf", in: notes)
        let body = """
            ![](attachments/a.png) ![x](attachments/a.png)
            ![](attachments/b.png)
            ![](https://example.com/p.png)
            ![](/tmp/c.png)
            [doc](attachments/doc.pdf)
            """
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(try sealedFiles(in: notes).count == 2)
        #expect(sealed.originals.map(\.lastPathComponent) == ["a.png", "b.png"])
        #expect(sealed.leftPlain == 2)
        #expect(sealed.otherFiles == 1)
        #expect(sealed.body.contains("[doc](attachments/doc.pdf)"))
        let links = sources(sealed.body).filter { $0.contains(".leafpic#key=") }
        #expect(links.count == 3)
        let expected = [aURL: a, bURL: b]
        for (original, bytes) in expected {
            #expect(try Data(contentsOf: original) == bytes)
        }
        // each copy opens to its original's bytes
        var opened: [Data] = []
        for link in links {
            let parts = SealedPicture.parts(of: link)
            let file = try Data(contentsOf: notes.appending(path: parts.path))
            opened.append(try SealedPicture.open(file, with: #require(parts.key)).bytes)
        }
        #expect(opened == [a, a, b])
        #expect(links[0] == links[1])
    }

    @Test func sealingNeverTouchesAnOriginal() throws {
        let notes = try notes()
        let aURL = try put(a, "a.png", in: notes)
        let bURL = try put(b, "b.png", in: notes)
        _ = try PictureSealing.sealLinks(in: "![](attachments/a.png) ![](attachments/b.png)", notesFolder: notes)
        #expect(try Data(contentsOf: aURL) == a)
        #expect(try Data(contentsOf: bURL) == b)
    }

    @Test func anEmptyClaimIsNotSealed() throws {
        let notes = try notes()
        _ = try put(Data(), "a.png", in: notes)
        let body = "![](attachments/a.png)"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(sealed.body == body)
        #expect(sealed.leftPlain == 1)
        #expect(sealed.originals.isEmpty)
        #expect(try sealedFiles(in: notes).isEmpty)
        #expect(PictureSealing.plainLinks(in: body, notesFolder: notes).map(\.lastPathComponent) == ["a.png"])
    }

    @Test func aLinkInACodeBlockStaysText() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let body = "```\n![](attachments/a.png)\n```\n"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(sealed.body == body)
        #expect(try sealedFiles(in: notes).isEmpty)
    }

    @Test func widthAndAltAreKept() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let sealed = try PictureSealing.sealLinks(in: "![Cat|300](attachments/a.png)", notesFolder: notes)
        let pattern = #/^!\[Cat\|300\]\(attachments/[A-Za-z0-9]{10}\.leafpic#key=[A-Za-z0-9_-]{43}\)$/#
        #expect(sealed.body.wholeMatch(of: pattern) != nil)
    }

    /// A picture iCloud has evicted shows as `.name.icloud` until it comes down: still a file the text points at, and
    /// listed (review of group A).
    @Test func anEvictedPictureIsStillPointedAt() throws {
        let notes = try notes()
        _ = try put(a, ".b.png.icloud", in: notes)
        _ = try put(a, ".x.leafpic.icloud", in: notes)
        let text = "<img src=\"attachments/b.png\"> <img src=\"attachments/x.leafpic\">"
        #expect(try PictureSealing.namesPointedAt(in: text, notesFolder: notes) == ["b.png"])
    }

    /// A text that points nowhere into the folder needs no listing of it, which every save of an unlocked note would
    /// pay for: nothing is named, even when the folder cannot be listed (review of group A).
    @Test func aTextPointingNowhereNeedsNoListing() throws {
        let notes = try notes()
        let folder = Attachments.folder(in: notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder)
        defer { restorePermissions(of: folder) }
        #expect(try PictureSealing.namesPointedAt(in: "![](elsewhere/a.png) words", notesFolder: notes) == [])
        #expect(throws: (any Error).self) {
            try PictureSealing.namesPointedAt(in: "<img src=\"attachments/a.png\">", notesFolder: notes)
        }
    }

    @Test func oddNamesRoundTrip() throws {
        let notes = try notes()
        let original = try put(a, "Фото 1.png", in: notes)
        let link = "![](attachments/%D0%A4%D0%BE%D1%82%D0%BE%201.png)"
        let sealed = try PictureSealing.sealLinks(in: link, notesFolder: notes)
        #expect(sealed.originals.count == 1)
        try FileManager.default.removeItem(at: original)
        let back = try PictureSealing.unsealLinks(in: sealed.body, notesFolder: notes)
        #expect(back.body == link)
        #expect(try Data(contentsOf: original) == a)
        #expect(back.sealedCopies.count == 1)
        // with the name taken meanwhile, the next free one is written and linked
        let again = try PictureSealing.unsealLinks(in: sealed.body, notesFolder: notes)
        #expect(again.body == "![](attachments/%D0%A4%D0%BE%D1%82%D0%BE%201%202.png)")
        #expect(try Data(contentsOf: Attachments.folder(in: notes).appending(path: "Фото 1 2.png")) == a)
        #expect(try Data(contentsOf: original) == a)
    }

    @Test func twoLinksToOneSealedFileUnsealOnce() throws {
        let notes = try notes()
        let original = try put(a, "a.png", in: notes)
        let sealed = try PictureSealing.sealLinks(
            in: "![](attachments/a.png) ![](attachments/a.png)", notesFolder: notes)
        try FileManager.default.removeItem(at: original)
        let back = try PictureSealing.unsealLinks(in: sealed.body, notesFolder: notes)
        #expect(back.body == "![](attachments/a.png) ![](attachments/a.png)")
        #expect(back.sealedCopies.count == 1)
        #expect(back.written.map(\.lastPathComponent) == ["a.png"], "the plain file written, for a clean-up")
        let plain = try FileManager.default.contentsOfDirectory(
            at: Attachments.folder(in: notes), includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "png" }
        #expect(plain.count == 1)
    }

    @Test func aSealedFileThatDoesNotOpenKeepsItsLink() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let sealed = try PictureSealing.sealLinks(in: "![](attachments/a.png)", notesFolder: notes)
        let wrongKey = SealedPicture.parts(of: sources(sealed.body)[0]).path
        let body = "![](\(SealedPicture.link(to: wrongKey, key: SealedPicture.newKey())))"
        let back = try PictureSealing.unsealLinks(in: body, notesFolder: notes)
        #expect(back.body == body)
        #expect(back.sealedCopies.isEmpty)
        // not sealed at all, and missing
        _ = try put(a, "x.leafpic", in: notes)
        let notSealed = "![](\(SealedPicture.link(to: "attachments/x.leafpic", key: SealedPicture.newKey())))"
        #expect(try PictureSealing.unsealLinks(in: notSealed, notesFolder: notes).body == notSealed)
        let missing = "![](\(SealedPicture.link(to: "attachments/none.leafpic", key: SealedPicture.newKey())))"
        #expect(try PictureSealing.unsealLinks(in: missing, notesFolder: notes).body == missing)
    }

    @Test func aCraftedNameCannotLeaveTheFolder() throws {
        let notes = try notes()
        let key = SealedPicture.newKey()
        let file = try SealedPicture.seal(a, named: "../../evil.png", with: key)
        _ = try put(file, "x.leafpic", in: notes)
        let body = "![](\(SealedPicture.link(to: "attachments/x.leafpic", key: key)))"
        let back = try PictureSealing.unsealLinks(in: body, notesFolder: notes)
        let path = SealedPicture.parts(of: sources(back.body)[0]).path.removingPercentEncoding ?? ""
        let written = notes.appending(path: path)
        #expect(Backups.isInside(written, Attachments.folder(in: notes)))
        #expect(written.pathExtension == "png")
        #expect(try Data(contentsOf: written) == a)
        #expect(
            !FileManager.default.fileExists(atPath: notes.deletingLastPathComponent().appending(path: "evil.png").path))
        // a name without an extension is refused: the link stays
        let bare = try SealedPicture.seal(a, named: "noextension", with: key)
        _ = try put(bare, "y.leafpic", in: notes)
        let bareBody = "![](\(SealedPicture.link(to: "attachments/y.leafpic", key: key)))"
        #expect(try PictureSealing.unsealLinks(in: bareBody, notesFolder: notes).body == bareBody)
    }

    /// A plain file that cannot be made stops the unsealing, as one that cannot be written does, so the note stays
    /// encrypted with every picture; only a name Leaf makes no file with keeps its sealed link (review of Task 5).
    @Test func aPlainFileThatCannotBeMadeStopsTheUnsealing() throws {
        let notes = try notes()
        let key = SealedPicture.newKey()
        _ = try put(try SealedPicture.seal(a, named: "photo.jpg", with: key), "x.leafpic", in: notes)
        _ = try put(try SealedPicture.seal(a, named: "odd.j-g", with: key), "y.leafpic", in: notes)
        let odd = "![](\(SealedPicture.link(to: "attachments/y.leafpic", key: key)))"
        #expect(try PictureSealing.unsealLinks(in: odd, notesFolder: notes).body == odd)

        let folder = Attachments.folder(in: notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { restorePermissions(of: folder) }
        let body = "![](\(SealedPicture.link(to: "attachments/x.leafpic", key: key)))"
        #expect(throws: POSIXError.self) { try PictureSealing.unsealLinks(in: body, notesFolder: notes) }
    }

    /// A copy that fails takes the copies made before it away, and the body is not rewritten: nothing half-sealed, and
    /// no sealed file that no link opens (Task 5, ruling 3).
    @Test func aCopyThatFailsTakesTheOthersAway() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let unreadable = try put(b, "b.png", in: notes).path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadable)
        defer { restorePermissions(of: unreadable) }
        #expect(throws: (any Error).self) {
            try PictureSealing.sealLinks(in: "![](attachments/a.png) ![](attachments/b.png)", notesFolder: notes)
        }
        #expect(try sealedFiles(in: notes).isEmpty)
    }

    /// A plain link to a sealed picture, `[photo](….leafpic#key=…)`, is unsealed with the picture links to it: left
    /// sealed, it would name a file no key opens once the note is plain (review of Task 5).
    @Test func aPlainLinkToASealedPictureIsUnsealedToo() throws {
        let notes = try notes()
        let key = SealedPicture.newKey()
        _ = try put(try SealedPicture.seal(a, named: "photo.jpg", with: key), "x.leafpic", in: notes)
        let link = SealedPicture.link(to: "attachments/x.leafpic", key: key)
        let unsealed = try PictureSealing.unsealLinks(in: "![](\(link)) [photo](\(link))", notesFolder: notes)
        #expect(unsealed.body == "![](attachments/photo.jpg) [photo](attachments/photo.jpg)")
        #expect(unsealed.written.map(\.lastPathComponent) == ["photo.jpg"])
    }

    /// Every destination is found where it is written, escaped or in `<…>`; an empty one names nothing that stays
    /// readable (review of Task 5).
    @Test func everyDestinationIsFoundAsWritten() throws {
        let notes = try notes()
        _ = try put(a, "a (1).png", in: notes)
        let body = "![](<attachments/a (1).png>) ![](attachments/a%20\\(1\\).png) ![]()"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(sources(sealed.body).filter { $0.contains(".leafpic#key=") }.count == 1)
        #expect(sealed.body.hasSuffix("![]()"))
        #expect(sealed.leftPlain == 1, "the escaped one is no file Leaf finds; the empty one names none")
    }

    @Test func aFileAPlainLinkStillNamesIsNotAnOriginal() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let body = "![](attachments/a.png) [dl](attachments/a.png)"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(sealed.originals.isEmpty)
        #expect(sealed.otherFiles == 1)
        #expect(sealed.body.hasSuffix("[dl](attachments/a.png)"))
        #expect(sealed.body.contains(".leafpic#key="))
    }

    @Test func aSymlinkSpellingOfThatFileCountsToo() throws {
        let notes = try notes()
        let original = try put(a, "a.png", in: notes)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: notes).appending(path: "sym.png"), withDestinationURL: original)
        let body = "![](attachments/a.png) [dl](attachments/sym.png)"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(sealed.originals.isEmpty)
        #expect(sealed.body.hasSuffix("[dl](attachments/sym.png)"))
    }

    @Test func aPictureTooLargeToShowStaysPlain() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let body = "![](attachments/a.png)"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes, largest: 5)
        #expect(sealed.body == body)
        #expect(sealed.originals.isEmpty)
        #expect(sealed.leftPlain == 1)
        #expect(try sealedFiles(in: notes).isEmpty)
        // a sealed file over the cap keeps its link
        let ok = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        let back = try PictureSealing.unsealLinks(in: ok.body, notesFolder: notes, largest: 10)
        #expect(back.body == ok.body)
        #expect(back.sealedCopies.isEmpty)
    }

    @Test func aSealedCopyOneByteOverTheCapStaysPlain() throws {
        let notes = try notes()
        _ = try put(a, "a.png", in: notes)
        let body = "![](attachments/a.png)"
        let overhead = 8 + 12 + 16 + 2 + "a.png".utf8.count
        let over = try PictureSealing.sealLinks(in: body, notesFolder: notes, largest: a.count + overhead - 1)
        #expect(over.body == body)
        #expect(over.originals.isEmpty)
        let fits = try PictureSealing.sealLinks(in: body, notesFolder: notes, largest: a.count + overhead)
        #expect(fits.originals.count == 1)
        // the copy is exactly at the cap
        let copy = try #require(try sealedFiles(in: notes).first)
        #expect(try Data(contentsOf: copy).count == a.count + overhead)
    }

    @Test func aSymlinkedPictureStaysPlain() throws {
        let notes = try notes()
        let big = try put(Data(count: 100_000), "big.png", in: notes)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: notes).appending(path: "sym.png"), withDestinationURL: big)
        let body = "![](attachments/sym.png)"
        let sealed = try PictureSealing.sealLinks(in: body, notesFolder: notes, largest: 1000)
        #expect(sealed.body == body)
        #expect(sealed.leftPlain == 1)
        #expect(sealed.originals.isEmpty)
        #expect(try sealedFiles(in: notes).isEmpty)
        // and with no cap in the way
        let uncapped = try PictureSealing.sealLinks(in: body, notesFolder: notes)
        #expect(uncapped.body == body)
        #expect(uncapped.originals.isEmpty)
        // a symlinked sealed file is not unsealed
        let key = SealedPicture.newKey()
        let file = try put(try SealedPicture.seal(a, named: "a.png", with: key), "r.leafpic", in: notes)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: notes).appending(path: "s.leafpic"), withDestinationURL: file)
        let link = "![](\(SealedPicture.link(to: "attachments/s.leafpic", key: key)))"
        let back = try PictureSealing.unsealLinks(in: link, notesFolder: notes)
        #expect(back.body == link)
        #expect(back.sealedCopies.isEmpty)
    }

    @Test func aSymlinkLeftPlainKeepsItsTargetOutOfTheOriginals() throws {
        let notes = try notes()
        let big = try put(a, "big.png", in: notes)
        try FileManager.default.createSymbolicLink(
            at: Attachments.folder(in: notes).appending(path: "sym.png"), withDestinationURL: big)
        let sealed = try PictureSealing.sealLinks(
            in: "![](attachments/sym.png) ![](attachments/big.png)", notesFolder: notes)
        #expect(sealed.originals.isEmpty)
        #expect(sealed.leftPlain == 1)
        #expect(sealed.body.hasPrefix("![](attachments/sym.png) "))
    }
}
