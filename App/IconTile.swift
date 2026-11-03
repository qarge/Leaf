// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A small rounded square in a gradient with a white symbol, like the icons in System Settings.
struct IconTile: View {
    let systemImage: String
    let colors: [Color]
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            )
            .shadow(color: (colors.last ?? .clear).opacity(0.35), radius: 3, y: 1)
            .accessibilityHidden(true)
    }
}
