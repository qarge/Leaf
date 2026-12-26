// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// A note's Touch ID opening: its note key sealed for a Secure Enclave key, through an ephemeral key's agreement.
public struct EnclaveOpening: Sendable, Equatable {
    /// The Mac the opening was made on.
    public let macID: Data
    /// The enclave key's `dataRepresentation`.
    public let keyBlob: Data
    /// The ephemeral public key, raw: its agreement with the enclave key opens `sealedKey`.
    public let ephemeral: Data
    /// The enclave key's public half, raw.
    let publicKey: Data
    /// The note key, sealed.
    let sealedKey: Data
}
