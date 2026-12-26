// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The notes found for import, by folder, each with a check, on a panel over Settings (DS-3.7): a folder's check takes
/// all its notes, and Import brings in the checked ones. Esc is the panel's ×; Return imports, since an import only
/// adds a notebook, which can go to the trash. Over Settings, its keys never reach a field or a card behind it.
struct ImportChooserView: View {
    /// The notes found and which of them are chosen.
    @Bindable var model: ImportModel

    var body: some View {
        if let choice = model.choice {
            let count = choice.chosen.count
            let isAllChosen = count == choice.candidates.count
            OverlayCard(
                kind: .panel, systemImage: "square.and.arrow.down.fill", colors: Look.Tile.importing,
                title: Text("Choose What to Import"), onCancel: dismiss
            ) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Look.Space.xxs) {
                        ForEach(choice.folders, id: \.name) { folder in
                            let ids = Set(folder.notes.map(\.id))
                            let chosen = ids.intersection(choice.chosen).count
                            RoundCheck(
                                title: Text(verbatim: folder.name).fontWeight(.semibold),
                                systemImage: "folder",
                                state: chosen == ids.count ? .all : chosen == 0 ? .none : .some
                            ) {
                                if chosen == ids.count {
                                    model.choice?.chosen.subtract(ids)
                                } else {
                                    model.choice?.chosen.formUnion(ids)
                                }
                            }
                            ForEach(folder.notes) { note in
                                RoundCheck(
                                    title: Text(verbatim: note.title), systemImage: "doc.text",
                                    state: choice.chosen.contains(note.id) ? .all : .none
                                ) {
                                    if choice.chosen.contains(note.id) {
                                        model.choice?.chosen.remove(note.id)
                                    } else {
                                        model.choice?.chosen.insert(note.id)
                                    }
                                }
                                .padding(.leading, Look.Space.xxxl)
                            }
                        }
                    }
                }
            } actions: {
                SoftTextButton(title: isAllChosen ? "Select None" : "Select All") {
                    model.choice?.chosen = isAllChosen ? [] : Set(choice.candidates.map(\.id))
                }
                SoftTextButton(title: "Import \(count) Notes", isProminent: true, action: model.importChosen)
                    .keyboardShortcut(.defaultAction)
                    .disabled(count == 0)
                    .accessibilityIdentifier("importChosenButton")
            }
            .accessibilityIdentifier("importChooser")
        }
    }

    private func dismiss() { model.choice = nil }
}
