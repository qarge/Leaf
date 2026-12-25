// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CommonCrypto
import CryptoKit
import Foundation

/// The key of an encrypted note and the header its block is written with. An unlocked note carries it, so every save
/// seals the text again under the same header; it lives in memory only (ADR-0018, ADR-0019, ADR-0020).
public struct NoteLock: Sendable, Equatable {
    let key: SymmetricKey
    /// Every byte of the block before the nonce: written as it is by `seal`, and authenticated with the sealed text.
    let header: Data

    /// The note opens with a password: it has a password opening, or is a version 1 note, which is one password.
    public var hasPassword: Bool {
        NoteCipher.parse(header + Data(count: NoteCipher.boxOverhead))?.hasPassword ?? false
    }

    /// The header's version byte.
    public var version: UInt8 { header.first ?? 0 }

    /// The same key and openings written as version 3, which seals the whole note; nil for version 1, which has no
    /// note key to carry over (whole-note encryption design, 2026-12-06).
    public var sealingWhole: NoteLock? {
        switch version {
        case 3: self
        case 2: NoteLock(key: key, header: Data([3]) + header.dropFirst())
        default: nil
        }
    }
}

/// This Mac's Secure Enclave key, as a note encrypted for Touch ID names it: sealing needs only its public half.
public struct EnclaveRecipient: Sendable {
    let macID: Data
    let publicKey: P256.KeyAgreement.PublicKey
    let keyBlob: Data

    /// Refuses a key the block's reader would skip (`NoteCipherError.unusableEnclaveKey`), so no note is sealed for it.
    /// - Parameters:
    ///   - macID: 16 bytes naming this Mac, so a lock can tell without a touch whether this Mac opens it.
    ///   - publicKey: The enclave key's public half.
    ///   - keyBlob: The enclave key's `dataRepresentation`, which only this Mac's enclave can use; 1…1,024 bytes.
    public init(macID: Data, publicKey: P256.KeyAgreement.PublicKey, keyBlob: Data) throws {
        guard macID.count == 16, NoteCipher.keyBlobLimit.contains(keyBlob.count) else {
            throw NoteCipherError.unusableEnclaveKey
        }
        self.macID = macID
        self.publicKey = publicKey
        self.keyBlob = keyBlob
    }
}

/// A note's Touch ID opening: its note key sealed for a Secure Enclave key, through an ephemeral key's agreement.
public struct EnclaveOpening: Sendable, Equatable {
    /// The Mac the opening was made on.
    public let macID: Data
    /// The enclave key's `dataRepresentation`.
    public let keyBlob: Data
    /// The ephemeral public key, raw: its agreement with the enclave key opens `sealedKey`.
    public let ephemeral: Data
    let publicKey: Data
    let sealedKey: Data
}

/// What an encrypted note's block cannot do.
public enum NoteCipherError: Error, Equatable, Sendable {
    /// The text is not one sealed block.
    case notSealed
    /// A key that opens the block's note key, over a sealed text that does not open: changed after it was sealed.
    case damaged
    /// A wrong password, another note's key, another Mac's enclave, a block that was changed, or one of a newer Leaf.
    case cannotOpen
    /// An enclave key the block's reader would skip (a blob over 1,024 bytes, an identifier not of 16 bytes): a note
    /// sealed for it alone could never open.
    case unusableEnclaveKey
}

