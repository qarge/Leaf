// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// A stack in the trash (ADR-0014): the notebook's notes as a pile of cards, the top one naming the notebook.
struct StackTile: View {
    let stack: GalleryModel.Stack
    let outline: LinearGradient?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                IconTile(systemImage: "folder.fill", colors: [.cyan, .blue], size: 22)
                Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
            }
            Text("\(stack.notes.count) notes").font(.leafCaption).foregroundStyle(Look.muted)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(stack.notes.sorted { $0.modified > $1.modified }.prefix(3)) { note in
                    Text(verbatim: note.title).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            RelativeDateText(date: stack.stack.trashed)
        }
        .padding(14)
        .frame(width: GalleryView.tileSide, height: GalleryView.tileSide, alignment: .topLeading)
        .glassSurface(in: shape)
        .background {
            // Two more cards under it, askew, so it reads as a pile. Matte, not glass: glass shapes this close run
            // into one another, and into the next stack's.
            PaperCard(shape: shape).rotationEffect(.degrees(4)).offset(x: 4, y: 3)
            PaperCard(shape: shape).rotationEffect(.degrees(-3)).offset(x: -3, y: 4)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: 2.5) }
        }
    }
}

/// A stack in the list layout: a row with another card peeking out under it.
struct StackRow: View {
    let stack: GalleryModel.Stack
    let outline: LinearGradient?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        HStack(spacing: 8) {
            Image(systemName: "folder.fill").foregroundStyle(Look.teal)
            Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
            Text("\(stack.notes.count) notes").font(.leafCallout).foregroundStyle(Look.muted)
            Spacer(minLength: 8)
            RelativeDateText(date: stack.stack.trashed)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassSurface(in: shape)
        .background {
            PaperCard(shape: shape).padding(.horizontal, 10).offset(y: 5)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: 2.5) }
        }
        .padding(.bottom, 5)
    }
}

/// A stack opened from the trash: which of its notes go back, and where, or which go for good.
struct StackCard: View {
    let model: GalleryModel
    let choice: GalleryModel.StackChoice

    var body: some View {
        let stack = choice.stack
        let notes = stack.notes.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let chosen = notes.filter { choice.chosen.contains($0.url) }
        let everything = chosen.count == notes.count
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconTile(systemImage: "folder.fill", colors: [.cyan, .blue])
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
                        Text("\(notes.count) notes").font(.leafCaption).foregroundStyle(Look.muted)
                    }
                    Spacer()
                    GlassTextButton(title: everything ? "Select None" : "Select All") {
                        model.stackChoice?.chosen = everything ? [] : Set(notes.map(\.url))
                    }
                }
                // A short list as it is; a long one scrolls.
                Group {
                    if notes.count <= 8 {
                        list(notes)
                    } else {
                        ScrollView { list(notes) }.frame(height: 240)
                    }
                }
                .softInset(in: RoundedRectangle(cornerRadius: 12))
                Text("Put them back").font(.leafBody.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    RoundCheck(
                        title: Text("Into “\(stack.stack.name)”"), icon: "folder",
                        state: choice.intoNotebook ? .all : .none
                    ) { model.stackChoice?.intoNotebook = true }
                    .accessibilityIdentifier("intoNotebookChoice")
                    RoundCheck(
                        title: Text("Into All Notes"), icon: "tray.full", state: choice.intoNotebook ? .none : .all
                    ) { model.stackChoice?.intoNotebook = false }
                    .accessibilityIdentifier("intoAllNotesChoice")
                }
                HStack(spacing: 10) {
                    GlassTextButton(title: "Delete Forever…", role: .destructive) {
                        model.confirmation = .deleteForever(chosen)
                    }
                    .disabled(chosen.isEmpty)
                    Spacer()
                    GlassTextButton(title: "Cancel", action: close)
                    GlassTextButton(title: "Restore \(chosen.count) Notes", prominent: true) {
                        close()
                        model.onRestoreNotes(chosen, choice.intoNotebook)
                    }
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("restoreChosenButton")
                }
            }
            .font(.leafBody)
            .padding(16)
            .frame(maxWidth: 420)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
            .padding(24)
        }
        .onExitCommand(perform: close)
        .accessibilityIdentifier("stackCard")
    }

    private func list(_ notes: [NoteSummary]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(notes) { note in
                let isChosen = choice.chosen.contains(note.url)
                RoundCheck(title: Text(verbatim: note.title), icon: "doc.text", state: isChosen ? .all : .none) {
                    if isChosen {
                        model.stackChoice?.chosen.remove(note.url)
                    } else {
                        model.stackChoice?.chosen.insert(note.url)
                    }
                }
            }
        }
        .padding(4)
    }

    private func close() { model.stackChoice = nil }
}

/// A plain card under a stack's top one: the soft surface, lit from the top, with a faint edge.
private struct PaperCard: View {
    let shape: RoundedRectangle

    var body: some View {
        shape.fill(Look.softFill)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .shadow(color: Look.softShade, radius: 3, y: 1.5)
    }
}
