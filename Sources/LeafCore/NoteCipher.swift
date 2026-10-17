// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CommonCrypto
import CryptoKit
import Foundation

/// The key of an encrypted note, derived from its password and its salt. An unlocked note carries it, so every save
/// seals the body again; it lives in memory only (ADR-0018).
public struct NoteLock: Sendable, Equatable {
    let key: SymmetricKey
    let salt: Data
    public let rounds: UInt32
}

public enum NoteCipherError: Error, Equatable {
    /// The text is not one sealed block.
    case notSealed
    /// A wrong password, another note's key, or a block that was changed.
    case cannotOpen
}

/// Seals a note's body into one armored block and opens it again: AES-256-GCM under a key that PBKDF2-HMAC-SHA256
/// derives from the password (ADR-0018). The block holds version, rounds, salt, nonce, ciphertext and tag; the first
/// three are authenticated too.
public enum NoteCipher {
    public static let defaultRounds: UInt32 = 600_000
    /// More rounds than a damaged or hostile file could ask for without keeping Leaf busy for minutes.
    static let roundsLimit: ClosedRange<UInt32> = 1...10_000_000
    static let version: UInt8 = 1
    static let begin = "-----BEGIN LEAF ENCRYPTED NOTE-----"
    static let end = "-----END LEAF ENCRYPTED NOTE-----"
    /// Version, rounds and salt.
    static let headerLength = 1 + 4 + 16
    /// The frontmatter key of the password's hint, one of Leaf's own.
    public static let hintKey = "password-hint"

    /// Whether `body` is a sealed note body, a block and nothing but space around it.
    public static func isSealed(_ body: String) -> Bool { blob(of: body) != nil }

    /// A key for a note encrypted now, with a salt of its own. Derived slowly on purpose: call it off the main thread.
    public static func newLock(password: String, rounds: UInt32 = defaultRounds) -> NoteLock {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })  // the system's secure generator
        return NoteLock(key: derive(password, salt: salt, rounds: rounds), salt: salt, rounds: rounds)
    }

    /// The key that opens `body` with `password`, checked by opening it. Slow like `newLock`.
    public static func lock(opening body: String, password: String) throws -> NoteLock {
        guard let blob = blob(of: body) else { throw NoteCipherError.notSealed }
        let salt = blob.subdata(in: 5..<headerLength)
        let lock = NoteLock(
            key: derive(password, salt: salt, rounds: rounds(of: blob)), salt: salt, rounds: rounds(of: blob))
        _ = try open(body, with: lock)
        return lock
    }

    public static func seal(_ text: String, with lock: NoteLock) throws -> String {
        var header = Data([version])
        withUnsafeBytes(of: lock.rounds.bigEndian) { header.append(contentsOf: $0) }
        header.append(lock.salt)
        let box = try AES.GCM.seal(Data(text.utf8), using: lock.key, authenticating: header)
        return armor(header + box.combined!)  // a default 12-byte nonce always gives the combined form
    }

    public static func open(_ body: String, with lock: NoteLock) throws -> String {
        guard let blob = blob(of: body) else { throw NoteCipherError.notSealed }
        let header = blob.prefix(headerLength)
        guard let box = try? AES.GCM.SealedBox(combined: blob.dropFirst(headerLength)),
            let plain = try? AES.GCM.open(box, using: lock.key, authenticating: header),
            let text = String(validating: plain, as: UTF8.self)
        else { throw NoteCipherError.cannotOpen }
        return text
    }

    static func armor(_ blob: Data) -> String {
        let lines = blob.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "\(begin)\n\(lines)\n\(end)\n"
    }

    /// The block's bytes, when `body` is one block of this version with a sane round count.
    static func blob(of body: String) -> Data? {
        // Most bodies are plain: the first characters tell, before any line is split.
        guard body.drop(while: \.isWhitespace).hasPrefix(begin) else { return nil }
        let lines = body.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 3, lines.first == begin, lines.last == end,
            let blob = Data(base64Encoded: lines.dropFirst().dropLast().joined()),
            blob.count >= headerLength + 12 + 16, blob.first == version, roundsLimit.contains(rounds(of: blob))
        else { return nil }
        return blob
    }

    private static func rounds(of blob: Data) -> UInt32 {
        blob.subdata(in: 1..<5).reduce(0) { $0 << 8 | UInt32($1) }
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
