// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// An empty screen or area (DS-3.13), centred: an icon tile, a title, and one line that says what to do ("Press ⌘N to
/// write one."). A search or a filter that hides everything says so in the title, with no line. An empty list inside a
/// panel is not one: it is one `Look.muted` line, centred.
struct EmptyState: View {
    /// The icon tile's symbol.
    let systemImage: String
    /// The icon tile's colours, one of `Look.Tile`.
    let colors: [Color]
    /// What is empty.
    let title: Text
    /// What to do about it; none after a search or a filter.
    var detail: Text?

    var body: some View {
        VStack(spacing: Look.Space.m) {
            IconTile(systemImage: systemImage, colors: colors, size: Look.TileSize.dialog)
            title.font(.leafTitle).multilineTextAlignment(.center)
            if let detail { detail.font(.leafCallout).foregroundStyle(Look.muted).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
