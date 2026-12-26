// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// What the card over a note is for.
enum EncryptCardPurpose: Equatable {
    /// The first Touch ID encryption on this Mac: says the note opens only here.
    case touchIDNotice
    /// The note's own password, twice, and its hint; Touch ID opens it too when `addsTouchID`.
    case newPassword(addsTouchID: Bool)
    /// A new password for an unlocked note.
    case changePassword
}
