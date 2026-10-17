// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteCipherTests {
    /// Few rounds, so the suite stays quick; the real count is tested once.
    let lock = NoteCipher.newLock(password: "correct horse", rounds: 1_000)

    @Test(arguments: [
        "", "# Title\nline", "emoji 🍃 and Кириллица\r\nCRLF\r\n", String(repeating: "long ", count: 5_000),
    ])
    func sealedTextOpensAsItWas(_ text: String) throws {
        let sealed = try NoteCipher.seal(text, with: lock)
        #expect(NoteCipher.isSealed(sealed))
        #expect(!sealed.contains("Title") && !sealed.contains("emoji"))
        #expect(try NoteCipher.open(sealed, with: lock) == text)
        #expect(try NoteCipher.open(sealed, with: NoteCipher.lock(opening: sealed, password: "correct horse")) == text)
    }

    @Test func theBodyIsOneArmoredBlock() throws {
        let sealed = try NoteCipher.seal("secret", with: lock)
        let lines = sealed.split(separator: "\n")
        #expect(lines.first == "-----BEGIN LEAF ENCRYPTED NOTE-----")
        #expect(lines.last == "-----END LEAF ENCRYPTED NOTE-----")
        #expect(lines.dropFirst().dropLast().allSatisfy { $0.count <= 64 })
        #expect(sealed.hasSuffix("\n"))
    }

    @Test func eachSealDrawsANewNonceWithTheSameKey() throws {
        let first = try NoteCipher.seal("same", with: lock)
        let second = try NoteCipher.seal("same", with: lock)
        #expect(first != second)
        #expect(try NoteCipher.open(second, with: NoteCipher.lock(opening: first, password: "correct horse")) == "same")
    }

    @Test func aWrongPasswordOrAChangedByteDoesNotOpen() throws {
        let sealed = try NoteCipher.seal("secret", with: lock)
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: sealed, password: "wrong") }
        #expect(throws: NoteCipherError.cannotOpen) {
            try NoteCipher.open(sealed, with: NoteCipher.newLock(password: "correct horse", rounds: 1_000))
        }
        var blob = NoteCipher.blob(of: sealed)!
        blob[blob.count - 1] ^= 1
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.open(NoteCipher.armor(blob), with: lock) }
    }

    @Test func thePasswordIsTheSameInAnyUnicodeForm() throws {
        let decomposed = NoteCipher.newLock(password: "cafe\u{301}", rounds: 1_000)
        let sealed = try NoteCipher.seal("text", with: decomposed)
        #expect(try NoteCipher.open(sealed, with: NoteCipher.lock(opening: sealed, password: "caf\u{E9}")) == "text")
    }

    @Test func theRealRoundCountIsWrittenAndRead() throws {
        let real = NoteCipher.newLock(password: "pw")
        #expect(real.rounds == 600_000)
        let sealed = try NoteCipher.seal("text", with: real)
        #expect(try NoteCipher.lock(opening: sealed, password: "pw") == real)
    }

    @Test(arguments: [
        "plain text",
        "-----BEGIN LEAF ENCRYPTED NOTE-----\nnot base64!\n-----END LEAF ENCRYPTED NOTE-----\n",
        "-----BEGIN LEAF ENCRYPTED NOTE-----\n-----END LEAF ENCRYPTED NOTE-----\n",
    ])
    func textThatIsNotABlockIsNotSealed(_ body: String) {
        #expect(!NoteCipher.isSealed(body))
        #expect(throws: NoteCipherError.notSealed) { try NoteCipher.open(body, with: lock) }
    }

    @Test func aBlockInsideOtherTextIsNotSealed() throws {
        let sealed = try NoteCipher.seal("secret", with: lock)
        #expect(!NoteCipher.isSealed("# Notes\n" + sealed))
        #expect(!NoteCipher.isSealed(sealed + "more"))
        #expect(NoteCipher.isSealed("\n  " + sealed + "\n\n"), "space around it is no text")
        #expect(NoteCipher.isSealed(sealed.replacingOccurrences(of: "\n", with: "\r\n")), "CRLF from another app")
    }

    /// A damaged or hostile file must not keep Leaf deriving a key for hours.
    @Test func anAbsurdRoundCountIsNotSealed() throws {
        var blob = NoteCipher.blob(of: try NoteCipher.seal("x", with: lock))!
        blob.replaceSubrange(1..<5, with: [0xFF, 0xFF, 0xFF, 0xFF])
        #expect(!NoteCipher.isSealed(NoteCipher.armor(blob)))
    }
}
