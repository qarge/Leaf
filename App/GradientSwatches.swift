// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// Round gradient swatches, one of which is chosen: raised like the other soft buttons, the chosen one ringed.
struct GradientSwatches: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach(OutlineColor.allCases, id: \.self) { color in
                let chosen = color == AccentModel.shared.choice
                Button {
                    AccentModel.shared.choice = color
                } label: {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: 20, height: 20)
                        .overlay {
                            if chosen {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(4)
                        .overlay {
                            if chosen { Circle().strokeBorder(color.gradient, lineWidth: 2) }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(SoftButtonStyle(shape: Circle()))
                .pointerStyle(.default)
                .help(Text(color.label))
                .accessibilityLabel(Text(color.label))
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}