/// Seals a note's text into one armored block and opens it again. Version 3 (ADR-0020) is what is written now:
/// version 2's layout, whose sealed text is the whole document, the person's own frontmatter lines and then the body.
/// Version 2 (ADR-0019): a random note key seals the body with AES-256-GCM, and the header carries that key sealed once
/// per way of opening, for a password (PBKDF2-HMAC-SHA256) and for this Mac's Secure Enclave (an ECDH agreement through
/// HKDF). Version 1 (ADR-0018), still opened: a key derived from the password seals the body. In every version the
/// whole header is authenticated with the text.
public enum NoteCipher {
    /// The PBKDF2 rounds of a new password opening.
    public static let defaultRounds: UInt32 = 600_000
    /// More rounds than a damaged or hostile file could ask for without keeping Leaf busy for minutes.
    static let roundsLimit: ClosedRange<UInt32> = 1...10_000_000
    /// The block versions this Leaf opens; a block of another version is a newer Leaf's, and stays locked.
    public static let knownVersions: ClosedRange<UInt8> = 1...3
    static let begin = "-----BEGIN LEAF ENCRYPTED NOTE-----"
    static let end = "-----END LEAF ENCRYPTED NOTE-----"
    /// A version 1 header: version, rounds and salt.
    static let version1HeaderLength = 1 + 4 + 16
    /// A nonce and a tag.
    static let boxOverhead = 12 + 16
    static let openingsLimit: ClosedRange<UInt8> = 1...4
    /// A note key sealed with AES-GCM: nonce, 32 bytes, tag.
    static let sealedKeyLength = 12 + 32 + 16
    static let passwordOpeningLength = 4 + 16 + sealedKeyLength
    /// The fixed part of an enclave opening; its key blob follows, 1…1024 bytes.
    static let enclaveOpeningLength = 16 + 64 + 64 + sealedKeyLength
    static let keyBlobLimit = 1...1024
    /// The frontmatter key of the password's hint, one of Leaf's own.
    public static let hintKey = "password-hint"

    enum Kind: UInt8 {
        case password = 1
        case enclave = 2
    }

    enum Opening: Equatable {
        case password(rounds: UInt32, salt: Data, sealedKey: Data)
        case enclave(EnclaveOpening)
    }

    /// A block taken apart: what `seal` wrote before the nonce, the openings it holds, and the sealed text.
    struct Block {
        let version: UInt8
        let header: Data
        let openings: [Opening]
        let box: Data

        var hasPassword: Bool {
            openings.contains { if case .password = $0 { true } else { false } }
        }
    }

    // MARK: Reading a body

    /// Whether `body` is a sealed note body, a block and nothing but space around it. A block of a version this Leaf
    /// does not know is sealed too: it stays locked, never read as text.
    public static func isSealed(_ body: String) -> Bool { blob(of: body) != nil }

    /// The block's version, or nil when `body` is not sealed.
    public static func version(of body: String) -> UInt8? { blob(of: body)?.first }

    /// Whether a password opens the sealed `body`.
    public static func hasPassword(_ body: String) -> Bool { block(of: body)?.hasPassword ?? false }

    /// Whether the sealed `body` is of a version this Leaf reads but nothing in it can open it: damaged.
    public static func isDamaged(_ body: String) -> Bool {
        guard let blob = blob(of: body), let version = blob.first, knownVersions.contains(version) else { return false }
        return parse(blob)?.openings.isEmpty ?? true
    }

    /// The sealed `body`'s Touch ID openings, one for each Mac it opens on with Touch ID.
    public static func enclaveOpenings(of body: String) -> [EnclaveOpening] {
        block(of: body)?.openings.compactMap { if case .enclave(let opening) = $0 { opening } else { nil } } ?? []
    }

    /// Whether the sealed `body` has a Touch ID opening for `thisMac`, read without a touch. Any opening counts when
    /// this Mac's identifier is unknown (nil), so a note is never refused on a guess.
    public static func opensWithTouchID(_ body: String, on thisMac: Data?) -> Bool {
        enclaveOpenings(of: body).contains { isFor(thisMac, $0) }
    }

    private static func isFor(_ thisMac: Data?, _ opening: EnclaveOpening) -> Bool {
        thisMac == nil || opening.macID == thisMac
    }

    // MARK: Locks

    /// A lock for a note encrypted now, written as version 3: a new note key, sealed for `password` and for `enclaves`,
    /// whichever are given (at least one). A password is derived slowly on purpose: call it off the main thread.
    public static func newLock(
        password: String?, enclaves: [EnclaveRecipient] = [], rounds: UInt32 = defaultRounds
    ) -> NoteLock {
        lock(with: SymmetricKey(size: .bits256), password: password, enclaves: enclaves, rounds: rounds)
    }

