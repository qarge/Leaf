// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A soft switch: a pressed-in track with a raised knob, filled with the brand colour when on.
struct SoftToggle: View {
    /// The switch's width and height, and the knob's inset from the track's edge, in points.
    private static let width: CGFloat = 42
    private static let height: CGFloat = 24
    private static let knobInset: CGFloat = 3

    /// Whether the switch is on.
    @Binding var isOn: Bool
    /// What the switch does, for VoiceOver.
    let label: LocalizedStringKey

    var body: some View {
        Button {
            withAnimation(.snappy(duration: Look.Motion.standard)) { isOn.toggle() }  // DS-2.15
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Color.clear))
                    .softInset(in: Capsule())
                RaisedFill(shape: Circle()).padding(Self.knobInset)
            }
            .frame(width: Self.width, height: Self.height)
            .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), isRaised: false))
        .pointerStyle(.default)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(isOn ? "On" : "Off"))
        .accessibilityAddTraits(.isToggle)
    }
}
