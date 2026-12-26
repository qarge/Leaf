// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// A stack opened from the trash: which of its notes go back, and where, or which go for good.
struct StackCardView: View {
    /// The most notes a list shows without scrolling, and a longer one's height, in points: about as many.
    private static let shownNotes = 8
    private static let listHeight: CGFloat = 240

    /// Restores, deletes and closes.
    @Bindable var model: GalleryModel
    /// The stack, and which of its notes have a check.
    let choice: GalleryModel.StackChoice

    var body: some View {
        let stack = choice.stack
        let notes = stack.notes.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let chosen = notes.filter { choice.chosen.contains($0.url) }
        OverlayCard(
            kind: .panel, systemImage: "folder.fill", colors: Look.Tile.notebook,
            title: Text(verbatim: stack.stack.name),
            onCancel: dismiss
        ) {
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                RoundCheck(
                    title: Text("Select All"),
                    state: chosen.count == notes.count ? .all : chosen.isEmpty ? .none : .some
                ) {
                    model.stackChoice?.chosen = chosen.count == notes.count ? [] : Set(notes.map(\.url))
                }
                Divider().padding(.horizontal, Look.Space.m)
                // A short list as it is; a long one scrolls.
                if notes.count <= Self.shownNotes {
                    NoteChecks(model: model, notes: notes, chosen: choice.chosen)
                } else {
                    ScrollView { NoteChecks(model: model, notes: notes, chosen: choice.chosen) }.frame(
                        height: Self.listHeight)
                }
            }
            .padding(Look.Space.xs)
            .softInset(in: RoundedRectangle(cornerRadius: Look.Radius.medium))
            SettingRow("Put them back") {
                SoftSegments(
                    selection: $model.returnsStackToNotebook,
                    segments: [
                        .init(value: true, systemImage: "folder", label: "Its Notebook"),
                        .init(value: false, systemImage: "tray.full", label: "All Notes"),
                    ],
                    showsLabels: true)
            }
        } actions: {
            SoftTextButton(title: "Delete Forever…", role: .destructive) {
                model.confirmation = .deleteForever(chosen)
            }
            .disabled(chosen.isEmpty)
            SoftTextButton(title: "Restore \(chosen.count) Notes", isProminent: true) {
                dismiss()
                model.onRestoreNotes(chosen, choice.returnsToNotebook)
            }
            .disabled(chosen.isEmpty)
            .accessibilityIdentifier("restoreChosenButton")
        }
        .onExitCommand(perform: dismiss)
        .accessibilityIdentifier("stackCard")
    }

    private func dismiss() { model.stackChoice = nil }
}

/// The stack's notes, each chosen or not by a round check.
private struct NoteChecks: View {
    let model: GalleryModel
    let notes: [NoteSummary]
    let chosen: Set<URL>

    var body: some View {
        VStack(alignment: .leading, spacing: Look.Space.xxs) {
            ForEach(notes) { note in
                let isSelected = chosen.contains(note.url)
                RoundCheck(title: Text(verbatim: note.title), systemImage: "doc.text", state: isSelected ? .all : .none)
                {
                    if isSelected {
                        model.stackChoice?.chosen.remove(note.url)
                    } else {
                        model.stackChoice?.chosen.insert(note.url)
                    }
                }
            }
        }
    }
}