    /// The lock that opens `body` with `password`, checked by opening it. Slow like `newLock`. Throws `damaged` when
    /// the password opens the note key but the body does not open.
    public static func lock(opening body: String, password: String) throws -> NoteLock {
        let block = try parsedBlock(of: body)
        var hasOpenedKey = false
        for case .password(let rounds, let salt, let sealedKey) in block.openings {
            let derived = derive(password, salt: salt, rounds: rounds)
            // Version 1 has no note key: the derived key seals the body itself, so a wrong one cannot be told apart.
            // A password that does not open this opening may open the next.
            guard let key = block.version == 1 ? derived : try? openKey(sealedKey, with: derived, kind: .password)
            else { continue }
            if let lock = checked(NoteLock(key: key, header: block.header), opening: block) { return lock }
            hasOpenedKey = block.version != 1
        }
        throw hasOpenedKey ? NoteCipherError.damaged : NoteCipherError.cannotOpen
    }

    /// The lock that opens `body` through its Touch ID opening for `thisMac` (any, when nil): `agreeing` gives the
    /// enclave key's agreement with the opening's ephemeral key (it asks for Touch ID in the app; tests use a software
    /// key). Another Mac's opening is never handed to it: this Mac's enclave fails on that key, which would end the
    /// search. What `agreeing` throws (a cancelled Touch ID) is thrown as it is; `damaged` as for a password.
    public static func lock(
        opening body: String, on thisMac: Data?, agreeing: (EnclaveOpening) throws -> SharedSecret
    ) throws -> NoteLock {
        let block = try parsedBlock(of: body)
        var hasOpenedKey = false
        for case .enclave(let opening) in block.openings where isFor(thisMac, opening) {
            let secret = try agreeing(opening)  // outside `try?`: a cancel is thrown, not taken for a failing key
            // An opening this enclave does not open is passed over: the next may be its own.
            guard let key = try? openKey(opening.sealedKey, with: enclaveKey(secret), kind: .enclave) else { continue }
            if let lock = checked(NoteLock(key: key, header: block.header), opening: block) { return lock }
            hasOpenedKey = true
        }
        throw hasOpenedKey ? NoteCipherError.damaged : NoteCipherError.cannotOpen
    }

    /// The lock for a new password: a new note key, so the old password opens only blocks sealed before. Every Touch
    /// ID opening `lock` has is sealed again for its own enclave key without a touch. A lock with a password has room
    /// for them all: four openings at most, one of them the password.
    public static func changingPassword(of lock: NoteLock, to password: String, rounds: UInt32 = defaultRounds) throws
        -> NoteLock
    {
        guard let block = parse(lock.header + Data(count: boxOverhead)) else { throw NoteCipherError.cannotOpen }
        var enclaves: [EnclaveRecipient] = []
        for case .enclave(let opening) in block.openings {
            guard let publicKey = try? P256.KeyAgreement.PublicKey(rawRepresentation: opening.publicKey) else {
                throw NoteCipherError.cannotOpen
            }
            enclaves.append(try EnclaveRecipient(macID: opening.macID, publicKey: publicKey, keyBlob: opening.keyBlob))
        }
        return newLock(password: password, enclaves: enclaves, rounds: rounds)
    }

    /// A version 1 lock, as ADR-0018 made them: only the tests make one now, to check those notes still open.
    static func version1Lock(password: String, rounds: UInt32) -> NoteLock {
        let salt = randomBytes(16)
        var header = Data([1])
        header.append(bigEndian: rounds)
        return NoteLock(key: derive(password, salt: salt, rounds: rounds), header: header + salt)
    }

    // MARK: Sealing and opening

    /// The text sealed with the lock's key under its header; each call draws a new nonce.
    public static func seal(_ text: String, with lock: NoteLock) throws -> String {
        let box = try AES.GCM.seal(Data(text.utf8), using: lock.key, authenticating: lock.header)
        guard let combined = box.combined else {
            preconditionFailure("a default 12-byte nonce gives the combined form")
        }
        return armor(lock.header + combined)
    }

