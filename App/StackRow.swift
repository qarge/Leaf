// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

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
            RaisedFill(shape: shape).padding(.horizontal, 10).offset(y: 5)
        }
        .overlay {
            if let outline { shape.strokeBorder(outline, lineWidth: 2.5) }
        }
        .padding(.bottom, 5)
    }
}
