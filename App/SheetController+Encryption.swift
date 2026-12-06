// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import LocalAuthentication
import SwiftUI
import os

/// Encrypted notes in the sheet (ADR-0018, ADR-0019): the lock in the editor's place, unlocking with Touch ID or the
/// note's password, locking again when the sheet hides, and encrypting a note or taking its encryption away.
extension SheetController {
    /// What stands under the strip in the editor's mode: the note, or its lock while it is locked.
    var noteContent: NSView { note?.isLocked == true ? lockView : editor.scrollView }

    /// Puts the note or its lock under the strip when the other one is there.
    func showNoteContent() {
        guard mode == .editor, noteContent.superview == nil else { return }
        show(noteContent, withToolbar: true)
        focusNoteContent()
    }

    func focusNoteContent() {
        if note?.isLocked == true {
            panel.makeFirstResponder(lockView)
            lockModel.focusRequest += 1
        } else {
            panel.makeFirstResponder(editor.textView)
        }
    }

    /// The lock for the note now in view: only the ways it opens, read from its block without a touch.
    func prepareLock(for note: Note) {
        let body = note.body
        let version = NoteCipher.version(of: body)
        let enclaves = NoteCipher.enclaveOpenings(of: body)
        lockModel.title = note.url.deletingPathExtension().lastPathComponent
        lockModel.hint = note.text[NoteCipher.hintKey]
        lockModel.reset()
        lockModel.isFromNewerLeaf = version.map { !NoteCipher.knownVersions.contains($0) } ?? false
        lockModel.isDamaged = NoteCipher.isDamaged(body)
        lockModel.hasPassword = NoteCipher.hasPassword(body)
        lockModel.canUseTouchID =
            enclaves.isEmpty ? version == 1 && NotesPassword.isKept : NoteEnclave.canOpen(body)
        lockModel.opensElsewhere = !enclaves.isEmpty && !lockModel.canUseTouchID && !lockModel.hasPassword
        lockModel.showsPasswordField = lockModel.hasPassword && !lockModel.canUseTouchID
        lockModel.usesTouchID = NoteEnclave.usesTouchID
    }

    // MARK: Unlocking and locking

    /// The lock's Unlock: with the typed password, or (nil) with Touch ID. A password that opens is never kept.
    func unlockNote(typed: String?) async {
        guard let store, let locked = note, locked.isLocked, !lockModel.isWorking else { return }
        lockModel.isWorking = true
        defer { lockModel.isWorking = false }
        lockModel.showProblem(nil)
        // The sheet hid, or another note or notes folder came, while Touch ID asked or the password was tried: the note
        // stays locked, as a note locks when the sheet hides (ADR-0018), and a problem shows only under its own lock.
        func isLockInView() -> Bool {
            isSheetShown && self.store === store && note?.id == locked.id && note?.isLocked == true
        }
        guard let outcome = await key(opening: locked, typed: typed) else { return }  // Touch ID cancelled
        let key: NoteLock
        switch outcome {
        case .success(let opened): key = opened
        case .failure(let problem):
            // "Damaged" is said of the version tried: a newer one that came meanwhile keeps its own lock (review of the
            // deferred minors, 2026-12-06).
            if isLockInView(), problem != .damaged || note?.body == locked.body { lockModel.showProblem(problem) }
            return
        }
        // An edit from another Mac may have come meanwhile: it is the newest version that opens.
        guard isLockInView(), var current = note else { return }
        do {
            var unlocked = try await store.unlock(current, with: key)
            // Only the frontmatter changed meanwhile (a pin, a colour): the same block opens again with it, so that
            // the note shown, and the base its saves merge over, are the newest.
            while isLockInView(), let newer = note, newer.text != current.text, newer.body == current.body {
                await store.forgetUnlock(of: current)
                current = newer
                unlocked = try await store.unlock(current, with: key)
            }
            // A newer version read from disk meanwhile (another Mac's edit) is in view: opening this older one would
            // save over that edit. The lock stays for another try. Its plain text leaves the store again, as when the
            // note locks.
            guard isLockInView(), note?.text == current.text else { return await store.forgetUnlock(of: current) }
            display(unlocked)
        } catch {
            if isLockInView() { lockModel.showProblem(.wrongPassword) }  // the newer version is under another password
        }
    }

