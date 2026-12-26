// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A card on a screen (DS-3.8): glass in `Radius.large`, inset by `Inset.panel`, its parts `xl` apart, under an
/// optional header of a small icon tile and a title, with an optional line of detail under the title. Settings', the
/// shortcuts' and Welcome's cards; Welcome's have no header.
struct ScreenCard<Content: View>: View {
    /// A card's header.
    struct Header {
        /// The card's name.
        let title: Text
        /// The icon tile's symbol.
        let systemImage: String
        /// The icon tile's colours, one of `Look.Tile`.
        let colors: [Color]
        /// A line under the name.
        var detail: Text?
    }

    /// The header; Welcome's cards have none.
    var header: Header?
    /// The card's rows.
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Look.Space.xl) {
            if let header {
                HStack(spacing: Look.Space.m) {
                    IconTile(systemImage: header.systemImage, colors: header.colors, size: Look.TileSize.small)
                    VStack(alignment: .leading, spacing: Look.Space.xxs) {
                        header.title.font(.leafHeadline)
                        if let detail = header.detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                    }
                }
            }
            content
        }
        .font(.leafBody)
        .padding(Look.Inset.panel)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.large))
    }
}

extension ScreenCard {
    /// A card with a header.
    init(
        _ title: Text, systemImage: String, colors: [Color], detail: Text? = nil, @ViewBuilder content: () -> Content
    ) {
        self.init(
            header: Header(title: title, systemImage: systemImage, colors: colors, detail: detail), content: content)
    }
}
