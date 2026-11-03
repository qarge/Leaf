// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A stack in the list layout: a row with another card peeking out under it.
struct StackRow: View {
    let stack: GalleryModel.Stack
    let outline: LinearGradient?

    /// How much narrower the card under the row is at each side, in points.
    private static let cardInset: CGFloat = 10
    /// How far the card under the row peeks out below it, in points.
    private static let cardDrop: CGFloat = 5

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
            RaisedFill(shape: shape).padding(.horizontal, Self.cardInset).offset(y: Self.cardDrop)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: 2.5) }
        }
        .padding(.bottom, Self.cardDrop)  // room for the card under it
    }
}
