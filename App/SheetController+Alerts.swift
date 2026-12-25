// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// Errors and recovery reports.
extension SheetController {
    /// Any failure other than saving the text: says what did not happen, and never blocks later alerts, which
    /// the save alert does until a save succeeds (audit AP-2). `detail` says what the failure left behind.
    func reportError(_ title: String, _ error: any Error, detail: String? = nil) {
        Log.sheet.error(
            "Could not carry out an action (\(title, privacy: .private)): \(error.localizedDescription, privacy: .private)"
        )
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = [error.localizedDescription, detail].compactMap(\.self).joined(separator: "\n\n")
        presentAlert(alert)
    }

    /// Shows an alert on the sheet while it is up. While the sheet is hidden, the alert comes on its own once the
    /// current work is done, so it never holds up its caller, and alerts that arrive meanwhile wait their turn.
    /// Afterwards the keyboard goes back to the app the user was in (audit AP-8); hiding Leaf for that hid the notes'
    /// own windows too (AP-9, AP-11). A question hands the button pressed to `answer` (CV-6.5). One that must stay up
    /// whatever happens to the sheet (`isOnSheet` false: the quit question) comes on its own, as with the sheet hidden:
    /// on the sheet, an outside click would hide it with the sheet, and Leaf would wait for an answer it no longer
    /// shows.
    func presentAlert(_ alert: NSAlert, isOnSheet: Bool = true, answer: ((NSApplication.ModalResponse) -> Void)? = nil)
    {
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        guard !isSheetShown || !isOnSheet else { return alert.beginSheetModal(for: panel, completionHandler: answer) }
        waitingAlerts.append((alert, answer))
        // From the run loop, not the main queue: an alert run inside a main-queue block holds that serial queue, and
        // with it all main-actor work (saves, opening notes), until it is answered. The modal panel mode too: while
        // Leaf waits to quit, the run loop runs in it only. Not while a menu is tracked.
        if waitingAlerts.count == 1 {
            RunLoop.main.perform(inModes: [.default, .modalPanel]) { [weak self] in
                MainActor.assumeIsolated { self?.showWaitingAlerts() }
            }
        }
    }

    private func showWaitingAlerts() {
        let previous = NSWorkspace.shared.frontmostApplication
        NSApp.activate()  // an alert of its own needs Leaf active
        var answers: [() -> Void] = []
        while let waiting = waitingAlerts.first {
            let response = waiting.alert.runModal()
            waitingAlerts.removeFirst()
            if let answer = waiting.answer { answers.append { answer(response) } }
        }
        if !isSheetShown, let previous, previous != .current { previous.activate(from: .current, options: []) }
        // After the keyboard went back: an app an answer opens (a link followed) stays in front.
        for answer in answers { answer() }
    }

    /// Says that the note `id` could not be saved: once, until a save of it goes well again.
    func reportSaveError(_ error: any Error, of id: UUID?) {
        Log.storage.error("Could not save the note: \(error.localizedDescription, privacy: .private)")
        guard notesNotSaved.insert(id).inserted else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not save the note")
        alert.informativeText = String(
            localized:
                "Your text is kept in the recovery journal, and Leaf will keep trying to save it. \(error.localizedDescription)"
        )
        presentAlert(alert)
    }

    /// Says that the note at `url` could not be opened, and why.
    func reportOpenError(_ error: any Error, url: URL) {
        Log.storage.error("Could not open the note: \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not open the note")
        alert.informativeText = error.localizedDescription
        presentAlert(alert)
    }

    /// macOS refused Leaf's notifications: an ad-hoc build gets no prompt, only a switch in System Settings (the spike
    /// of 2026-10-15). Said once per run, the first time reminders need them.
    func showNotificationsOffAlert() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Reminders cannot show")
        alert.informativeText = String(
            localized:
                "Turn on notifications for Leaf in System Settings → Notifications, and your reminders will show."
        )
        presentAlert(alert)
    }

    /// A notebook went, but its folder stays because it holds other files: where its notes are, and why the folder
    /// is still there. A notice, not a failure.
    func showFolderKeptAlert(hasTrashedNotes: Bool) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText =
            hasTrashedNotes
            ? String(localized: "The notes are in the trash") : String(localized: "The notes are in All Notes")
        alert.informativeText = String(
            localized: "The folder stays in the notes folder, because it holds other files.")
        presentAlert(alert)
    }

    /// The daily backup failed (`BackupModel.failureToShow`): said as the sheet opens, once a day.
    func showBackupFailedAlert(_ reason: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not make the daily backup")
        alert.informativeText = String(
            localized: "No backup was made: \(reason)", comment: "The daily backup failed; the argument is why")
        presentAlert(alert)
    }

    /// Text from the recovery journal could not be written back at launch: it waits, safe, for the next one.
    func reportRecoveryError() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not restore unsaved text yet")
        alert.informativeText = String(
            localized:
                "Some text that had not been saved when Leaf last quit could not be written back, because the notes folder or Leaf’s own folder could not be read or written. It is kept safe, and Leaf will try again at the next launch."
        )
        presentAlert(alert)
    }

    /// Says that text from the recovery journal was written back at launch.
    func showRecoveryAlert() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Leaf recovered unsaved text")
        alert.informativeText = String(
            localized:
                "Some text had not been saved when Leaf last quit, and it has been restored. If the note had changed in the meantime, your text was saved as a separate note marked “conflict”."
        )
        presentAlert(alert)
    }
}
