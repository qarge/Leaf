// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A stack in the list layout: a row with another card peeking out under it.
struct StackRow: View {
    /// How much narrower the card under the row is at each side, in points.
    private static let cardInset: CGFloat = 10
    /// How far the card under the row peeks out below it, in points.
    private static let cardDrop: CGFloat = 5

    /// The notebook's notes in the trash.
    let stack: GalleryModel.Stack
    /// The chosen stack's outline; none for the others.
    let outline: LinearGradient?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.Radius.medium)
        HStack(spacing: Look.Space.m) {
            Image(systemName: "folder.fill").font(.leafIcon).foregroundStyle(Look.accent)
            Text(verbatim: stack.stack.name).font(.leafHeadline).lineLimit(1)
            Text("\(stack.notes.count) notes").font(.leafCallout).foregroundStyle(Look.muted)
            Spacer(minLength: Look.Space.m)
            RelativeDateText(date: stack.stack.trashed)
        }
        .padding(.horizontal, Look.Space.xl)
        .padding(.vertical, Look.Space.l)
        .glassSurface(in: shape)
        .background {
            RaisedFill(shape: shape).padding(.horizontal, Self.cardInset).offset(y: Self.cardDrop)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: Look.Stroke.ring) }
        }
        .padding(.bottom, Self.cardDrop)  // room for the card under it
    }
}
