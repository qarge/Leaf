// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Round gradient swatches, one of which is chosen: raised like the other soft buttons, the chosen one ringed in its
/// gradient. The accent chooser, and so the one view that reaches the accent model (CV-11.3).
struct GradientSwatches: View {
    /// A swatch's side, in points.
    private static let side: CGFloat = 20
    /// The check on the chosen swatch's paint (DS-2.7).
    private static let checkColor = Color.white

    var body: some View {
        HStack(spacing: Look.Space.m) {
            ForEach(OutlineColor.allCases, id: \.self) { color in
                let isSelected = color == AccentModel.shared.choice
                Button {
                    AccentModel.shared.choice = color
                } label: {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: Self.side, height: Self.side)
                        .overlay {
                            if isSelected {
                                Image(systemName: "checkmark").font(.leafMark).foregroundStyle(Self.checkColor)
                            }
                        }
                        .padding(Look.Space.xs)
                        .overlay {
                            if isSelected { Circle().strokeBorder(color.gradient, lineWidth: Look.Stroke.ring) }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(SoftButtonStyle(shape: Circle()))
                .pointerStyle(.default)
                .help(Text(color.label))
                .accessibilityLabel(Text(color.label))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
