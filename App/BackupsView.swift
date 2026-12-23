// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

/// What Settings shows about backups and what its buttons do (ADR-0013). The sheet does the work: it saves the note
/// being written first, and opens the notes folder again after a restore.
@MainActor @Observable
final class BackupModel {
    /// A folder chosen in Settings, or empty for Leaf's own.
    var folderPath = Preferences.store.string(forKey: Preferences.backupFolderPath) ?? "" {
        didSet {
            Preferences.store.set(folderPath, forKey: Preferences.backupFolderPath)
            dailyFailure = nil  // it was about the folder before
            reload()
        }
    }
    private(set) var backups: [Backups.Backup] = []
    private(set) var isWorking = false
    /// The outcome of the last action, good or bad, shown under the backup rows.
    var message: String?
    var isListOpen = false
    /// The backup waiting for the owner's yes before a restore.
    var confirming: Backups.Backup?
    /// Why the last daily backup failed, until the sheet says so (`failureToShow`).
    @ObservationIgnored private var dailyFailure: String?

    @ObservationIgnored var onBackUp: (Backups.Reason) async throws -> Backups.Backup = { _ in
        throw CocoaError(.featureUnsupported)
    }
    @ObservationIgnored var onRestore: (Backups.Backup) async throws -> Backups.RestoreReport = { _ in
        throw CocoaError(.featureUnsupported)
    }
    /// Shows a folder in Finder, and the sheet steps aside as it does for other apps.
    @ObservationIgnored var onReveal: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }

    var folder: URL { folderPath.isEmpty ? Preferences.defaultBackupFolder : URL(filePath: folderPath) }

    init() {
        moveToDefaultFolderOnce()
    }

    /// Until 2026-10-06 backups went only into a folder the owner chose, often in Documents. Now Leaf has its own, in
    /// Application Support: a chosen folder on this disk hands its backups over once (a rename); a folder on another
    /// disk stays chosen, since it was put there to be safe from this one, and so does one not made yet.
    private func moveToDefaultFolderOnce() {
        let store = Preferences.store
        guard !store.bool(forKey: Preferences.backupsMovedToDefault) else { return }
        store.set(true, forKey: Preferences.backupsMovedToDefault)
        guard !folderPath.isEmpty,
            (try? Backups.move(from: URL(filePath: folderPath), to: Preferences.defaultBackupFolder)) == true
        else { return }
        folderPath = ""
        store.set("", forKey: Preferences.backupFolderPath)  // didSet does not run in init
    }

    func reload() {
        backups = Backups.list(in: folder)
    }

    /// Shows the folder in Finder, made first when no backup has been written there yet.
    func revealFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        onReveal(folder)
    }

    /// Makes the daily backup, when it is on and the newest one is a day old or there is none, quietly unless it
    /// fails.
    func backUpIfDue(now: Date = Date()) {
        // Not under a question either: the backup about to be restored may be the oldest, and would go.
        guard Preferences.store.bool(forKey: Preferences.dailyBackups), !isWorking, confirming == nil else { return }
        reload()
        if let last = backups.first, now.timeIntervalSince(last.created) < TimeInterval.day { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                _ = try await onBackUp(.daily)
                dailyFailure = nil
                reload()
            } catch {
                let reason = Self.describe(error)
                Log.app.error("Could not make the daily backup: \(reason, privacy: .private)")
                dailyFailure = reason
                message = String(localized: "Leaf could not make the daily backup: \(reason)")
            }
        }
    }

    /// Why the daily backup failed, once a day, for the sheet to say as it opens: the one background failure with an
    /// alert (CONVENTIONS.md CV-6.2). Nil when it did not fail, daily backups are off since, or the last alert is less
    /// than a day old.
    func failureToShow(now: Date = Date()) -> String? {
        guard Preferences.store.bool(forKey: Preferences.dailyBackups), let failure = dailyFailure else { return nil }
        if let shown = Preferences.store.object(forKey: Preferences.backupFailureShown) as? Date,
            now.timeIntervalSince(shown) < TimeInterval.day
        {
            return nil
        }
        Preferences.store.set(now, forKey: Preferences.backupFailureShown)
        dailyFailure = nil
        return failure
    }

    func backUpNow() {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        Task {
            defer { isWorking = false }
            do {
                let backup = try await onBackUp(.manual)
                dailyFailure = nil  // backups are made again
                reload()
                message = String(localized: "Backup made: \(Self.notes(backup.noteCount)).")
            } catch {
                message = String(localized: "Leaf could not make the backup: \(Self.describe(error))")
            }
        }
    }

    func restore(_ backup: Backups.Backup) {
        guard !isWorking else { return }
        confirming = nil
        isWorking = true
        message = nil
        Task {
            defer { isWorking = false }
            do {
                let report = try await onRestore(backup)
                reload()
                isListOpen = false
                message = Self.describe(report)
            } catch {
                message = String(localized: "Leaf could not restore the notes: \(Self.describe(error))")
            }
        }
    }

    static func describe(_ report: Backups.RestoreReport) -> String {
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

    private static func describe(_ error: any Error) -> String {
        if error is NotSavedFirst {
            return String(localized: "the note you are writing could not be saved first. Nothing was changed.")
        }
        if case Backups.BackupError.insideNotes = error {
            return String(localized: "the backup folder is inside the notes folder. Choose another one.")
        }
        return error.localizedDescription
    }
}

