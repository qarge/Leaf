// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CryptoKit
import LeafCore
import SwiftUI
import os

/// Encrypted notes in the sheet (ADR-0018): the lock in the editor's place, unlocking, locking again when the sheet
/// hides, and encrypting a note or taking its encryption away.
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

    /// The lock's words for the note now in view.
    func prepareLock(for note: Note) {
        lockModel.title = note.url.deletingPathExtension().lastPathComponent
        lockModel.hint = note.text[NoteCipher.hintKey]
        lockModel.showProblem(nil)
        lockModel.canUseKept = NotesPassword.isKept
        lockModel.usesTouchID = NotesPassword.usesTouchID
    }

    // MARK: Unlocking and locking

    /// The lock's Unlock: with the typed password, or (nil) with the one kept for Touch ID.
    func unlockNote(typed: String?) async {
        guard let store, let locked = note, locked.isLocked, !lockModel.isWorking else { return }
        lockModel.isWorking = true
        defer { lockModel.isWorking = false }
        lockModel.showProblem(nil)
        var password = typed
        if password == nil { password = await NotesPassword.password(reason: String(localized: "unlock the note")) }
        guard let password else { return }  // cancelled
        if Preferences.testingUnlockDelay > 0 {
            try? await Task.sleep(for: .seconds(Preferences.testingUnlockDelay))  // cancelled, it only ends sooner
        }
        // The sheet hid, or another note or notes folder came, while the password was asked for or tried: the note stays
        // locked, as a note locks when the sheet hides (ADR-0018), and a problem shows only under its own lock.
        func isLockInView() -> Bool {
            isSheetShown && self.store === store && note?.id == locked.id && note?.isLocked == true
        }
        // Whatever the failure, this password does not open the block: the lock says so, and nothing is written.
        guard let key = try? await Self.key(opening: locked.body, password: password) else {
            if isLockInView() { lockModel.showProblem(typed == nil ? .keptDoesNotOpen : .wrongPassword) }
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
            if let typed { NotesPassword.keep(typed, hint: current.text[NoteCipher.hintKey]) }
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
            try await autosaver.inTurn {
                guard !isSheetShown, !hasUnsavedChanges, self.store === store, let current = note, current.lock != nil
                else { return }
                // Shown at once, with no await since the checks: the sheet cannot have come back in between.
                let locked = try current.locked()
                display(locked)
                await store.forgetUnlock(of: locked)  // its plain text leaves the store too
            }
        } catch {
            Log.app.error("Could not lock the note: \(error.localizedDescription, privacy: .private)")
        }
    }

    @concurrent nonisolated private static func key(opening body: String, password: String) async throws -> NoteLock {
        try NoteCipher.lock(opening: body, password: password)
    }

    @concurrent nonisolated private static func newKey(password: String) async -> NoteLock {
        NoteCipher.newLock(password: password)
    }

    // MARK: Encrypting

    /// More → Encrypt…, File → Encrypt Note… or Remove Encryption, whichever the note in view can take.
    func toggleEncryption() async {
        if note?.lock != nil { await removeEncryption() } else { await encryptNote() }
    }

    /// Encrypts the note in view with the kept password, after Touch ID; with none kept, the card asks for one.
    func encryptNote() async {
        guard let current = note, !current.isEncrypted else { return NSSound.beep() }
        present(.editor)
        guard NotesPassword.isKept else { return openEncryptCard() }
        guard let password = await NotesPassword.password(reason: String(localized: "encrypt the note")) else {
            if !NotesPassword.isKept { openEncryptCard() }  // what was kept is unusable here: ask instead
            return
        }
        await encrypt(with: password, hint: NotesPassword.hint)
    }

    /// Seals the note in view under `password`. Typing waits meanwhile: a key pressed between the last save and the
    /// sealed one would be saved as the plain note, which the store refuses.
    func encrypt(with password: String, hint: String?) async {
        guard let store, let start = note, !start.isEncrypted, !lockModel.isWorking else { return }
        lockModel.isWorking = true
        defer { lockModel.isWorking = false }
        let key = await Self.newKey(password: password)
        editor.textView.isEditable = false
        defer { if note?.isLocked != true { editor.textView.isEditable = true } }
        guard await settleEdits(), self.store === store else { return }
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
            guard sealed else { return }
            NotesPassword.keep(password, hint: hint)
            closeEncryptCard()
            if !isSheetShown { await lockNoteAfterHiding() }  // hidden while it was sealed
        } catch {
            reportError(String(localized: "Leaf could not encrypt the note"), error)
        }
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

    private func openEncryptCard() {
        guard encryptCard == nil else { return }
        present(.editor)
        lockModel.password = ""
        lockModel.verify = ""
        lockModel.newHint = NotesPassword.hint ?? ""
        lockModel.showProblem(nil)
        lockModel.keepsPassword = SecureEnclave.isAvailable && !Preferences.isTestingRun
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