    /// The note in the sheet locks again once the sheet has hidden and what was typed is saved. Shown again or typed
    /// into meanwhile, it stays unlocked until the next time.
    func lockNoteAfterHiding() async {
        guard let store, note?.lock != nil, !isSheetShown, await settleEdits(), self.store === store else { return }
        do {
            // In turn with the saves and the changes of Leaf's own keys (`change`): the newest version locks, and none
            // of them lands on the lock with the unlocked one.
            let saveWaits = try await autosaver.inTurn {
                // A save asked for meanwhile reads the editor after this turn: it goes first, or its text would go.
                if autosaver.hasTextToSave { return true }
                guard !isSheetShown, !isChangingPassword, self.store === store, let current = note, current.lock != nil
                else { return false }
                // Shown at once, with no await since the checks: the sheet cannot have come back in between.
                let locked = try current.locked()
                display(locked)
                await store.forgetUnlock(of: locked)  // its plain text leaves the store too
                return false
            }
            if saveWaits { await lockNoteAfterHiding() }
        } catch {
            Log.app.error("Could not lock the note: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// The key that opens the locked note, or what the lock should say; nil when Touch ID was cancelled, which changes
    /// nothing. A version 1 note asks Touch ID for the password an earlier Leaf kept; a version 2 note asks the enclave.
    private func key(opening locked: Note, typed: String?) async -> Result<NoteLock, LockModel.Problem>? {
        await pauseForTesting()
        if let typed {
            do {
                return .success(try await Self.key(opening: locked.body, password: typed))
            } catch NoteCipherError.damaged {
                return .failure(.damaged)
            } catch {
                // Any other failure: this password does not open the block. The lock says so; nothing is written.
                return .failure(.wrongPassword)
            }
        }
        let reason = String(localized: "unlock “\(lockModel.title)”")
        guard NoteCipher.version(of: locked.body) != 1 else {
            guard let kept = await NotesPassword.password(reason: reason) else { return nil }
            guard let key = try? await Self.key(opening: locked.body, password: kept) else {
                return .failure(.keptDoesNotOpen)
            }
            return .success(key)
        }
        switch await NoteEnclave.lock(opening: locked.body, reason: reason) {
        case .success(let key): return .success(key)
        case .failure(NoteCipherError.damaged): return .failure(.damaged)
        case .failure(let error as LAError):
            Log.app.info("Touch ID opened nothing: \(error.code.rawValue, privacy: .public)")
            return nil
        case .failure(let error):
            Log.app.error("Touch ID could not open the note: \(String(describing: error), privacy: .public)")
            return .failure(.touchIDCannotOpen)
        }
    }

    @concurrent nonisolated private static func key(opening body: String, password: String) async throws -> NoteLock {
        try NoteCipher.lock(opening: body, password: password)
    }

    @concurrent nonisolated private static func newKey(password: String?, enclave: EnclaveRecipient?) async -> NoteLock
    {
        NoteCipher.newLock(password: password, enclaves: enclave.map { [$0] } ?? [])
    }

    // MARK: Encrypting

    /// More → Encrypt…, File → Encrypt Note… or Remove Encryption, whichever the note in view can take.
    func toggleEncryption() async {
        if note?.lock != nil { await removeEncryption() } else { await encryptNote() }
    }

    /// Encrypts the note in view the way Settings choose: with Touch ID at once (after a word the first time), or with
    /// a password the card asks for. Nothing is filled in from before.
    func encryptNote() async {
        guard let current = note, !current.isEncrypted else { return NSSound.beep() }
        present(.editor)
        switch Preferences.effectiveEncryptionMethod {
        case .touchID:
            guard Preferences.store.bool(forKey: Preferences.touchIDNoticeShown) else {
                return openEncryptCard(.touchIDNotice)
            }
            await encrypt(with: nil, hint: nil, touchID: true)
        case .password: openEncryptCard(.newPassword(alsoTouchID: false))
        case .both: openEncryptCard(.newPassword(alsoTouchID: true))
        }
    }

    /// The card's button, for what the card was opened for.
    func submitEncryptCard(password: String?, hint: String) async {
        switch lockModel.cardPurpose {
        case .touchIDNotice:  // shown until a note is sealed after it: a failure shows the word again next time
            guard await encrypt(with: nil, hint: nil, touchID: true) else { return }
            Preferences.store.set(true, forKey: Preferences.touchIDNoticeShown)
        case .newPassword(let alsoTouchID):
            await encrypt(with: password, hint: hint, touchID: alsoTouchID)
        case .changePassword:
            guard let password else { return }
            await changePassword(to: password, hint: hint)
        }
    }

    /// Seals the note in view for `password` and, when `touchID`, for this Mac's enclave. Typing waits meanwhile: a key
    /// pressed between the last save and the sealed one would be saved as the plain note, which the store refuses.
    /// Answers whether the note was sealed.
    @discardableResult
    func encrypt(with password: String?, hint: String?, touchID: Bool) async -> Bool {
        guard let store, let start = note, !start.isEncrypted, password != nil || touchID, !lockModel.isWorking else {
            return false
        }
        lockModel.isWorking = true
        defer { lockModel.isWorking = false }
        let enclave: EnclaveRecipient?
        do {
            enclave = touchID ? try await NoteEnclave.newRecipient() : nil  // asks nothing
        } catch {
            reportError(String(localized: "Leaf could not encrypt the note"), error)
            return false
        }
        let key = await Self.newKey(password: password, enclave: enclave)
        editor.textView.isEditable = false
        defer { if note?.isLocked != true { editor.textView.isEditable = true } }
        guard await settleEdits(), self.store === store else { return false }
        do {
            // In turn with the saves, the lock and the changes of Leaf's own keys: a pin asked for meanwhile keeps
            // the key, and none of them is written over the sealed note with an older copy.
            let sealed = try await autosaver.inTurn {
                guard var current = note, current.id == start.id, !current.isEncrypted else { return false }
                current.body = editor.text
                let encrypted = try await store.encrypt(current, with: key, hint: hint)
                guard note?.id == encrypted.id else { return false }
                note = encrypted
                if encrypted.body != current.body { await showMerged(encrypted, sent: current) }
                return true
            }
            guard sealed else { return false }
            closeEncryptCard()
            if !isSheetShown { await lockNoteAfterHiding() }  // hidden while it was sealed
            return true
        } catch {
            reportError(String(localized: "Leaf could not encrypt the note"), error)
            return false
        }
    }

    /// More → Change Password…, File → Change Password…: the card asks for the unlocked note's new password and hint.
    func openChangePasswordCard() {
        guard note?.lock?.hasPassword == true else { return NSSound.beep() }
        openEncryptCard(.changePassword)
    }

    /// Seals the unlocked note in view for a new password, with a new note key, so the old password opens only copies
    /// made before (ADR-0019); its Touch ID opening, if any, is sealed again without a touch. Typing waits meanwhile, as
    /// in `encrypt`. The sheet hiding meanwhile does not drop it: the note locks once it is written.
    func changePassword(to password: String, hint: String?) async {
        guard let store, let start = note, let old = start.lock, old.hasPassword, !lockModel.isWorking else { return }
        lockModel.isWorking = true
        isChangingPassword = true
        if await rewrite(start, from: old, to: password, hint: hint, in: store) { closeEncryptCard() }
        isChangingPassword = false
        lockModel.isWorking = false
        if !isSheetShown { await lockNoteAfterHiding() }  // hidden meanwhile: it locks now
    }

    /// Writes the note for the new password; false when nothing was written.
    private func rewrite(_ start: Note, from old: NoteLock, to password: String, hint: String?, in store: NoteStore)
        async -> Bool
    {
        let key: NoteLock
        await pauseForTesting()
        do {
            key = try await Self.changedKey(of: old, to: password)
        } catch {
            reportError(String(localized: "Leaf could not change the password"), error)
            return false
        }
        editor.textView.isEditable = false
        defer { if note?.isLocked != true { editor.textView.isEditable = true } }
        guard await settleEdits(), self.store === store else { return false }
        do {
            // In turn with the saves, the lock and the changes of Leaf's own keys, as `encrypt` is.
            return try await autosaver.inTurn {
                guard var current = note, current.id == start.id, current.lock == old else { return false }
                current.body = editor.text
                let rewritten = try await store.changeLock(current, to: key, hint: hint)
                guard note?.id == rewritten.id else { return false }
                note = rewritten
                if rewritten.body != current.body { await showMerged(rewritten, sent: current) }
                return true
            }
        } catch {
            reportError(String(localized: "Leaf could not change the password"), error)
            return false
        }
    }

    /// A testing run's `testingPasswordDelay`; nothing in any other run.
    private func pauseForTesting() async {
        guard Preferences.testingPasswordDelay > 0 else { return }
        try? await Task.sleep(for: .seconds(Preferences.testingPasswordDelay))  // cancelled, it only ends sooner
    }

    @concurrent nonisolated private static func changedKey(of lock: NoteLock, to password: String) async throws
        -> NoteLock
    {
        try NoteCipher.changingPassword(of: lock, to: password)
    }

    /// More → Remove Encryption: the unlocked note is written in plain text again.
    func removeEncryption() async {
        guard let store, let start = note, start.lock != nil else { return NSSound.beep() }
        editor.textView.isEditable = false
        defer { if note?.isLocked != true { editor.textView.isEditable = true } }
        guard await settleEdits(), self.store === store else { return }
        do {
            // In turn with the saves and the lock after hiding: the lock cannot come over the plain note while it is
            // written, and a pin asked for meanwhile does not seal it again with the old key.
            try await autosaver.inTurn {
                guard var current = note, current.id == start.id, current.lock != nil else { return }
                current.body = editor.text
                let plain = try await store.removeEncryption(current)
                guard note?.id == plain.id else { return }
                note = plain
                if plain.body != current.body { await showMerged(plain, sent: current) }
            }
        } catch {
            reportError(String(localized: "Leaf could not remove the encryption"), error)
        }
    }

    // MARK: The card

    private func openEncryptCard(_ purpose: EncryptCardPurpose) {
        guard encryptCard == nil else { return }
        present(.editor)
        lockModel.cardPurpose = purpose
        lockModel.password = ""
        lockModel.verify = ""
        lockModel.newHint = ""
        lockModel.showProblem(nil)
        lockModel.usesTouchID = NoteEnclave.usesTouchID
        let card = ArrowCursorHostingView(rootView: AnyView(EncryptCardView(model: lockModel)))
        card.frame = NSRect(
            x: 0, y: 0, width: container.bounds.width, height: container.bounds.height - Look.toolbarHeight)
        card.autoresizingMask = [.width, .height]
        container.addSubview(card)
        encryptCard = card
        panel.makeFirstResponder(card)
    }

    func closeEncryptCard(returningFocus: Bool = true) {
        guard let card = encryptCard else { return }
        card.removeFromSuperview()
        encryptCard = nil
        lockModel.password = ""
        lockModel.verify = ""
        if returningFocus, mode == .editor, isSheetShown { focusNoteContent() }
    }
}
