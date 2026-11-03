// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// A row of colour labels, the chosen one ringed, and a crossed-out one that takes the label away.
struct ColorLabelRow: View {
    let current: NoteColor?
    let choose: (NoteColor?) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                button(color.label, chosen: current == color) {
                    Circle().fill(color.swatch).frame(width: 14, height: 14)
                } action: {
                    choose(current == color ? nil : color)
                }
            }
            button("No Label", chosen: false) {
                Image(systemName: "circle.slash").font(.system(size: 14)).foregroundStyle(Look.muted)
            } action: {
                choose(nil)
            }
            .opacity(current == nil ? 0.35 : 1)
        }
    }

    private func button(
        _ label: LocalizedStringKey, chosen: Bool, @ViewBuilder content: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            content()
                .padding(4)
                .overlay { if chosen { Circle().strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.5) } }
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), raised: false))
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
