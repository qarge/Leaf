// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// A row of colour labels, the chosen one ringed, and a crossed-out one that takes the label away.
struct ColorLabelRow: View {
    /// One swatch: lit under the pointer, ringed while chosen.
    private struct Swatch<Content: View>: View {
        let title: LocalizedStringKey
        let isSelected: Bool
        let action: () -> Void
        @ViewBuilder let content: Content

        var body: some View {
            Button(action: action) {
                content
                    .padding(Look.Space.xs)
                    .overlay {
                        if isSelected {
                            Circle().strokeBorder(ColorLabelRow.ringTone, lineWidth: Look.Stroke.mark)
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(SoftButtonStyle(shape: Circle(), isRaised: false))
            .help(Text(title))
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /// A swatch's side, in points; the crossed-out one's symbol is drawn at the same size.
    private static let side: CGFloat = 14
    /// The chosen swatch's ring (DS-2.5).
    private static let ringTone = Color.primary.opacity(0.55)
    /// "No Label"'s opacity while the note has none, as there is nothing to take away (DS-2.5).
    private static let noLabelTone = 0.35

    /// The label the note has.
    let current: NoteColor?
    /// Gives the note a label, or (nil) takes it away.
    let onChoose: (NoteColor?) -> Void

    var body: some View {
        HStack(spacing: Look.Space.s) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                Swatch(title: color.label, isSelected: current == color) {
                    onChoose(current == color ? nil : color)
                } content: {
                    Circle().fill(color.swatch).frame(width: Self.side, height: Self.side)
                }
            }
            Swatch(title: "No Label", isSelected: false) {
                onChoose(nil)
            } content: {
                Image(systemName: "circle.slash").font(.system(size: Self.side)).foregroundStyle(Look.muted)
            }
            .opacity(current == nil ? Self.noLabelTone : 1)
        }
    }
}
