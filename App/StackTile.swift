// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A stack in the trash (ADR-0014): the notebook's notes as a pile of cards, the top one naming the notebook.
struct StackTile: View {
    let stack: GalleryModel.Stack
    let outline: LinearGradient?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                IconTile(systemImage: "folder.fill", colors: Look.Tile.notebook, size: Look.TileSize.small)
                Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
            }
            Text("\(stack.notes.count) notes").font(.leafCaption).foregroundStyle(Look.muted)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(stack.notes.sorted { $0.modified > $1.modified }.prefix(3)) { note in
                    Text(verbatim: note.title).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            RelativeDateText(date: stack.stack.trashed, alignment: .leading)
        }
        .padding(14)
        .frame(width: GalleryView.tileSide, height: GalleryView.tileSide, alignment: .topLeading)
        .glassSurface(in: shape)
        .background {
            // Two more cards under it, askew, so it reads as a pile: raised soft surfaces, not glass, since glass
            // shapes this close run into one another, and into the next stack's.
            RaisedFill(shape: shape).rotationEffect(.degrees(4)).offset(x: 4, y: 3)
            RaisedFill(shape: shape).rotationEffect(.degrees(-3)).offset(x: -3, y: 4)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: 2.5) }
        }
    }
}
