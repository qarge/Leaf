// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A small mark on a note's tile or row, beside its label: the pin, the hourglass of a note that deletes itself, the
/// lock of an encrypted one. Decorative, so VoiceOver skips it (DS-3.26).
struct TileMark: View {
    /// The pin's colour.
    static let pinTint = Color.orange
    /// The mark's width, in points, so marks of different shapes take the same room.
    private static let width: CGFloat = 12

    /// The mark's symbol.
    let systemImage: String
    /// The mark's colour.
    var tint = Look.muted

    var body: some View {
        Image(systemName: systemImage)
            .font(.leafMark)
            .foregroundStyle(tint)
            .frame(width: Self.width)
            .accessibilityHidden(true)
    }
}
