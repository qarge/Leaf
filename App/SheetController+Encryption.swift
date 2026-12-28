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
    /// How many older notes an alert names; the rest are counted, since a folder of them made it taller than the
    /// screen.
    private static let namedNotes = 3

    /// What stands under the strip in the editor's mode: the note, or its lock while it is locked.
    var noteContent: NSView { note?.isLocked == true ? lockView : editor.scrollView }

    /// Puts the note or its lock under the strip when the other one is there.
    func showNoteContent() {
        guard mode == .editor, noteContent.superview == nil else { return }
        show(noteContent, withToolbar: true)
        focusNoteContent()
    }

    /// Gives the keyboard to the note's text, or to its lock.
    func focusNoteContent() {
        if note?.isLocked == true {
            panel.makeFirstResponder(lockView)
            lockModel.focusRequest += 1
        } else {
            panel.makeFirstResponder(editor.textView)
        }
    }

    /// The name of an encrypted note's file, without the key of a picture an earlier build may have left in it.
    static func name(ofEncrypted url: URL) -> String {
        let name = NoteNaming.plainName(of: url, isEncrypted: true)
        return name.isEmpty ? String(localized: "Untitled") : name
    }

    /// The titles of the first of these encrypted notes, and how many more there are.
    private static func titles(ofEncrypted notes: [URL]) -> String {
        let named = notes.prefix(namedNotes).map(name(ofEncrypted:))
        let names = named.formatted(.list(type: .and, width: .narrow))
        guard notes.count > named.count else { return names }
        return String(
            localized: "\(names) and \(notes.count - named.count) more",
            comment: "Three note titles, then how many encrypted notes are not named; it ends “…to be unlocked: %@”")
    }

    /// The lock for the note now in view: only the ways it opens, read from its block without a touch.
    func prepareLock(for note: Note) {
        let body = note.body
        let version = NoteCipher.version(of: body)
        let enclaves = NoteCipher.enclaveOpenings(of: body)
        lockModel.title = Self.name(ofEncrypted: note.url)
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
        let opened: NoteLock?
        do throws(LockError) {
            opened = try await key(opening: locked, typed: typed)
        } catch {
            // "Damaged" is said of the version tried: a newer one that came meanwhile keeps its own lock.
            if isLockInView(), error != .damaged || note?.body == locked.body {
                if error == .keptDoesNotOpen, !NotesPassword.isKept { lockModel.askForPassword() }
                lockModel.showProblem(error)
            }
            return
        }
        guard let key = opened else { return }  // Touch ID cancelled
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
            return
        }
        // A version 2 note is written whole now. A version 1 note gets a note key for the password just typed for it;
        // opened through the kept password, it stays as it is (ADR-0020).
        var upgrade: NoteLock?
        if key.version == 1 {
            guard let typed else { return }
            upgrade = await Self.newKey(password: typed, enclave: nil)
        }
        // Another note may have come while the key was made: the new key is this note's alone.
        guard note?.id == current.id else { return }
        await finishSealing(upgradingTo: upgrade)
    }

    /// An unlocked note another one took the place of: its plain text and its key leave the store too.
    func lockLeftNote(_ note: Note, in store: NoteStore) async {
        guard note.lock != nil else { return }
        do {
            _ = try await store.lock(note)
        } catch {
            Log.encryption.error("Could not lock the note: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// The note in the sheet locks again once the sheet has hidden and what was typed is saved. Shown again or typed
    /// into meanwhile, it stays unlocked until the next time.
    func lockNoteAfterHiding() async {
        guard let store, note?.lock != nil, !isSheetShown else { return }
        await finishSealing()  // a picture link added since the unlock is sealed before the note locks
        guard note?.lock != nil, !isSheetShown, await settleToSwitch(), self.store === store else { return }
        do {
            // In turn with the saves and the changes of Leaf's own keys (`change`): the newest version locks, and none
            // of them lands on the lock with the unlocked one.
            let saveWaits = try await autosaver.inTurn {
                // A save asked for meanwhile reads the editor after this turn: it goes first, or its text would go. So
                // do letters an input method began to compose as the sheet slid out.
                if autosaver.hasTextToSave || editor.textView.hasMarkedText() { return true }
                guard !isSheetShown, !isChangingPassword, self.store === store, let current = note, current.lock != nil
                else { return false }
                // Shown at once, with no await since the checks: the sheet cannot have come back in between.
                let locked = try current.locked(notesFolder: store.folder)
                display(locked)
                await store.forgetUnlock(of: locked)  // its plain text leaves the store too
                return false
            }
            if saveWaits { await lockNoteAfterHiding() }
        } catch {
            Log.encryption.error("Could not lock the note: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Seals the pictures the unlocked note in view still links plain, and writes it whole (version 3) when its file is
    /// older or its `plain-links` is not what its text gives (an older build's note); then removes the plain originals
    /// no one else shows and looks again at those held back. It runs at the unlock, before the note locks or another
    /// note takes the sheet, and after a version 1 note's password change. `newLock`, a version 1 note's upgrade, is
    /// written in place of its key. Typing waits while the note is written, as in `encrypt`, and nothing waits for the
    /// originals. Silent: a seal that fails leaves the note as it is, for the next time; a write that fails is reported
    /// as a save is (ADR-0020).
    func finishSealing(upgradingTo newLock: NoteLock? = nil) async {
        guard let store, let start = note, let lock = start.lock, (newLock ?? lock).version == 3 else { return }
        let originals: [URL]?
        do {
            originals = try await editingTurn(in: store, otherwise: nil) { () -> [URL]? in
                guard var current = note, current.id == start.id, current.lock == lock else { return nil }
                let typed = editor.text
                let isOlder = await Self.blockVersion(of: current.url) != 3
                let links: SealedLinks
                do {
                    try await store.requireHeldBackList()
                    links = try await Self.sealLinks(in: typed, notesFolder: store.folder)
                } catch NoteStoreError.heldBackListUnavailable {
                    // The pictures stay plain and linked until the list can take their originals again.
                    links = SealedLinks(leavingPlain: typed)
                } catch {
                    Log.encryption.error(
                        "Could not seal the note's pictures: \(error.localizedDescription, privacy: .private)")
                    return nil
                }
                // The common case, at every switch and hide: nothing plain, a version 3 file and a current
                // `plain-links`, so nothing is written. An older build's note (no list, or `true`) is written once,
                // so the sweep can trust its list.
                var shouldWrite = newLock != nil || isOlder || links.body != typed
                if !shouldWrite {
                    var sealed = current
                    sealed.body = links.body
                    shouldWrite = !(await Self.plainLinksAreCurrent(sealed, notesFolder: store.folder))
                }
                guard shouldWrite else { return nil }
                guard self.store === store, note?.id == start.id, note?.lock == lock, editor.text == typed else {
                    // Only the text not written linked them, and their keys go with it.
                    await store.discardSealedCopies(links.copies, of: current)
                    return nil
                }
                func write(_ note: Note, holdingBack originals: [URL]) async throws -> Note {
                    guard let newLock else { return try await store.save(note, holdingBack: originals) }
                    return try await store.changeLock(
                        note, to: newLock, hint: note.text[NoteCipher.hintKey], holdingBack: originals)
                }
                current.body = links.body
                var sealed = links
                let written: Note
                do {
                    // The originals go on the held-back list with the save, never for one that fails.
                    written = try await write(current, holdingBack: links.originals)
                } catch let error as NoteStoreError where error == .heldBackListUnavailable {
                    await store.discardSealedCopies(links.copies, of: current)
                    // The pictures stay plain and linked as they are, listed in `plain-links`, and the next unlock,
                    // switch or hide tries again.
                    Log.encryption.error(
                        "Could not list the plain originals to remove: \(error.localizedDescription, privacy: .private)"
                    )
                    sealed.body = typed
                    sealed.originals = []
                    current.body = typed
                    var shouldStillWrite = newLock != nil || isOlder
                    if !shouldStillWrite {
                        shouldStillWrite = !(await Self.plainLinksAreCurrent(current, notesFolder: store.folder))
                    }
                    guard shouldStillWrite else { return nil }
                    written = try await write(current, holdingBack: [])
                } catch {
                    await store.discardSealedCopies(links.copies, of: current)
                    throw error
                }
                notesNotSaved.remove(written.id)
                guard note?.id == written.id else { return sealed.originals }
                note = written
                if sealed.body != typed {
                    showAfresh(written, replacing: typed)
                } else if written.body != current.body {
                    await showMerged(written, sent: current)
                }
                return sealed.originals
            }
        } catch {
            reportSaveError(error, of: start.id)
            originals = nil
        }
        // Only once the sealed note is written: no other note, file or open editor may show an original removed. Not
        // awaited, so a switch, an unlock or a hide never waits for the walk of the folder; the open texts are read as
        // it starts and again before anything is removed. Those held back earlier get their next try also when nothing
        // was written. It holds the controller until the walk is done: without the open texts nothing may be removed.
        Task {
            if let originals, !originals.isEmpty {
                let removal = await store.removeOriginals(originals, keepingThoseNamedIn: { openTexts })
                if !removal.unrecorded.isEmpty {  // they stay plain, and nothing tries them again
                    Log.encryption.error("Could not list \(removal.unrecorded.count) plain originals to remove")
                }
            }
            await store.retryHeldBack(keepingThoseNamedIn: { openTexts })
        }
    }

    /// `Note.plainLinksAreCurrent` off the main thread: it reads the whole note for links.
    @concurrent nonisolated private static func plainLinksAreCurrent(_ note: Note, notesFolder: URL) async -> Bool {
        note.plainLinksAreCurrent(notesFolder: notesFolder)
    }

    /// The version of the block in the note's file, read off the main thread; nil when it holds none or is unreadable.
    @concurrent nonisolated private static func blockVersion(of file: URL) async -> UInt8? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }  // unknown, as documented
        return NoteCipher.version(of: NoteText(parsing: text).body)
    }

    /// The key that opens the locked note; throws what the lock should say, and answers nil when Touch ID was
    /// cancelled, which changes nothing. A version 1 note asks Touch ID for the password an earlier Leaf kept; a
    /// version 2 note asks the enclave.
    private func key(opening locked: Note, typed: String?) async throws(LockError) -> NoteLock? {
        await Preferences.testingPause(.password)
        if let typed {
            do {
                return try await Self.key(opening: locked.body, password: typed)
            } catch NoteCipherError.damaged {
                throw .damaged
            } catch {
                // Any other failure: this password does not open the block. The lock says so; nothing is written.
                throw .wrongPassword
            }
        }
        let reason = String(localized: "unlock “\(lockModel.title)”")
        guard NoteCipher.version(of: locked.body) != 1 else {
            do {
                guard let kept = try await NotesPassword.password(reason: reason) else { return nil }
                return try await Self.key(opening: locked.body, password: kept)
            } catch {
                // Whatever the reason, nothing changes: the lock says that this password does not open the note.
                throw .keptDoesNotOpen
            }
        }
        do {
            return try await NoteEnclave.lock(opening: locked.body, reason: reason)
        } catch NoteCipherError.damaged {
            throw .damaged
        } catch let error as LAError {
            Log.encryption.info("Could not open the note by Touch ID: \(error.code.rawValue, privacy: .private)")
            return nil
        } catch {
            Log.encryption.error(
                "Could not open the note by Touch ID: \(error.localizedDescription, privacy: .private)")
            throw .touchIDCannotOpen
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
        showMode(.editor)
        switch Preferences.effectiveEncryptionMethod {
        case .touchID:
            guard Preferences.store.bool(forKey: Preferences.touchIDNoticeShown) else {
                return openEncryptCard(.touchIDNotice)
            }
            await encrypt(with: nil, hint: nil, usesTouchID: true)
        case .password: openEncryptCard(.newPassword(addsTouchID: false))
        case .both: openEncryptCard(.newPassword(addsTouchID: true))
        }
    }

    /// The card's button, for what the card was opened for.
    func submitEncryptCard(password: String?, hint: String) async {
        switch lockModel.cardPurpose {
        case .touchIDNotice:  // shown until a note is sealed after it: a failure shows the word again next time
            guard await encrypt(with: nil, hint: nil, usesTouchID: true) else { return }
            Preferences.store.set(true, forKey: Preferences.touchIDNoticeShown)
        case .newPassword(let addsTouchID):
            await encrypt(with: password, hint: hint, usesTouchID: addsTouchID)
        case .changePassword:
            guard let password else { return }
            await changePassword(to: password, hint: hint)
        }
    }

    /// Seals the note in view, and the pictures it shows, for `password` and, when `usesTouchID`, for this Mac's
    /// enclave; then removes the plain originals for good and says what stays readable (ADR-0020). Answers whether the
    /// note in view was sealed.
    @discardableResult
    private func encrypt(with password: String?, hint: String?, usesTouchID: Bool) async -> Bool {
        guard let store, let start = note, !start.isEncrypted, password != nil || usesTouchID, !lockModel.isWorking
        else {
            return false
        }
        lockModel.isWorking = true
        let sealed = await seal(start, with: password, hint: hint, usesTouchID: usesTouchID, in: store)
        lockModel.isWorking = false
        guard let sealed else { return false }
        if sealed.isInView {
            closeEncryptCard()
            if !isSheetShown { await lockNoteAfterHiding() }  // hidden while it was sealed
        }
        // Only once the sealed note is written: no other note, file or open editor may show an original removed.
        let removal = await store.removeOriginals(sealed.links.originals, keepingThoseNamedIn: { openTexts })
        showStaysReadableAlert(sealed.links, removal, waiting: sealed.waiting)
        return sealed.isInView
    }

    /// Writes the note sealed, with its pictures sealed first; nil when nothing was written. Typing waits meanwhile: a
    /// key pressed between the last save and the sealed one would be saved as the plain note, which the store refuses.
    /// `waiting` counts the pictures left plain because the held-back list could not take their originals.
    private func seal(_ start: Note, with password: String?, hint: String?, usesTouchID: Bool, in store: NoteStore)
        async -> (links: SealedLinks, isInView: Bool, waiting: Int)?
    {
        let enclave: EnclaveRecipient?
        do {
            enclave = usesTouchID ? try await NoteEnclave.newRecipient() : nil  // asks nothing
        } catch {
            reportError(String(localized: "Leaf could not encrypt the note"), error)
            return nil
        }
        let key = await Self.newKey(password: password, enclave: enclave)
        do {
            // A pin asked for meanwhile keeps the key, and no save is written over the sealed note with an older copy.
            return try await editingTurn(in: store, otherwise: nil) {
                () -> (links: SealedLinks, isInView: Bool, waiting: Int)? in
                guard var current = note, current.id == start.id, !current.isEncrypted else { return nil }
                let typed = editor.text
                // The sealed copies are written and checked before any link names them; a copy that fails stops it
                // here, with the note still plain.
                let links = try await Self.sealLinks(in: typed, notesFolder: store.folder)
                current.body = links.body
                var sealed = links
                var waiting = 0
                let encrypted: Note
                do {
                    encrypted = try await store.encrypt(current, with: key, hint: hint, holdingBack: links.originals)
                } catch let error as NoteStoreError where error == .heldBackListUnavailable {
                    await store.discardSealedCopies(links.copies, of: current)
                    // The note is sealed with its pictures plain and linked as they are, listed in `plain-links`; the
                    // next lock seals them.
                    Log.encryption.error(
                        "Could not list the plain originals to remove: \(error.localizedDescription, privacy: .private)"
                    )
                    (sealed.body, sealed.originals, waiting) = (typed, [], links.copies.count)
                    current.body = typed
                    encrypted = try await store.encrypt(current, with: key, hint: hint)
                } catch {
                    await store.discardSealedCopies(links.copies, of: current)
                    throw error
                }
                guard note?.id == encrypted.id else { return (sealed, false, waiting) }
                note = encrypted
                if sealed.body != typed {
                    showAfresh(encrypted, replacing: typed)
                } else if encrypted.body != current.body {
                    await showMerged(encrypted, sent: current)
                }
                return (sealed, true, waiting)
            }
        } catch {
            reportError(String(localized: "Leaf could not encrypt the note"), error)
            return nil
        }
    }

    /// Shows the note Encrypt or Remove Encryption wrote with its links rewritten, with a new undo history as when it
    /// is read from disk: an undo back to a removed link would show a missing picture (ADR-0020). The editor is not
    /// editable meanwhile, so `typed` is still its text.
    private func showAfresh(_ written: Note, replacing typed: String) {
        let caret = TextMerge.position(editor.textView.selectedRange().location, from: typed, to: written.body)
        display(written, selection: NSRange(location: caret, length: 0))
    }

    /// The text of the sheet's editor and of every sticky note's: a link typed or pasted there may not be saved yet.
    var openTexts: [String] { [editor.text] + stickies.map(\.editor.text) }

    /// Runs `work`, which reads the editor's text into the note (Encrypt, the sealing, Change Password, Remove
    /// Encryption), in turn with the saves, the lock and the changes of Leaf's own keys. Typing waits, or a key
    /// pressed meanwhile would go with the text replaced: editing goes off, what was typed before is saved, and editing
    /// goes off again as the turn starts, because a turn queued before turned it back on as it ended. Editing comes
    /// back after, unless the note locked. `otherwise` when an edit could not be saved or another notes folder opened.
    private func editingTurn<T>(in store: NoteStore, otherwise: T, _ work: () async throws -> T) async throws -> T {
        editor.textView.isEditable = false
        defer { if note?.isLocked != true { editor.textView.isEditable = true } }
        guard await settleEdits(), self.store === store else { return otherwise }
        return try await autosaver.inTurn {
            editor.textView.isEditable = false
            await pauseInTurnForTesting()
            return try await work()
        }
    }

    /// Says how many of the note's pictures, and other linked files, stay readable and why; nothing when none does.
    private func showStaysReadableAlert(_ links: SealedLinks, _ removal: PictureRemovalReport, waiting: Int) {
        var lines: [String] = []
        if waiting > 0 {
            lines.append(
                String(
                    localized: """
                        \(waiting) stay unencrypted for now: Leaf could not update its list of pictures to remove. It \
                        tries again when the note locks.
                        """,
                    comment:
                        "Pictures of a note just encrypted left plain because Leaf’s held-back list cannot be written"))
        }
        if !removal.unrecorded.isEmpty {
            lines.append(
                String(
                    localized: """
                        \(removal.unrecorded.count) stay as they are: Leaf could not update its list of pictures to \
                        remove.
                        """,
                    comment: "Plain originals of sealed pictures left in place: Leaf’s held-back list cannot be written"
                ))
        }
        if !removal.namedElsewhere.isEmpty {
            lines.append(String(localized: "\(removal.namedElsewhere.count) also shown by other notes."))
        }
        if links.leftPlain > 0 {
            lines.append(
                String(
                    localized: """
                        \(links.leftPlain) outside Leaf’s attachments folder, not stored on this Mac, too large or \
                        still being written.
                        """))
        }
        if !removal.shared.isEmpty {
            lines.append(
                String(
                    localized: "\(removal.shared.count) may be shown in another notes folder that shares the pictures.")
            )
        }
        if !removal.heldBack.isEmpty {
            if !removal.olderNotes.isEmpty {
                lines.append(
                    String(
                        localized: """
                            \(removal.heldBack.count) wait for older encrypted notes to be unlocked: \
                            \(Self.titles(ofEncrypted: removal.olderNotes)). Leaf removes them afterwards by itself.
                            """))
            }
            if !removal.partlyListedNotes.isEmpty {
                lines.append(
                    String(
                        localized: """
                            \(removal.heldBack.count) wait until the link to a missing picture is fixed or removed in: \
                            \(Self.titles(ofEncrypted: removal.partlyListedNotes)). Leaf removes them afterwards by \
                            itself.
                            """,
                        comment: """
                            Pictures of a note just encrypted that stay plain, since the named encrypted notes link a \
                            picture that is not there and may be one of them
                            """))
            }
            // Too large, not brought down by iCloud, unread or changed meanwhile.
            if removal.olderNotes.isEmpty, removal.partlyListedNotes.isEmpty {
                lines.append(
                    String(localized: "\(removal.heldBack.count) could not be checked now. Leaf tries again later."))
            }
        }
        if links.otherFiles > 0 {
            lines.append(
                String(localized: "\(links.otherFiles) other files the note links stay in Leaf’s attachments folder."))
        }
        guard !lines.isEmpty else { return }
        let alert = NSAlert()
        alert.alertStyle = .informational  // the note is encrypted already: nothing to decide
        alert.messageText = String(localized: "Some pictures stay readable")
        alert.informativeText = lines.joined(separator: "\n")
        presentAlert(alert)
    }

    @concurrent nonisolated private static func sealLinks(in body: String, notesFolder: URL) async throws
        -> SealedLinks
    {
        try PictureSealing.sealLinks(in: body, notesFolder: notesFolder)
    }

    @concurrent nonisolated private static func unsealLinks(in body: String, notesFolder: URL) async throws
        -> (body: String, sealedCopies: [URL], written: [URL])
    {
        try PictureSealing.unsealLinks(in: body, notesFolder: notesFolder)
    }

    /// More → Change Password…, File → Change Password…: the card asks for the unlocked note's new password and hint.
    func openChangePasswordCard() {
        guard note?.lock?.hasPassword == true else { return NSSound.beep() }
        openEncryptCard(.changePassword)
    }

    /// Seals the unlocked note in view for a new password, with a new note key, so the old password opens only copies
    /// made before (ADR-0019); every Touch ID opening it has is sealed again without a touch. Typing waits meanwhile,
    /// as in `encrypt`. The sheet hiding meanwhile does not drop it: the note locks once it is written.
    private func changePassword(to password: String, hint: String?) async {
        guard let store, let start = note, let old = start.lock, old.hasPassword, !lockModel.isWorking else { return }
        lockModel.isWorking = true
        isChangingPassword = true
        if await rewrite(start, from: old, to: password, hint: hint, in: store) {
            closeEncryptCard()
            // A version 1 note is version 3 now: its pictures are sealed, and the originals held back for it go, not
            // awaited, in `finishSealing`.
            if old.version == 1 { await finishSealing() }
        }
        isChangingPassword = false
        lockModel.isWorking = false
        if !isSheetShown { await lockNoteAfterHiding() }  // hidden meanwhile: it locks now
    }

    /// Writes the note for the new password; false when nothing was written.
    private func rewrite(_ start: Note, from old: NoteLock, to password: String, hint: String?, in store: NoteStore)
        async -> Bool
    {
        let key: NoteLock
        await Preferences.testingPause(.password)
        do {
            key = try await Self.changedKey(of: old, to: password)
        } catch {
            reportError(String(localized: "Leaf could not change the password"), error)
            return false
        }
        do {
            return try await editingTurn(in: store, otherwise: false) {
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

    /// A testing run's `-testingTurnDelay`, while the editor's label says so for a UI test to type in; nothing in any
    /// other run.
    private func pauseInTurnForTesting() async {
        guard Preferences.testingSeconds(.turn) > 0 else { return }
        let label = editor.textView.accessibilityLabel()
        editor.textView.setAccessibilityLabel("Encryption turn")  // testing runs only: never shown, not translated
        await Preferences.testingPause(.turn)
        editor.textView.setAccessibilityLabel(label)
    }

    @concurrent nonisolated private static func changedKey(of lock: NoteLock, to password: String) async throws
        -> NoteLock
    {
        try NoteCipher.changingPassword(of: lock, to: password)
    }

    /// More → Remove Encryption: the unlocked note is written in plain text again, its pictures as plain files under
    /// their own names; then the sealed copies no other note links are removed (ADR-0020).
    func removeEncryption() async {
        guard let store, let start = note, start.lock != nil else { return NSSound.beep() }
        let sealedCopies: [URL]?
        var writtenBack: [URL] = []  // the plain files unsealing wrote, taken away again if the note's write fails
        do {
            // The lock after hiding cannot come over the plain note while it is written, and a pin asked for meanwhile
            // does not seal it again with the old key.
            sealedCopies = try await editingTurn(in: store, otherwise: nil) { () -> [URL]? in
                guard var current = note, current.id == start.id, current.lock != nil else { return [] }
                let typed = editor.text
                // The plain files are written before any link names them; one that fails stops it here, with the
                // note still encrypted.
                let unsealed = try await Self.unsealLinks(in: typed, notesFolder: store.folder)
                writtenBack = unsealed.written
                current.body = unsealed.body
                let plain = try await store.removeEncryption(current)
                guard note?.id == plain.id else { return unsealed.sealedCopies }
                note = plain
                if unsealed.body != typed {
                    showAfresh(plain, replacing: typed)
                } else if plain.body != current.body {
                    await showMerged(plain, sent: current)
                }
                return unsealed.sealedCopies
            }
        } catch {
            // The note stays encrypted: its pictures written back go again, unless its plain text may still come back.
            let kept = await store.removeWrittenBack(writtenBack, of: start)
            reportError(
                String(localized: "Leaf could not remove the encryption"), error,
                detail: kept.isEmpty
                    ? nil
                    : String(
                        localized: "The note’s pictures were written back as plain files in Leaf’s attachments folder.")
            )
            return
        }
        guard let sealedCopies else { return }  // an edit could not be saved, or another notes folder opened
        // Not remembered: another encrypted note may carry the same key in a copied link, so its copy waits for it.
        _ = await store.removeOriginals(sealedCopies, keepingThoseNamedIn: { openTexts }, remembers: false)
    }

    // MARK: The card

    private func openEncryptCard(_ purpose: EncryptCardPurpose) {
        guard encryptCard == nil else { return }
        showMode(.editor)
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

    /// Closes the card and forgets what was typed on it. `returnsFocus` false leaves the keyboard alone.
    func closeEncryptCard(returnsFocus: Bool = true) {
        guard let card = encryptCard else { return }
        card.removeFromSuperview()
        encryptCard = nil
        lockModel.password = ""
        lockModel.verify = ""
        if returnsFocus, mode == .editor, isSheetShown { focusNoteContent() }
    }
}
