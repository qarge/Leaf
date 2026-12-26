// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// Why a note did not open, or its new password cannot be used.
enum LockError: Error, Sendable {
    /// The typed password does not open the note.
    case wrongPassword
    /// Touch ID gave the password an earlier Leaf kept, and it is not this version 1 note's.
    case keptDoesNotOpen
    /// Touch ID answered, and this Mac's enclave did not open the note.
    case touchIDCannotOpen
    /// The note key opened, and the encrypted text did not: changed after it was sealed. The lock says the note is
    /// damaged (`LockModel.isDamaged`), never that the password is wrong.
    case damaged
    /// The new password and its repeat differ.
    case mismatch
}
