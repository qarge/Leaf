// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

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
