// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The state of an encrypted note's lock and of the card that encrypts a note (ADR-0018, ADR-0019). The lock shows only
/// the ways the note opens.
@Observable
final class LockModel {
    /// The locked note's title (its file's name: the text inside cannot be read) and its hint.
    var title = ""
    /// The locked note's password hint, if it has one.
    var hint: String?
    /// What is typed: the password that opens the note, or the new one on the card.
    var password = ""
    /// The new password once more.
    var verify = ""
    /// The hint for the new password.
    var newHint = ""
    /// What went wrong with the last try, shown under the field; nil once it is put right or tried again.
    private(set) var problem: LockError?
    /// The hint shows after the first wrong password, and stays until another note is in view.
    private(set) var showsHint = false
    /// A password or Touch ID is being tried, or the note is being encrypted.
    var isWorking = false
    /// Touch ID (or the Mac's password) opens the note here: its Touch ID opening was made on this Mac, or it is a
    /// version 1 note and an earlier Leaf kept the notes password.
    var canUseTouchID = false
    /// Touch ID is what the Mac asks for; false where it asks for the Mac's password.
    var usesTouchID = true
    /// A password opens the note.
    var hasPassword = false
    /// The note opens only through Touch ID, and only on another Mac.
    var opensElsewhere = false
    /// The note's block is of a version this Leaf cannot open.
    var isFromNewerLeaf = false
    /// The note's block is of a version this Leaf reads, but nothing in it opens it.
    var isDamaged = false
    /// The lock shows the password's field.
    var showsPasswordField = false
    /// What the card is open for.
    var cardPurpose = EncryptCardPurpose.newPassword(addsTouchID: false)
    /// Bumped so the password's field takes the keyboard again.
    var focusRequest = 0

    /// Unlock, with the typed password or (nil) Touch ID.
    @ObservationIgnored var onUnlock: (String?) -> Void = { _ in }
    /// The card's button: the password typed twice (nil for the Touch ID notice) and the hint.
    @ObservationIgnored var onEncrypt: (_ password: String?, _ hint: String) -> Void = { _, _ in }
    /// Closes the card with nothing encrypted.
    @ObservationIgnored var onCancelEncrypting: () -> Void = {}

    /// Shows what went wrong, or (nil) clears it.
    func showProblem(_ problem: LockError?) {
        if problem == .damaged { isDamaged = true }  // nothing else opens it: the lock says why and asks no more
        self.problem = problem
        if problem == .wrongPassword { showsHint = true }
        guard let problemText else { return }
        // VoiceOver stays on the field, which moves nowhere: it said nothing, and the note just did not open.
        var announcement = AttributedString(problemText)
        announcement.accessibilitySpeechAnnouncementPriority = .high  // over the field's own name
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// What the lock or the card says of the problem; nil without one.
    var problemText: String? {
        switch problem {
        case .wrongPassword?: String(localized: "Wrong password.")
        case .keptDoesNotOpen?: String(localized: "The password kept for Touch ID does not open this note.")
        case .touchIDCannotOpen?:
            usesTouchID
                ? String(localized: "Touch ID cannot open this note on this Mac.")
                : String(localized: "Your Mac’s password cannot open this note on this Mac.")
        case .damaged?: String(localized: "This note’s encrypted text is damaged, so Leaf cannot open it.")
        case .mismatch?: String(localized: "The passwords do not match.")
        case nil: nil
        }
    }

    /// Touch ID cannot open the note here after all: the lock asks for its password instead.
    func askForPassword() {
        canUseTouchID = false
        showsPasswordField = true
        focusRequest += 1
    }

    /// The lock for another note: no problem and no hint shown.
    func reset() {
        problem = nil
        showsHint = false
    }
}
