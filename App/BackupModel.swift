// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

/// What Settings shows about backups and what its buttons do (ADR-0013). The sheet does the work: it saves the note
/// being written first, and opens the notes folder again after a restore.
@Observable
final class BackupModel {
    /// What the last action came to, for the line under the backup rows.
    struct Message {
        /// The words.
        let text: String
        /// Leaf could not do it, or would not.
        var isError = false
        /// It is about the daily backup, so the next one that works takes it away.
        var isDaily = false
        /// The folder could not be made for Show in Finder, so the next one that works takes it away.
        var isAboutFolder = false
    }

    /// A folder chosen in Settings, or empty for Leaf's own.
    private(set) var folderPath = Preferences.store.string(forKey: Preferences.backupFolderPath) ?? "" {
        didSet {
            Preferences.store.set(folderPath, forKey: Preferences.backupFolderPath)
            dailyFailure = nil  // it was about the folder before
            reload()
        }
    }
    /// The finished backups in `folder`, newest first.
    private(set) var backups: [Backups.Backup] = []
    /// A backup or a restore is under way; no other starts meanwhile.
    private(set) var isWorking = false
    /// A restore is under way: it opens the notes folder anew when it ends, also after its list has closed.
    private(set) var isRestoring = false
    /// The outcome of the last action, good or bad, shown under the backup rows.
    private(set) var message: Message?
    /// The list of backups shows over Settings.
    var isListOpen = false
    /// The backup waiting for the owner's yes before a restore.
    var confirming: Backups.Backup?
    /// Why the last daily backup failed, until the sheet says so (`failureToShow`).
    @ObservationIgnored private var dailyFailure: String?

