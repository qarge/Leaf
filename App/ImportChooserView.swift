// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The notes found for import, by folder, each with a check: a folder's check takes all its notes. Import brings in
/// the checked ones.
struct ImportChooserView: View {
    @Bindable var model: ImportModel

    var body: some View {
        if let choice = model.choice {
            let count = choice.chosen.count
            let everything = count == choice.candidates.count
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Choose what to import").font(.leafHeadline)
                    Spacer()
                    SoftTextButton(title: everything ? "Select None" : "Select All") {
                        model.choice?.chosen = everything ? [] : Set(choice.candidates.map(\.id))
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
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
                                .padding(.leading, 24)
                            }
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 280)
                .softInset(in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 10) {
                    Spacer()
                    SoftTextButton(title: "Cancel") { model.choice = nil }
                        .keyboardShortcut(.cancelAction)
                    SoftTextButton(title: "Import \(count) Notes", isProminent: true, action: model.importChosen)
                        // Return, since an import only adds a notebook, which can go to the trash (DS-3.7).
                        .keyboardShortcut(.defaultAction)
                        .disabled(count == 0)
                        .accessibilityIdentifier("importChosenButton")
                }
            }
            .accessibilityIdentifier("importChooser")
        }
    }
}
