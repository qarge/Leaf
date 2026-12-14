// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// The backups in the backup folder, newest first, in a card over Settings: restore one, or show it in Finder.
struct BackupListView: View {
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
