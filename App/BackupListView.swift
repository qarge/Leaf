// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// The backups in the backup folder, newest first, on a panel over Settings (DS-3.7): a press on one asks to restore
/// the notes from it, and the folder at its end shows it in Finder. The question takes the panel's place until it is
/// answered.
struct BackupListView: View {
    /// The backups and what is done with them.
    @Bindable var model: BackupModel

    var body: some View {
        Group {
            if let backup = model.confirming {
                OverlayCard(
                    kind: .question, systemImage: "clock.arrow.circlepath", colors: Look.Tile.backups,
                    title: Text(
                        "Restore the notes from \(backup.created.formatted(date: .abbreviated, time: .shortened))?"),
                    detail: Text(
                        "Leaf first backs up your notes as they are now. Notes missing since then come back. A note changed since gets the backed-up text, and its newer text goes to the trash. Notes written since then stay as they are."
                    ),
                    onCancel: backToList
                ) {
                } actions: {
                    SoftTextButton(title: "Restore", isProminent: true) { model.restore(backup) }
                        // Return: the notes as they are now are backed up first, so the restore can be undone (DS-3.7).
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("confirmRestoreButton")
                }
            } else {
                OverlayCard(
                    panel: Text("Restore from a Backup"), systemImage: "clock.arrow.circlepath",
                    colors: Look.Tile.backups, onCancel: dismiss
                ) {
                    if model.backups.isEmpty {
                        Text("No backups in this folder yet.")
                            .foregroundStyle(Look.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Look.Space.xxxl)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                                ForEach(model.backups, id: \.url) { BackupRow(model: model, backup: $0) }
                            }
                        }
                    }
                }
            }
        }
        .onAppear(perform: model.reload)
    }

    /// Cancel on the question: the list again.
    private func backToList() { model.confirming = nil }

    private func dismiss() { model.isListOpen = false }
}

/// One backup on the list: when it was made, then why and how many notes it holds. A press asks to restore from it;
/// Show in Finder lies over its end.
private struct BackupRow: View {
    /// The room the row keeps for the button over its end, in points, as the places menu's notebooks do.
    private static let buttonRoom: CGFloat = 14

    let model: BackupModel
    let backup: Backups.Backup
    /// The pointer is on Show in Finder, so the row stays lit around it.
    @State private var isButtonHovered = false

    var body: some View {
        MenuRow(
            title: Text(backup.created.formatted(date: .abbreviated, time: .shortened)),
            detail: Text("\(reason) · \(BackupModel.notes(backup.noteCount))"),
            accessory: .room(Self.buttonRoom), isLit: isButtonHovered, keepsIconRoom: false
        ) {
            model.confirming = backup
        }
        .accessibilityIdentifier("restoreBackupButton")
        .overlay(alignment: .trailing) {
            SoftIconButton(
                systemImage: Look.Symbol.finder, label: "Show in Finder", size: Look.IconButtonSize.small,
                isBordered: false
            ) {
                model.onReveal(backup.url)
            }
            .padding(.trailing, Look.Space.xs)
            .onHover { isButtonHovered = $0 }
        }
    }

    private var reason: String {
        switch backup.reason {
        case .daily: String(localized: "Daily")
        case .manual: String(localized: "Made by hand")
        case .beforeRestore: String(localized: "Before a restore")
        }
    }
}
