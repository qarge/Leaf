// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A stack in the trash (ADR-0014): the notebook's notes as a pile of cards, the top one naming the notebook.
struct StackTile: View {
    /// How far the first card under the top one is turned.
    private static let firstTurn = Angle.degrees(4)
    /// How far the first card is moved, in points.
    private static let firstShift = CGSize(width: 4, height: 3)
    /// How far the second card is turned.
    private static let secondTurn = Angle.degrees(-3)
    /// How far the second card is moved, in points.
    private static let secondShift = CGSize(width: -3, height: 4)
    /// How many of its notes it names, the newest first.
    private static let namedNotes = 3

    /// The notebook's notes in the trash.
    let stack: GalleryModel.Stack
    /// The chosen stack's outline; none for the others.
    let outline: LinearGradient?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.Radius.large)
        VStack(alignment: .leading, spacing: Look.Space.s) {
            HStack(spacing: Look.Space.s) {
                IconTile(systemImage: "folder.fill", colors: Look.Tile.notebook, size: Look.TileSize.small)
                Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
            }
            Text("\(stack.notes.count) notes").font(.leafCaption).foregroundStyle(Look.muted)
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                ForEach(stack.notes.sorted { $0.modified > $1.modified }.prefix(Self.namedNotes)) { note in
                    Text(verbatim: note.title).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            RelativeDateText(date: stack.stack.trashed, alignment: .leading)
        }
        .padding(Look.Space.xl)
        .frame(width: GalleryView.tileSide, height: GalleryView.tileSide, alignment: .topLeading)
        .glassSurface(in: shape)
        .background {
            // Two more cards under it, askew, so it reads as a pile: raised soft surfaces, not glass, since glass
            // shapes this close run into one another, and into the next stack's.
            RaisedFill(shape: shape).rotationEffect(Self.firstTurn).offset(Self.firstShift)
            RaisedFill(shape: shape).rotationEffect(Self.secondTurn).offset(Self.secondShift)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: Look.Stroke.ring) }
        }
    }
}