    /// Saves the note being written and backs up the notes; the sheet sets it once the notes folder is open.
    @ObservationIgnored var onBackUp: (Backups.Reason) async throws -> Backups.Backup = { _ in
        throw SheetError.noNotesFolder
    }
    /// Saves the note being written and restores the notes from a backup; the sheet sets it with `onBackUp`.
    @ObservationIgnored var onRestore: (Backups.Backup) async throws -> Backups.RestoreReport = { _ in
        throw SheetError.noNotesFolder
    }
    /// Shows a folder in Finder, and the sheet steps aside as it does for other apps.
    @ObservationIgnored var onReveal: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }

    /// Hands the backups over from an old default folder, once.
    init() {
        moveToDefaultFolderOnce()
    }

    // MARK: The folder

    /// Where the backups go: the folder chosen, or Leaf's own.
    var folder: URL { folderPath.isEmpty ? Preferences.defaultBackupFolder : URL(filePath: folderPath) }

    /// Keeps the backups in `url` from now on, unless it lies in one of `noteFolders`: backups would copy themselves.
    func useFolder(_ url: URL, outside noteFolders: [URL]) {
        if noteFolders.contains(where: { url.isInside($0) }) {
            message = Message(
                text: String(
                    localized:
                        "That folder is inside your notes. Choose one outside them, or backups would copy themselves."),
                isError: true)
            return
        }
        message = nil
        folderPath = url.path
        backUpIfDue()  // only when daily backups are on
    }

    /// Goes back to Leaf's own folder.
    func useDefaultFolder() {
        message = nil
        folderPath = ""
    }

    /// Reads the list of backups again.
    func reload() {
        backups = Backups.list(in: folder)
    }

    /// Shows the folder in Finder, made first when no backup has been written there yet.
    func revealFolder() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            Log.backups.error("Could not make the backup folder: \(error.localizedDescription, privacy: .private)")
            message = Message(
                text: String(localized: "Leaf could not make the backup folder: \(error.localizedDescription)"),
                isError: true, isAboutFolder: true)
            return
        }
        if message?.isAboutFolder == true { message = nil }
        onReveal(folder)
    }

    /// Until 2026-10-06 backups went only into a folder the owner chose, often in Documents. Now Leaf has its own, in
    /// Application Support: a chosen folder on this disk hands its backups over once (a rename); a folder on another
    /// disk stays chosen, since it was put there to be safe from this one, and so does one not made yet.
    private func moveToDefaultFolderOnce() {
        let store = Preferences.store
        guard !store.bool(forKey: Preferences.backupsMovedToDefault) else { return }
        store.set(true, forKey: Preferences.backupsMovedToDefault)
        guard !folderPath.isEmpty else { return }
        let old = URL(filePath: folderPath)
        let moved = (try? Backups.move(from: old, to: Preferences.defaultBackupFolder)) == true  // or it stays chosen
        guard moved else { return }
        folderPath = ""
        store.set("", forKey: Preferences.backupFolderPath)  // didSet does not run in init
    }

    // MARK: Backing up

    /// Makes the daily backup, when it is on and the newest one is a day old or there is none, quietly unless it
    /// fails.
    func backUpIfDue(now: Date = Date()) {
        // Not under the list either: the backup about to be restored may be the oldest, and would go.
        guard Preferences.isOn(Preferences.dailyBackups, byDefault: Preferences.backsUpDailyByDefault), !isWorking,
            !isListOpen
        else { return }
        reload()
        if let last = backups.first, now.timeIntervalSince(last.created) < TimeInterval.day { return }
        isWorking = true
        let folder = folder
        // The backup writes, so nothing cancels it, and it keeps the model until it is done (CV-7.6).
        Task { [weak self] in
            guard let self else { return }
            defer { isWorking = false }
            do {
                _ = try await onBackUp(.daily)
                // Another folder chosen meanwhile has its own outcome to show (`folderPath`'s didSet).
                guard self.folder == folder else { return }
                dailyFailure = nil
                if message?.isDaily == true { message = nil }
                reload()
            } catch {
                let reason = error.localizedDescription
                Log.backups.error("Could not make the daily backup: \(reason, privacy: .private)")
                guard self.folder == folder else { return }
                dailyFailure = reason
                message = Message(
                    text: String(localized: "Leaf could not make the daily backup: \(reason)"), isError: true,
                    isDaily: true)
            }
        }
    }

    /// Why the daily backup failed, once a day, for the sheet to say as it opens: the one background failure with an
    /// alert (CONVENTIONS.md CV-6.2). Nil when it did not fail, daily backups are off since, or the last alert is less
    /// than a day old.
    func failureToShow(now: Date = Date()) -> String? {
        guard Preferences.isOn(Preferences.dailyBackups, byDefault: Preferences.backsUpDailyByDefault),
            let failure = dailyFailure
        else { return nil }
        if let shown = Preferences.store.object(forKey: Preferences.backupFailureShown) as? Date,
            now.timeIntervalSince(shown) < TimeInterval.day
        {
            return nil
        }
        Preferences.store.set(now, forKey: Preferences.backupFailureShown)
        dailyFailure = nil
        return failure
    }

    /// Back Up Now: a backup at once, its outcome shown under the rows.
    func backUpNow() {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        Task { [weak self] in
            guard let self else { return }
            defer { isWorking = false }
            do {
                let backup = try await onBackUp(.manual)
                dailyFailure = nil  // backups are made again
                reload()
                message = Message(text: String(localized: "Backup made: \(Self.notes(backup.noteCount))."))
            } catch {
                Log.backups.error("Could not make the backup: \(error.localizedDescription, privacy: .private)")
                message = Message(
                    text: String(localized: "Leaf could not make the backup: \(error.localizedDescription)"),
                    isError: true)
            }
        }
    }

    /// Restores the notes from `backup`, once the question was answered with yes.
    func restore(_ backup: Backups.Backup) {
        guard !isWorking else { return }
        confirming = nil
        isWorking = true
        isRestoring = true
        message = nil
        Task { [weak self] in
            guard let self else { return }
            defer {
                isWorking = false
                isRestoring = false
                isListOpen = false  // the message is under it
            }
            do {
                let report = try await onRestore(backup)
                reload()
                message = Message(text: Self.summary(of: report))
            } catch {
                Log.backups.error("Could not restore the notes: \(error.localizedDescription, privacy: .private)")
                message = Message(
                    text: String(localized: "Leaf could not restore the notes: \(error.localizedDescription)"),
                    isError: true)
            }
        }
    }

    /// What a restore did, in words: how many notes came back and how many were replaced.
    private static func summary(of report: Backups.RestoreReport) -> String {
        if report.restored == 0, report.replaced == 0 {
            return String(localized: "Nothing to restore: your notes already match that backup.")
        }
        return String(
            localized:
                "Restored. Came back: \(report.restored). Replaced: \(report.replaced), and their newer text is in the trash."
        )
    }

    /// "1 note", "12 notes", with the plural forms of each language.
    static func notes(_ count: Int) -> String { String(localized: "\(count) notes") }
}
