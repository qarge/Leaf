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
    /// A reason Leaf gives in words of its own, shown by `reportError`.
    struct Explanation: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    /// Any failure other than saving the text: says what did not happen, and never blocks later alerts, which
    /// the save alert does until a save succeeds (audit AP-2).
    func reportError(_ title: String, _ error: any Error) {
        Log.app.error("\(title, privacy: .public): \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        if sheetShown {
            alert.beginSheetModal(for: panel)
        } else {
            runModalWhileHidden(alert)
        }
    }

    /// An alert while the sheet is hidden needs Leaf active; afterwards Leaf steps aside again, so the keyboard
    /// goes back to the app the user was in (audit AP-8).
    private func runModalWhileHidden(_ alert: NSAlert) {
        NSApp.activate()
        alert.runModal()
        if !sheetShown { NSApp.hide(nil) }
    }

    func reportSaveError(_ error: any Error) {
        Log.app.error("Save failed: \(error.localizedDescription, privacy: .private)")
        guard !isShowingSaveError else { return }
        isShowingSaveError = true
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not save your note")
        alert.informativeText = String(
            localized:
                "Your text is kept in the recovery journal, and Leaf will keep trying to save it. \(error.localizedDescription)"
        )
        if sheetShown {
            alert.beginSheetModal(for: panel)
        } else {
            runModalWhileHidden(alert)
        }
    }

    func reportOpenError(_ error: any Error, url: URL) {
        Log.app.error("Open failed: \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not open the note")
        alert.informativeText =
            if case NoteStoreError.notUTF8 = error {
                String(localized: "This file is not UTF-8 text, so Leaf leaves it untouched.")
            } else {
                error.localizedDescription
            }
        alert.beginSheetModal(for: panel)
    }

    func showRecoveryFailedAlert() {
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not restore unsaved text yet")
        alert.informativeText = String(
            localized:
                "Some text that had not been saved when Leaf last quit could not be written back, because the notes folder could not be read or written. It is kept safe, and Leaf will try again at the next launch."
        )
        runModalWhileHidden(alert)
    }

    func showRecoveryAlert() {
        let alert = NSAlert()
        alert.window.sharingType = panel.sharingType  // hidden from capture like the sheet
        alert.messageText = String(localized: "Leaf recovered unsaved text")
        alert.informativeText = String(
            localized:
                "Some text had not been saved when Leaf last quit, and it has been restored. If the note had changed in the meantime, your text was saved as a separate note marked “conflict”."
        )
        runModalWhileHidden(alert)
    }
}
