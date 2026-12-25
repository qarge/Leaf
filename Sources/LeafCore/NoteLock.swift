// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation

/// The key of an encrypted note and the header its block is written with. An unlocked note carries it, so every save
/// seals the text again under the same header; it lives in memory only (ADR-0018, ADR-0019, ADR-0020).
public struct NoteLock: Sendable, Equatable {
    /// The key that seals the text: the note key, or a version 1 note's derived one.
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
