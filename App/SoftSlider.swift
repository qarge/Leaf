// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A pressed-in track with a round knob, dragged or clicked to set a value.
struct SoftSlider: View {
    /// Its width in a setting's row, in points.
    static let rowWidth: CGFloat = 150
    /// The knob's side and the track's height, in points.
    private static let knob: CGFloat = 18
    private static let trackHeight: CGFloat = 8
    /// How many steps VoiceOver crosses the range in.
    private static let steps: Double = 20

    /// The value the knob stands at.
    @Binding var value: Double
    /// The least and the most it can be.
    var range: ClosedRange<Double> = 0...1
    /// What the value is, for VoiceOver.
    let label: LocalizedStringKey

    var body: some View {
        let knob = Self.knob
        GeometryReader { geometry in
            let width = geometry.size.width
            let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(.clear).frame(height: Self.trackHeight).softInset(in: Capsule())
                Capsule().fill(Look.brand)
                    .frame(width: max(0, fraction * (width - knob) + knob / 2), height: Self.trackHeight)
                RaisedFill(shape: Circle())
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
        .frame(height: Self.knob)
        .pointerStyle(.default)
        // VoiceOver gets a system slider in its place: the drawn one reached it as an unknown element, with no value
        // and nothing to move.
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: (range.upperBound - range.lowerBound) / Self.steps) { Text(label) }
                .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
        }
    }
}