/// The note being written could not be saved, so a restore does not start: it could write over that text.
struct NotSavedFirst: Error {}

/// The backups in the backup folder, newest first, in a card over Settings: restore one, or show it in Finder.
struct BackupList: View {
    @Bindable var model: BackupModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconTile(systemImage: "clock.arrow.circlepath", colors: Look.Tile.backups)
                    Text("Restore from a Backup").font(.leafHeadline)
                    Spacer()
                    SoftIconButton(
                        systemImage: "xmark", label: "Close", size: Look.IconButtonSize.medium, action: dismiss
                    )
                    .accessibilityIdentifier("closeBackupsButton")
                }
                if let backup = model.confirming {
                    confirmation(backup)
                } else if model.backups.isEmpty {
                    Text("No backups in this folder yet.")
                        .foregroundStyle(Look.muted)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.backups, id: \.url) { row($0) }
                        }
                    }
                }
            }
            .font(.leafBody)
            .padding(16)
            .frame(maxWidth: 440, maxHeight: 520)
            .fixedSize(horizontal: false, vertical: true)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
            .padding(24)
        }
        .onExitCommand(perform: dismiss)
        .onAppear(perform: model.reload)
    }

    private func dismiss() {
        if model.confirming != nil {
            model.confirming = nil
        } else {
            model.isListOpen = false
        }
    }

    private func row(_ backup: Backups.Backup) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(backup.created.formatted(date: .abbreviated, time: .shortened))
                Text(Self.caption(backup)).font(.leafCaption).foregroundStyle(Look.muted)
            }
            Spacer(minLength: 8)
            SoftIconButton(
                systemImage: "folder", label: "Show in Finder", size: Look.IconButtonSize.medium, isBordered: false
            ) {
                model.onReveal(backup.url)
            }
            SoftTextButton(title: "Restore…") { model.confirming = backup }
                .accessibilityIdentifier("restoreBackupButton")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func confirmation(_ backup: Backups.Backup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Restore the notes from \(backup.created.formatted(date: .abbreviated, time: .shortened))?")
                .font(.leafTitle)
                .fixedSize(horizontal: false, vertical: true)
            Text(
                "Leaf first backs up your notes as they are now. Notes missing since then come back. A note changed since gets the backed-up text, and its newer text goes to the trash. Notes written since then stay as they are."
            )
            .foregroundStyle(Look.muted)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                SoftTextButton(title: "Cancel") { model.confirming = nil }
                SoftTextButton(title: "Restore", isProminent: true) { model.restore(backup) }
                    .accessibilityIdentifier("confirmRestoreButton")
            }
        }
    }

    private static func caption(_ backup: Backups.Backup) -> String {
        let why =
            switch backup.reason {
            case .daily: String(localized: "Daily")
            case .manual: String(localized: "Made by hand")
            case .beforeRestore: String(localized: "Before a restore")
            }
        return "\(why) · \(BackupModel.notes(backup.noteCount))"
    }
}
