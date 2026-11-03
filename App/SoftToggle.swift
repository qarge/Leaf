// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A soft switch: a pressed-in track with a raised knob, filled with the brand colour when on.
struct SoftToggle: View {
    @Binding var isOn: Bool
    let label: LocalizedStringKey

    var body: some View {
        Button {
            withAnimation(.spring(duration: 0.25)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Color.clear))
                    .softInset(in: Capsule())
                Circle()
                    .fill(Look.softFill)
                    .shadow(color: Look.softShade, radius: 2, x: 0.5, y: 1.5)
                    .padding(3)
            }
            .frame(width: 42, height: 24)
            .contentShape(Capsule())
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), raised: false))
        .pointerStyle(.default)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(isOn ? "On" : "Off"))
        .accessibilityAddTraits(.isToggle)
    }
}
