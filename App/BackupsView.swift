// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import SwiftUI

/// What Settings shows about backups and what its buttons do (ADR-0013). The sheet does the work: it saves the note
/// being written first, and opens the notes folder again after a restore.
@MainActor @Observable
final class BackupModel {
    /// The chosen folder; there are no backups until there is one.
    var folderPath = Preferences.store.string(forKey: Preferences.backupFolderPath) ?? "" {
        didSet {
            Preferences.store.set(folderPath, forKey: Preferences.backupFolderPath)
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

    @ObservationIgnored var onBackUp: (Backups.Reason) async throws -> Backups.Backup = { _ in
        throw CocoaError(.featureUnsupported)
    }
    @ObservationIgnored var onRestore: (Backups.Backup) async throws -> Backups.RestoreReport = { _ in
        throw CocoaError(.featureUnsupported)
    }

    var folder: URL? { folderPath.isEmpty ? nil : URL(filePath: folderPath) }

    func reload() {
        backups = folder.map { Backups.list(in: $0) } ?? []
    }

    /// Makes the daily backup when the newest one is a day old or there is none, quietly unless it fails.
    func backUpIfDue(now: Date = Date()) {
        guard folder != nil, !isWorking else { return }
        reload()
        if let last = backups.first, now.timeIntervalSince(last.created) < 86_400 { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                _ = try await onBackUp(.daily)
                reload()
            } catch {
                message = String(localized: "Leaf could not make the daily backup: \(Self.describe(error))")
            }
        }
    }

    func backUpNow() {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        Task {
            defer { isWorking = false }
            do {
                let backup = try await onBackUp(.manual)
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

/// The backups in the chosen folder, newest first, in a card over Settings: restore one, or show it in Finder.
struct BackupList: View {
    @Bindable var model: BackupModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconTile(systemImage: "clock.arrow.circlepath", colors: [.green, .teal])
                    Text("Restore from a Backup").font(.leafHeadline)
                    Spacer()
                    GlassIconButton(systemImage: "xmark", label: "Close", size: 26, action: dismiss)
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
            GlassIconButton(systemImage: "folder", label: "Show in Finder", size: 26, bordered: false) {
                NSWorkspace.shared.activateFileViewerSelecting([backup.url])
            }
            GlassTextButton(title: "Restore…") { model.confirming = backup }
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
                GlassTextButton(title: "Cancel") { model.confirming = nil }
                GlassTextButton(title: "Restore", prominent: true) { model.restore(backup) }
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