    /// The text sealed in `body`, opened with the lock's key.
    public static func open(_ body: String, with lock: NoteLock) throws -> String {
        let block = try parsedBlock(of: body)
        guard let box = try? AES.GCM.SealedBox(combined: block.box),  // too short
            // Another key, or changed.
            let plain = try? AES.GCM.open(box, using: lock.key, authenticating: block.header),
            let text = String(validating: plain, as: UTF8.self)
        else { throw NoteCipherError.cannotOpen }
        return text
    }

    static func armor(_ blob: Data) -> String {
        let lines = blob.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "\(begin)\n\(lines)\n\(end)\n"
    }

    /// The block's bytes, when `body` is one block: version 1 with a sane round count, or any other version.
    static func blob(of body: String) -> Data? {
        // Most bodies are plain: the first characters tell, before any line is split.
        guard body.drop(while: \.isWhitespace).hasPrefix(begin) else { return nil }
        let lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 3, lines.first == begin, lines.last == end,
            let blob = Data(base64Encoded: lines.dropFirst().dropLast().joined()), let version = blob.first
        else { return nil }
        guard version == 1 else { return blob }
        guard blob.count >= version1HeaderLength + boxOverhead,
            roundsLimit.contains(blob.bigEndianUInt32(at: 1))
        else { return nil }
        return blob
    }

    static func block(of body: String) -> Block? { blob(of: body).flatMap(parse) }

    /// The block taken apart, or nil when it is damaged or of a version this Leaf does not know.
    static func parse(_ blob: Data) -> Block? {
        let blob = Data(blob)  // indices from zero
        switch blob.first {
        case 1:
            guard blob.count >= version1HeaderLength + boxOverhead else { return nil }
            let opening = Opening.password(
                rounds: blob.bigEndianUInt32(at: 1), salt: blob.subdata(in: 5..<version1HeaderLength), sealedKey: Data()
            )
            return Block(
                version: 1, header: blob.prefix(version1HeaderLength), openings: [opening],
                box: blob.subdata(in: version1HeaderLength..<blob.count))
        case 2, 3:
            guard blob.count >= 2, openingsLimit.contains(blob[1]) else { return nil }
            var index = 2
            var openings: [Opening] = []
            for _ in 0..<blob[1] {
                guard index + 3 <= blob.count else { return nil }
                let length = Int(blob[index + 1]) << 8 | Int(blob[index + 2])
                guard index + 3 + length <= blob.count else { return nil }
                let payload = blob.subdata(in: (index + 3)..<(index + 3 + length))
                if let opening = Self.opening(kind: blob[index], payload) { openings.append(opening) }
                index += 3 + length
            }
            guard blob.count - index >= boxOverhead else { return nil }
            return Block(
                version: blob[0], header: blob.prefix(index), openings: openings,
                box: blob.subdata(in: index..<blob.count))
        default:
            return nil
        }
    }

    /// An opening of a known kind and a sane shape; nil for any other, which the block's other openings may stand for.
    private static func opening(kind: UInt8, _ payload: Data) -> Opening? {
        switch Kind(rawValue: kind) {
        case .password:
            let rounds = payload.count == passwordOpeningLength ? payload.bigEndianUInt32(at: 0) : 0
            guard roundsLimit.contains(rounds) else { return nil }
            return .password(rounds: rounds, salt: payload.subdata(in: 4..<20), sealedKey: payload.subdata(in: 20..<80))
        case .enclave:
            guard keyBlobLimit.contains(payload.count - enclaveOpeningLength) else { return nil }
            return .enclave(
                EnclaveOpening(
                    macID: payload.subdata(in: 0..<16),
                    keyBlob: payload.subdata(in: enclaveOpeningLength..<payload.count),
                    ephemeral: payload.subdata(in: 80..<144), publicKey: payload.subdata(in: 16..<80),
                    sealedKey: payload.subdata(in: 144..<enclaveOpeningLength)))
        case nil:
            return nil
        }
    }

    private static func parsedBlock(of body: String) throws -> Block {
        guard let blob = blob(of: body) else { throw NoteCipherError.notSealed }
        guard let block = parse(blob) else { throw NoteCipherError.cannotOpen }
        return block
    }

