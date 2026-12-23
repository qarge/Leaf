// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// What the card over a note is for.
enum EncryptCardPurpose: Equatable {
    /// The first Touch ID encryption on this Mac: says the note opens only here.
    case touchIDNotice
    /// The note's own password, twice, and its hint; Touch ID opens it too when `addsTouchID`.
    case newPassword(addsTouchID: Bool)
    /// A new password for an unlocked note.
    case changePassword
}

/// Why a note did not open, or its new password cannot be used.
enum LockError: Error, Sendable {
    /// The typed password does not open the note.
    case wrongPassword
    /// Touch ID gave the password an earlier Leaf kept, and it is not this version 1 note's.
    case keptDoesNotOpen
    /// Touch ID answered, and this Mac's enclave did not open the note.
    case touchIDCannotOpen
    /// The note key opened, and the encrypted text did not: changed after it was sealed. The lock says the note is
    /// damaged (`LockModel.isDamaged`), never that the password is wrong (review of items 15-27).
    case damaged
    /// The new password and its repeat differ.
    case mismatch
}

/// The state of an encrypted note's lock and of the card that encrypts a note (ADR-0018, ADR-0019). The lock shows only
/// the ways the note opens.
@Observable
final class LockModel {
    /// The locked note's title (its file's name: the text inside cannot be read) and its hint.
    var title = ""
    var hint: String?
    var password = ""
    var verify = ""
    var newHint = ""
    /// What went wrong with the last try, shown under the field; nil once it is put right or tried again.
    private(set) var problem: LockError?
    /// The hint shows after the first wrong password, and stays until another note is in view.
    private(set) var showsHint = false
    var isWorking = false
    /// Touch ID (or the Mac's password) opens the note here: its Touch ID opening was made on this Mac, or it is a
    /// version 1 note and an earlier Leaf kept the notes password.
    var canUseTouchID = false
    var usesTouchID = true
    /// A password opens the note.
    var hasPassword = false
    /// The note opens only through Touch ID, and only on another Mac.
    var opensElsewhere = false
    /// The note's block is of a version this Leaf cannot open.
    var isFromNewerLeaf = false
    /// The note's block is of a version this Leaf reads, but nothing in it opens it.
    var isDamaged = false
    var showsPasswordField = false
    var cardPurpose = EncryptCardPurpose.newPassword(addsTouchID: false)
    var focusRequest = 0

    /// Unlock, with the typed password or (nil) Touch ID.
    @ObservationIgnored var onUnlock: (String?) -> Void = { _ in }
    /// The card's button: the password typed twice (nil for the Touch ID notice) and the hint.
    @ObservationIgnored var onEncrypt: (_ password: String?, _ hint: String) -> Void = { _, _ in }
    @ObservationIgnored var onCancelEncrypting: () -> Void = {}

    /// Shows what went wrong, or (nil) clears it.
    func showProblem(_ problem: LockError?) {
        if problem == .damaged { isDamaged = true }  // nothing else opens it: the lock says why and asks no more
        self.problem = problem
        if problem == .wrongPassword { showsHint = true }
    }

    /// The lock for another note: no problem and no hint shown.
    func reset() {
        problem = nil
        showsHint = false
    }
}
