// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A glass track with a round knob, dragged or clicked to set a value.
struct SoftSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let label: LocalizedStringKey

    private let knob: CGFloat = 18

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(.clear).frame(height: 8).softInset(in: Capsule())
                Capsule().fill(Look.brand).frame(width: max(0, fraction * (width - knob) + knob / 2), height: 8)
                Circle()
                    .fill(Look.softFill)
                    .shadow(color: Look.softShade, radius: 2.5, x: 1, y: 1.5)
                    .shadow(color: Look.softLight, radius: 1.5, x: -1, y: -1)
                    .frame(width: knob, height: knob)
                    .offset(x: fraction * (width - knob))
            }
            .frame(height: knob)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let position = min(max(drag.location.x - knob / 2, 0), width - knob) / (width - knob)
                    value = range.lowerBound + position * (range.upperBound - range.lowerBound)
                })
        }
        .frame(height: knob)
        .pointerStyle(.default)
        // VoiceOver gets a system slider in its place: the drawn one reached it as an unknown element, with no value
        // and nothing to move.
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: (range.upperBound - range.lowerBound) / 20) { Text(label) }
                .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
        }
    }
}