    /// `lock` when it opens the block's body: a note key from a damaged opening does not.
    private static func checked(_ lock: NoteLock, opening block: Block) -> NoteLock? {
        guard let box = try? AES.GCM.SealedBox(combined: block.box),  // too short
            (try? AES.GCM.open(box, using: lock.key, authenticating: block.header)) != nil
        else { return nil }
        return lock
    }

    // MARK: Building a version 2 header

    static func lock(with key: SymmetricKey, password: String?, enclaves: [EnclaveRecipient], rounds: UInt32)
        -> NoteLock
    {
        precondition(password != nil || !enclaves.isEmpty, "a note is sealed for at least one way of opening it")
        precondition(
            (password == nil ? 0 : 1) + enclaves.count <= Int(openingsLimit.upperBound), "at most four openings")
        var openings: [(Kind, Data)] = []
        if let password {
            let salt = randomBytes(16)
            var payload = Data()
            payload.append(bigEndian: rounds)
            payload += salt + sealKey(key, with: derive(password, salt: salt, rounds: rounds), kind: .password)
            openings.append((.password, payload))
        }
        for enclave in enclaves {
            let ephemeral = P256.KeyAgreement.PrivateKey()
            guard let secret = try? ephemeral.sharedSecretFromKeyAgreement(with: enclave.publicKey) else {
                preconditionFailure("two valid P256 keys always agree")
            }
            let payload =
                enclave.macID + enclave.publicKey.rawRepresentation + ephemeral.publicKey.rawRepresentation
                + sealKey(key, with: enclaveKey(secret), kind: .enclave) + enclave.keyBlob
            openings.append((.enclave, payload))
        }
        var header = Data([3, UInt8(openings.count)])  // version 3 seals the whole note (design 2026-12-06)
        for (kind, payload) in openings {
            header.append(kind.rawValue)
            header.append(UInt8(payload.count >> 8))
            header.append(UInt8(payload.count & 0xFF))
            header += payload
        }
        return NoteLock(key: key, header: header)
    }

    private static func sealKey(_ key: SymmetricKey, with wrapping: SymmetricKey, kind: Kind) -> Data {
        let bytes = key.withUnsafeBytes { Data($0) }
        guard let box = try? AES.GCM.seal(bytes, using: wrapping, authenticating: Data([2, kind.rawValue])),
            let combined = box.combined
        else { preconditionFailure("AES-GCM seals 32 bytes under a 32-byte key with a default nonce") }
        return combined
    }

    private static func openKey(_ sealed: Data, with wrapping: SymmetricKey, kind: Kind) throws -> SymmetricKey {
        let box = try AES.GCM.SealedBox(combined: sealed)
        return SymmetricKey(data: try AES.GCM.open(box, using: wrapping, authenticating: Data([2, kind.rawValue])))
    }

    private static func enclaveKey(_ secret: SharedSecret) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data("Leaf note key".utf8), outputByteCount: 32)
    }

    private static func randomBytes(_ count: Int) -> Data {
        Data((0..<count).map { _ in UInt8.random(in: .min ... .max) })  // the system's secure generator
    }

    /// PBKDF2-HMAC-SHA256 of the password in NFC, so the same password typed on another keyboard gives the same key.
    private static func derive(_ password: String, salt: Data, rounds: UInt32) -> SymmetricKey {
        let password = Array(password.precomposedStringWithCanonicalMapping.utf8)
        var key = [UInt8](repeating: 0, count: 32)
        let status = password.withUnsafeBufferPointer { password in
            password.withMemoryRebound(to: CChar.self) { password in
                salt.withUnsafeBytes { salt in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2), password.baseAddress, password.count,
                        salt.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &key, key.count)
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 refused fixed, valid parameters")
        return SymmetricKey(data: key)
    }
}

extension Data {
    fileprivate func bigEndianUInt32(at offset: Int) -> UInt32 {
        self[(startIndex + offset)..<(startIndex + offset + 4)].reduce(0) { $0 << 8 | UInt32($1) }
    }

    fileprivate mutating func append(bigEndian value: UInt32) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }
}
