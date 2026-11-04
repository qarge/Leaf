// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The state of an encrypted note's lock and of the card that encrypts a note (ADR-0018).
@Observable
final class LockModel {
    enum Problem {
        case wrongPassword
        /// Touch ID gave a password, and it is not this note's.
        case keptDoesNotOpen
        case mismatch
    }

    /// The locked note's title (its file's name: the text inside cannot be read) and its hint.
    var title = ""
    var hint: String?
    var password = ""
    var verify = ""
    var newHint = ""
    /// What went wrong with the last try, shown under the field; nil once it is put right or tried again.
    private(set) var problem: Problem?
    var isWorking = false
    /// A password is kept for Touch ID, and whether Touch ID (or the Mac's password) gives it.
    var canUseKept = false
    var usesTouchID = true
    /// The card can keep the password: a Secure Enclave, not a testing run.
    var keepsPassword = false
    var focusRequest = 0

    /// Unlock, with the typed password or (nil) the kept one.
    @ObservationIgnored var onUnlock: (String?) -> Void = { _ in }
    @ObservationIgnored var onEncrypt: (_ password: String, _ hint: String) -> Void = { _, _ in }
    @ObservationIgnored var onCancelEncrypting: () -> Void = {}

    /// Shows what went wrong, or (nil) clears it.
    func showProblem(_ problem: Problem?) {
        self.problem = problem
    }
}
