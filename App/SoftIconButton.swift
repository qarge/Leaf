// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A round button with an SF Symbol. `bordered` gives it a raised soft disc; without it only the pointer highlight
/// shows. `staysPressed` keeps it pressed in while what it opened is showing; a change of `bounce` makes the symbol
/// bounce.
/// Another symbol, such as the other layout's or the sort order's, is redrawn in ink (`InkSymbol`).
struct SoftIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var size: CGFloat = 30
    var bordered = true
    var staysPressed = false
    var bounce: AnyHashable?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            InkSymbol(systemImage)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.8))
                .symbolEffect(.bounce, value: bounce)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), raised: bordered, staysPressed: staysPressed))
        .pointerStyle(.default)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(staysPressed ? .isSelected : [])
    }
}
