// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A capsule button with a text label, for actions such as "Choose…" or "Next". Prominent, it is raised in the
/// accent colour; destructive, in red.
struct SoftTextButton: View {
    let title: LocalizedStringKey
    var prominent = false
    var role: ButtonRole?
    let action: () -> Void

    private var paint: (top: Color, bottom: Color, shade: Color)? {
        if role == .destructive { return (Look.dangerTop, Look.dangerBottom, Look.dangerShade) }
        return prominent ? AccentModel.shared.choice.paint : nil
    }

    var body: some View {
        let paint = paint
        Button(action: action) {
            Text(title)
                .font(.leafBody.weight(.semibold))
                .foregroundStyle(paint != nil ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                // White on the light end of a yellow accent needs a little shade to read.
                .shadow(color: paint.map { $0.shade.opacity(0.35) } ?? .clear, radius: 0.5, y: 0.5)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), paint: paint))
        .pointerStyle(.default)
    }
}
