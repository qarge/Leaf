// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CryptoKit
import Foundation

/// This Mac's Secure Enclave key, as a note encrypted for Touch ID names it: sealing needs only its public half.
public struct EnclaveRecipient: Sendable {
    /// The bytes of a Mac's identifier.
    static let macIDLength = 16

    /// The bytes naming this Mac.
    let macID: Data
    /// The enclave key's public half.
    let publicKey: P256.KeyAgreement.PublicKey
    /// The enclave key's `dataRepresentation`, which only this Mac's enclave can use.
    let keyBlob: Data

    /// Refuses a key the block's reader would skip (`NoteCipherError.unusableEnclaveKey`), so no note is sealed for it.
    /// - Parameters:
    ///   - macID: 16 bytes naming this Mac, so a lock can tell without a touch whether this Mac opens it.
    ///   - publicKey: The enclave key's public half.
    ///   - keyBlob: The enclave key's `dataRepresentation`, which only this Mac's enclave can use; 1…1,024 bytes.
    public init(macID: Data, publicKey: P256.KeyAgreement.PublicKey, keyBlob: Data) throws {
        guard macID.count == Self.macIDLength, NoteCipher.keyBlobLimit.contains(keyBlob.count) else {
            throw NoteCipherError.unusableEnclaveKey
        }
        self.macID = macID
        self.publicKey = publicKey
        self.keyBlob = keyBlob
    }
}
