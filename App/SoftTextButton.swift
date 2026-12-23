// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A capsule button with a text label, for actions such as "Choose…" or "Next". Prominent, it is raised in the
/// accent colour; destructive, in red.
struct SoftTextButton: View {
    /// A painted button's text (DS-2.7).
    private static let paintedText = Color.white
    /// White on the light end of a yellow accent needs a little shade to read: the paint's shade at this opacity.
    private static let paintedTextShade = 0.35
    /// The shade's blur radius and drop, in points.
    private static let paintedTextShadeOffset: CGFloat = 0.5

    /// The button's words.
    let title: LocalizedStringKey
    /// Painted in the accent: the one action a screen or a card is for.
    var isProminent = false
    /// Destructive paints it red.
    var role: ButtonRole?
    /// What a click does.
    let action: () -> Void

    private var paint: (top: Color, bottom: Color, shade: Color)? {
        if role == .destructive { return (Look.dangerTop, Look.dangerBottom, Look.dangerShade) }
        return isProminent ? Look.accentPaint : nil
    }

    var body: some View {
        let paint = paint
        Button(action: action) {
            Text(title)
                .font(.leafBody.weight(.semibold))
                // The label colour, not the hierarchical `.primary`, which is whatever style is around: Welcome's white
                // made Back white on its white capsule.
                .foregroundStyle(paint != nil ? AnyShapeStyle(Self.paintedText) : AnyShapeStyle(Color.primary))
                .shadow(
                    color: paint.map { $0.shade.opacity(Self.paintedTextShade) } ?? .clear,
                    radius: Self.paintedTextShadeOffset, y: Self.paintedTextShadeOffset
                )
                .padding(.horizontal, Look.Space.xl)
                .padding(.vertical, Look.Space.s)
                .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), paint: paint))
        .pointerStyle(.default)
    }
}
