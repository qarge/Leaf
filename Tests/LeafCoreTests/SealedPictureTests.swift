// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing

@testable import LeafCore

/// Sealed picture files (whole-note encryption design, 2026-12-06).
@Suite struct SealedPictureTests {
    let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 1, 2, 3, 4])

    @Test func aSealedPictureOpensWithItsKeyOnly() throws {
        let key = SealedPicture.newKey()
        let file = try SealedPicture.seal(png, named: "Фото 1.png", with: key)
        let opened = try SealedPicture.open(file, with: key)
        #expect(opened.name == "Фото 1.png")
        #expect(opened.bytes == png)
        #expect(throws: SealedPictureError.cannotOpen) { try SealedPicture.open(file, with: SealedPicture.newKey()) }
    }

    /// Every key is 256 bits, as `newKey` and a link's 43 characters make it: a shorter one neither seals nor opens a
    /// file made with it (review of Task 3).
    @Test func onlyA256BitKeySealsOrOpens() throws {
        let short = SymmetricKey(size: .bits128)
        #expect(throws: (any Error).self) { try SealedPicture.seal(png, named: "a.png", with: short) }
        let prefix = Data("LEAFPIC".utf8) + Data([1])
        let plain = Data([0, 5]) + Data("a.png".utf8) + png
        let made = try #require(try AES.GCM.seal(plain, using: short, authenticating: prefix).combined)
        #expect(throws: SealedPictureError.cannotOpen) { try SealedPicture.open(prefix + made, with: short) }
    }

    /// In the magic, the version, the nonce, the ciphertext and the tag, which is counted from the end.
    @Test(arguments: [0, 7, 8, 8 + 12 + 3, -1]) func aChangedByteDoesNotOpen(offset: Int) throws {
        let key = SealedPicture.newKey()
        var file = try SealedPicture.seal(png, named: "a.png", with: key)
        file[offset < 0 ? file.count + offset : offset] ^= 0x01
        #expect(throws: SealedPictureError.self) { try SealedPicture.open(file, with: key) }
    }

    @Test func aFileThatIsNoSealedPictureIsRefused() {
        #expect(throws: SealedPictureError.notSealed) {
            try SealedPicture.open(Data("x".utf8), with: SealedPicture.newKey())
        }
    }

    @Test func theKeyTravelsInTheLink() throws {
        let key = SealedPicture.newKey()
        let link = SealedPicture.link(to: "attachments/abc.leafpic", key: key)
        let parts = SealedPicture.parts(of: link)
        #expect(parts.path == "attachments/abc.leafpic")
        let original = key.withUnsafeBytes { Data($0) }
        #expect(parts.key?.withUnsafeBytes { Data($0) } == original)
        #expect(link.hasSuffix("#key=" + link.suffix(43)) && link.split(separator: "=").last?.count == 43)

        let plain = SealedPicture.parts(of: "attachments/photo#1.png")
        #expect(plain.path == "attachments/photo#1.png" && plain.key == nil)
        let notSealedName = "attachments/a.png#key=" + String(repeating: "A", count: 43)
        let whole = SealedPicture.parts(of: notSealedName)
        #expect(whole.path == notSealedName && whole.key == nil)
        let short = "attachments/a.leafpic#key=AAAA"
        #expect(SealedPicture.parts(of: short).key == nil)
    }

    @Test func aSealedFileHoldsNoPlainBytes() throws {
        let file = try SealedPicture.seal(png, named: "secret-name.png", with: SealedPicture.newKey())
        #expect(file.range(of: png.prefix(16)) == nil)
        #expect(file.range(of: Data("secret-name".utf8)) == nil)
    }

    @Test func aSealedNameIsRandomAndClaimed() throws {
        let folder = try TemporaryFolder()
        let first = try Attachments.reserveSealed(in: folder.notes)
        let second = try Attachments.reserveSealed(in: folder.notes)
        for path in [first.relativePath, second.relativePath] {
            #expect(path.range(of: #"^attachments/[A-Za-z0-9]{10}\.leafpic$"#, options: .regularExpression) != nil)
        }
        #expect(first.relativePath != second.relativePath)
        #expect(FileManager.default.fileExists(atPath: first.url.path))
        #expect(FileManager.default.fileExists(atPath: second.url.path))
    }

    /// A picture pasted into an encrypted note: no plain byte reaches `attachments`, and Remove Encryption gives it
    /// back under the name a plain paste would have had, a screenshot's included.
    @Test func aPastedPictureIsWrittenSealedAndComesBackUnderItsName() throws {
        let folder = try TemporaryFolder()
        var body = ""
        for preferred in ["photo", ""] {
            let reserved = try Attachments.reserveSealed(in: folder.notes)
            let key = SealedPicture.newKey()
            try Attachments.writeSealed(
                png, preferredName: preferred, untitledPrefix: "Image", fileExtension: "png", with: key,
                to: reserved.url)
            #expect(try Data(contentsOf: reserved.url).range(of: png.prefix(16)) == nil)
            body += "![](\(Attachments.linkPath(SealedPicture.link(to: reserved.relativePath, key: key))))\n"
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: Attachments.folder(in: folder.notes).path)
        #expect(names.count == 2 && names.allSatisfy { $0.hasSuffix(".leafpic") }, "\(names)")
        let unsealed = try PictureSealing.unsealLinks(in: body, notesFolder: folder.notes)
        let back = unsealed.written.map(\.lastPathComponent)
        #expect(back.count == 2 && back.contains("photo.png"), "\(back)")
        #expect(back.contains { $0.hasPrefix("Image ") && $0.hasSuffix(".png") }, "\(back)")
        for url in unsealed.written { #expect(try Data(contentsOf: url) == png) }
    }

    @Test func linkPathEncodesAsTheEditorDid() {
        #expect(Attachments.linkPath("attachments/a (1).png") == "attachments/a%20%281%29.png")
        #expect(Attachments.linkPath("attachments/photo#1.png") == "attachments/photo%231.png")
        let link = SealedPicture.link(to: "attachments/abc.leafpic", key: SealedPicture.newKey())
        #expect(Attachments.linkPath(link) == link)
    }
}
