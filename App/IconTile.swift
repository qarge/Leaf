// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A small rounded square in a gradient with a white symbol, like the icons in System Settings.
struct IconTile: View {
    /// The symbol's size, as a share of the tile's (DS-2.4).
    private static let symbolScale: CGFloat = 0.5
    /// The corner's radius, as a share of the tile's side: it grows with the tile (DS-2.3).
    private static let cornerScale: CGFloat = 0.28
    /// The symbol on the paint (DS-2.7).
    private static let symbolColor = Color.white
    /// The tile's shadow, in its own deeper colour at this opacity, with its blur radius and drop in points.
    private static let shadowOpacity = 0.35
    private static let shadowRadius: CGFloat = 3
    private static let shadowDrop: CGFloat = 1

    /// The symbol.
    let systemImage: String
    /// The tile's colours, one of `Look.Tile`.
    let colors: [Color]
    /// One of `Look.TileSize`.
    var size = Look.TileSize.small

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * Self.symbolScale, weight: .semibold))
            .foregroundStyle(Self.symbolColor)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * Self.cornerScale)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            )
            .shadow(
                color: (colors.last ?? .clear).opacity(Self.shadowOpacity), radius: Self.shadowRadius,
                y: Self.shadowDrop
            )
            .accessibilityHidden(true)
    }
}
