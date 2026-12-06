// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation
import Testing

@testable import LeafCore

@Suite struct NoteCipherTests {
    /// Few rounds, so the suite stays quick; the real count is tested once.
    let lock = NoteCipher.newLock(password: "correct horse", rounds: 1_000)
    /// Stands in for this Mac's Secure Enclave key: the package tests cannot use the enclave.
    let mac = P256.KeyAgreement.PrivateKey()

    var recipient: EnclaveRecipient {
        get throws {
            try EnclaveRecipient(
                macID: Data(repeating: 7, count: 16), publicKey: mac.publicKey, keyBlob: Data("blob".utf8))
        }
    }

    /// What the app does with the enclave key: its agreement with the opening's ephemeral key.
    static func agreeing(with key: P256.KeyAgreement.PrivateKey) -> (EnclaveOpening) throws -> SharedSecret {
        { opening in try key.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: opening.ephemeral)) }
    }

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

    /// A Touch ID opening the reader would skip is never written: a note sealed for it alone would show a lock with no
    /// way in (ADR-0019).
    @Test func anEnclaveKeyTheReaderWouldSkipIsRefusedBeforeAnythingIsSealed() throws {
        #expect(throws: NoteCipherError.unusableEnclaveKey) {
            try EnclaveRecipient(macID: Data(count: 16), publicKey: mac.publicKey, keyBlob: Data(count: 1_025))
        }
        #expect(throws: NoteCipherError.unusableEnclaveKey) {
            try EnclaveRecipient(macID: Data(count: 15), publicKey: mac.publicKey, keyBlob: Data("blob".utf8))
        }
        let largest = try EnclaveRecipient(
            macID: Data(count: 16), publicKey: mac.publicKey, keyBlob: Data(count: 1_024))
        let sealed = try NoteCipher.seal("secret", with: NoteCipher.newLock(password: nil, enclaves: [largest]))
        #expect(
            NoteCipher.enclaveOpenings(of: sealed).first?.keyBlob.count == 1_024, "the largest blob still reads back")
    }

    @Test func theBodyIsOneArmoredBlock() throws {
        let sealed = try NoteCipher.seal("secret", with: lock)
        let lines = sealed.split(separator: "\n")
        #expect(lines.first == "-----BEGIN LEAF ENCRYPTED NOTE-----")
        #expect(lines.last == "-----END LEAF ENCRYPTED NOTE-----")
        #expect(lines.dropFirst().dropLast().allSatisfy { $0.count <= 64 })
        #expect(sealed.hasSuffix("\n"))
        #expect(!NoteCipher.isDamaged(sealed))
        #expect(!NoteCipher.isDamaged("secret"), "plain text is not sealed at all")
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
        var blob = try #require(NoteCipher.blob(of: sealed))
        blob[blob.count - 1] ^= 1
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.open(NoteCipher.armor(blob), with: lock) }
        var opening = try #require(NoteCipher.blob(of: sealed))
        opening[10] ^= 1  // inside the password opening's salt
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.open(NoteCipher.armor(opening), with: lock) }
        #expect(throws: NoteCipherError.cannotOpen) {
            try NoteCipher.lock(opening: NoteCipher.armor(opening), password: "correct horse")
        }
    }

    @Test func thePasswordIsTheSameInAnyUnicodeForm() throws {
        let decomposed = NoteCipher.newLock(password: "cafe\u{301}", rounds: 1_000)
        let sealed = try NoteCipher.seal("text", with: decomposed)
        #expect(try NoteCipher.open(sealed, with: NoteCipher.lock(opening: sealed, password: "caf\u{E9}")) == "text")
    }

    @Test func theRealRoundCountIsWrittenAndRead() throws {
        let real = NoteCipher.newLock(password: "pw")
        let sealed = try NoteCipher.seal("text", with: real)
        guard case .password(let rounds, _, _)? = NoteCipher.block(of: sealed)?.openings.first else {
            Issue.record("no password opening")
            return
        }
        #expect(rounds == 600_000)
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

    /// A block sealed by the code of ADR-0018 (commit 0e3a09e), kept as it was written: the version 1 tests above seal
    /// with today's `version1Lock`, which would share a mistake with the reader.
    @Test func aVersion1BlockFromTheFirstEncryptedNotesStillOpens() throws {
        let sealed = """
            -----BEGIN LEAF ENCRYPTED NOTE-----
            AQAAA+gfP8wWbRrfMyU1uoxx/BSkI57zqSWph/CYC/ksK2u97rk2hwEYebYjda3o
            dauk9XwBzDJDLq5KjWfzdFJvDIaOqbZlWcU=
            -----END LEAF ENCRYPTED NOTE-----

            """
        #expect(NoteCipher.version(of: sealed) == 1)
        #expect(NoteCipher.hasPassword(sealed))
        #expect(!NoteCipher.isDamaged(sealed))
        let lock = try NoteCipher.lock(opening: sealed, password: "correct horse")
        #expect(try NoteCipher.open(sealed, with: lock) == "# Diary\nsecret words 🍃")
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: sealed, password: "wrong") }
    }

    /// A damaged or hostile file must not keep Leaf deriving a key for hours.
    @Test func anAbsurdRoundCountIsNotSealed() throws {
        let version1 = NoteCipher.version1Lock(password: "correct horse", rounds: 1_000)
        var blob = try #require(NoteCipher.blob(of: try NoteCipher.seal("x", with: version1)))
        blob.replaceSubrange(1..<5, with: [0xFF, 0xFF, 0xFF, 0xFF])
        #expect(!NoteCipher.isSealed(NoteCipher.armor(blob)))
    }

    // MARK: Ways of opening (version 2)

    @Test func theEnclaveOpensANoteSealedForIt() throws {
        let sealed = try NoteCipher.seal("secret", with: NoteCipher.newLock(password: nil, enclaves: [try recipient]))
        let opened = try NoteCipher.lock(opening: sealed, on: nil) { opening in
            #expect(opening.keyBlob == Data("blob".utf8))
            #expect(opening.macID == Data(repeating: 7, count: 16))
            return try Self.agreeing(with: mac)(opening)
        }
        #expect(try NoteCipher.open(sealed, with: opened) == "secret")
        #expect(!NoteCipher.hasPassword(sealed))
        #expect(!opened.hasPassword)
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: sealed, password: "") }
        #expect(throws: NoteCipherError.cannotOpen) {
            try NoteCipher.lock(opening: sealed, on: nil, agreeing: Self.agreeing(with: P256.KeyAgreement.PrivateKey()))
        }
    }

    @Test func eitherWayOpensANoteSealedForBoth() throws {
        let both = NoteCipher.newLock(password: "pw", enclaves: [try recipient], rounds: 1_000)
        let sealed = try NoteCipher.seal("secret", with: both)
        #expect(try NoteCipher.lock(opening: sealed, password: "pw") == both)
        #expect(try NoteCipher.lock(opening: sealed, on: nil, agreeing: Self.agreeing(with: mac)) == both)
        #expect(NoteCipher.hasPassword(sealed) && both.hasPassword)
        #expect(NoteCipher.enclaveOpenings(of: sealed).map(\.macID) == [Data(repeating: 7, count: 16)])
        #expect(NoteCipher.version(of: sealed) == 2)
    }

    /// A block with Touch ID openings of several Macs (another Mac's first) opens through this Mac's, wherever it is:
    /// the reader looked at the first only, so the lock said the note opens elsewhere, and Touch ID failed on it.
    @Test func thisMacsTouchIDOpeningOpensWhereverItIsInTheBlock() throws {
        let otherMac = Data(repeating: 9, count: 16)
        let elsewhere = try EnclaveRecipient(
            macID: otherMac, publicKey: P256.KeyAgreement.PrivateKey().publicKey, keyBlob: Data("other".utf8))
        let key = SymmetricKey(size: .bits256)
        // Each header is the version, one opening and the opening itself: joined, they make one block of two.
        let first = NoteCipher.lock(with: key, password: nil, enclaves: [elsewhere], rounds: 1_000).header.dropFirst(2)
        let second = NoteCipher.lock(with: key, password: nil, enclaves: [try recipient], rounds: 1_000).header
            .dropFirst(
                2)
        let sealed = try NoteCipher.seal("secret", with: NoteLock(key: key, header: Data([2, 2]) + first + second))

        #expect(NoteCipher.enclaveOpenings(of: sealed).map(\.macID) == [otherMac, Data(repeating: 7, count: 16)])
        // This Mac's enclave fails on another Mac's key, which ended the search: that opening is never handed to it.
        let opened = try NoteCipher.lock(opening: sealed, on: Data(repeating: 7, count: 16)) { opening in
            guard opening.macID != otherMac else { throw CocoaError(.featureUnsupported) }
            return try Self.agreeing(with: mac)(opening)
        }
        #expect(try NoteCipher.open(sealed, with: opened) == "secret")
        #expect(NoteCipher.opensWithTouchID(sealed, on: Data(repeating: 7, count: 16)))
        #expect(NoteCipher.opensWithTouchID(sealed, on: nil), "this Mac unknown: every opening is tried")
        let onlyElsewhere = try NoteCipher.seal(
            "secret", with: NoteCipher.newLock(password: nil, enclaves: [elsewhere], rounds: 1_000))
        #expect(!NoteCipher.opensWithTouchID(onlyElsewhere, on: Data(repeating: 7, count: 16)))
        #expect(NoteCipher.opensWithTouchID(onlyElsewhere, on: nil))
    }

    /// Change Password seals the new note key for every Mac's Touch ID opening: it kept the last one only, so a note
    /// sealed for this Mac and then another lost this Mac's (review of items 15-27).
    @Test func changingThePasswordKeepsEveryMacsTouchID() throws {
        let otherKey = P256.KeyAgreement.PrivateKey()
        let otherMac = Data(repeating: 9, count: 16)
        let other = try EnclaveRecipient(macID: otherMac, publicKey: otherKey.publicKey, keyBlob: Data("other".utf8))
        let both = NoteCipher.newLock(password: "old", enclaves: [try recipient, other], rounds: 1_000)
        let after = try NoteCipher.seal(
            "after", with: try NoteCipher.changingPassword(of: both, to: "new", rounds: 1_000))
        for (macID, key) in [(Data(repeating: 7, count: 16), mac), (otherMac, otherKey)] {
            let opened = try NoteCipher.lock(opening: after, on: macID, agreeing: Self.agreeing(with: key))
            #expect(try NoteCipher.open(after, with: opened) == "after")
        }
        #expect(try NoteCipher.open(after, with: NoteCipher.lock(opening: after, password: "new")) == "after")
    }

    /// A cancelled Touch ID comes back as it is, so the lock changes nothing: it is not taken for a key that fails.
    @Test func whatTheEnclaveThrowsIsThrownAsItIs() throws {
        let sealed = try NoteCipher.seal("secret", with: NoteCipher.newLock(password: nil, enclaves: [try recipient]))
        #expect(throws: CocoaError(.userCancelled)) {
            try NoteCipher.lock(opening: sealed, on: nil) { _ in throw CocoaError(.userCancelled) }
        }
    }

    /// The right key over a body changed after sealing (a byte a sync flipped): the note key opens, the body does not.
    /// The lock says the note is damaged, never that the password is wrong (review of items 15-27).
    @Test func theRightKeyOverADamagedBodySaysDamaged() throws {
        let both = NoteCipher.newLock(password: "correct horse", enclaves: [try recipient], rounds: 1_000)
        var blob = try #require(NoteCipher.blob(of: NoteCipher.seal("secret", with: both)))
        blob[blob.count - 1] ^= 1  // in the body's tag
        let damaged = NoteCipher.armor(blob)
        #expect(throws: NoteCipherError.damaged) { try NoteCipher.lock(opening: damaged, password: "correct horse") }
        #expect(throws: NoteCipherError.damaged) {
            try NoteCipher.lock(opening: damaged, on: nil, agreeing: Self.agreeing(with: mac))
        }
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: damaged, password: "wrong") }
    }

    @Test func changingThePasswordLocksOutTheOldOneAndKeepsTheEnclave() throws {
        let both = NoteCipher.newLock(password: "old", enclaves: [try recipient], rounds: 1_000)
        let before = try NoteCipher.seal("before", with: both)
        let changed = try NoteCipher.changingPassword(of: both, to: "new", rounds: 1_000)
        let after = try NoteCipher.seal("after", with: changed)
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: after, password: "old") }
        #expect(try NoteCipher.open(after, with: NoteCipher.lock(opening: after, password: "new")) == "after")
        let throughTheEnclave = try NoteCipher.lock(opening: after, on: nil, agreeing: Self.agreeing(with: mac))
        #expect(try NoteCipher.open(after, with: throughTheEnclave) == "after")
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.open(before, with: changed) }
    }

    @Test func aVersion1BlockStillOpensAndStaysVersion1() throws {
        let version1 = NoteCipher.version1Lock(password: "pw", rounds: 1_000)
        let sealed = try NoteCipher.seal("old", with: version1)
        #expect(NoteCipher.version(of: sealed) == 1)
        let opened = try NoteCipher.lock(opening: sealed, password: "pw")
        #expect(opened == version1)
        #expect(NoteCipher.version(of: try NoteCipher.seal("again", with: opened)) == 1)
        #expect(NoteCipher.enclaveOpenings(of: sealed).isEmpty)
        #expect(NoteCipher.hasPassword(sealed) && opened.hasPassword)
    }

    @Test func changingAVersion1PasswordMakesVersion2() throws {
        let version1 = NoteCipher.version1Lock(password: "pw", rounds: 1_000)
        let changed = try NoteCipher.changingPassword(of: version1, to: "new", rounds: 1_000)
        let sealed = try NoteCipher.seal("text", with: changed)
        #expect(NoteCipher.version(of: sealed) == 2)
        #expect(try NoteCipher.open(sealed, with: NoteCipher.lock(opening: sealed, password: "new")) == "text")
    }

    @Test func aBlockOfANewerVersionIsSealedButNeverOpens() {
        let newer = NoteCipher.armor(Data([3]) + Data(repeating: 0, count: 80))
        #expect(NoteCipher.isSealed(newer))
        #expect(NoteCipher.version(of: newer) == 3)
        #expect(!NoteCipher.hasPassword(newer))
        #expect(NoteCipher.enclaveOpenings(of: newer).isEmpty)
        #expect(!NoteCipher.isDamaged(newer), "of a newer Leaf, not damaged")
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: newer, password: "pw") }
    }

    static func passwordOpening(rounds: UInt32) -> Data {
        var opening = Data([1, 0, 4 + 16 + 60])
        withUnsafeBytes(of: rounds.bigEndian) { opening.append(contentsOf: $0) }
        return opening + Data(repeating: 0, count: 16 + 60)
    }

    static let box = Data(repeating: 0, count: 12 + 5 + 16)

    static let damagedBlocks: [Data] = {
        let fiveOpenings: Data = (0..<5).reduce(Data()) { all, _ in all + passwordOpening(rounds: 1_000) }
        let noOpening: Data = Data([2, 0]) + box
        let moreThanFour: Data = Data([2, 5]) + fiveOpenings + box
        let lengthPastTheEnd: Data = Data([2, 1, 1, 0xFF, 0xFF]) + box
        let absurdRounds: Data = Data([2, 1]) + passwordOpening(rounds: 0xFFFF_FFFF) + box
        let cutAfterOpenings: Data = Data([2, 1]) + passwordOpening(rounds: 1_000)
        return [noOpening, moreThanFour, lengthPastTheEnd, absurdRounds, cutAfterOpenings]
    }()

    /// A damaged or hostile block stays locked: it never crashes, and never derives a key for minutes. The lock says
    /// it is damaged: it has no way to open to offer.
    @Test(arguments: damagedBlocks)
    func aDamagedVersion2BlockStaysSealedAndNeverOpens(_ blob: Data) {
        let body = NoteCipher.armor(blob)
        #expect(NoteCipher.isSealed(body))
        #expect(NoteCipher.isDamaged(body))
        #expect(throws: NoteCipherError.cannotOpen) { try NoteCipher.lock(opening: body, password: "pw") }
        #expect(throws: NoteCipherError.cannotOpen) {
            try NoteCipher.lock(opening: body, on: nil, agreeing: Self.agreeing(with: P256.KeyAgreement.PrivateKey()))
        }
    }
}
