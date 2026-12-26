// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A round button with an SF Symbol, or a short text in its place. `isBordered` gives it a raised soft disc; without
/// it only the pointer highlight shows. `staysPressed` keeps it pressed in while what it opened is showing; a change of
/// `bounce` makes the symbol bounce. Destructive, its symbol is red; a tint draws it in a colour of its own, and a
/// change of tint blends. Another symbol, such as the other layout's or the sort order's, is redrawn in ink
/// (`InkSymbol`).
struct SoftIconButton: View {
    /// What the button shows.
    enum Face {
        /// An SF Symbol.
        case symbol(String)
        /// A short text in place of a symbol, such as the find bar's `.*`.
        case text(String)
    }

    /// The symbol's size, as a share of the button's.
    private static let symbolScale: CGFloat = 0.45
    /// The symbol's colour, unless a role or a tint gives another.
    private static let symbolTone = Color.primary.opacity(0.8)

    /// What the button shows.
    let face: Face
    /// What the button does, for VoiceOver and the tooltip.
    let label: LocalizedStringKey
    /// One of `Look.IconButtonSize`.
    var size = Look.IconButtonSize.large
    /// A raised soft disc; without it only the pointer highlight shows.
    var isBordered = true
    /// Destructive draws the symbol red.
    var role: ButtonRole?
    /// A colour of its own for the symbol.
    var tint: Color?
    /// Keeps the button pressed in while what it opened shows.
    var staysPressed = false
    /// A change of it makes the symbol bounce.
    var bounce: AnyHashable?
    /// What a click does.
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            content
                .foregroundStyle(role == .destructive ? Look.danger : tint ?? Self.symbolTone)
                .animation(Look.Motion.blend, value: tint)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), isRaised: isBordered, staysPressed: staysPressed))
        .pointerStyle(.default)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(staysPressed ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        switch face {
        case .symbol(let systemImage):
            InkSymbol(systemImage)
                .font(.system(size: size * Self.symbolScale, weight: .semibold))
                .symbolEffect(.bounce, value: bounce)
        case .text(let text):
            Text(verbatim: text).font(.leafCallout.monospaced().weight(.semibold))
        }
    }
}

// In an extension, so the memberwise initialiser stays for the text face.
extension SoftIconButton {
    /// A button with an SF Symbol.
    init(
        systemImage: String, label: LocalizedStringKey, size: CGFloat = Look.IconButtonSize.large,
        isBordered: Bool = true, role: ButtonRole? = nil, tint: Color? = nil, staysPressed: Bool = false,
        bounce: AnyHashable? = nil, action: @escaping () -> Void
    ) {
        self.init(
            face: .symbol(systemImage), label: label, size: size, isBordered: isBordered, role: role, tint: tint,
            staysPressed: staysPressed, bounce: bounce, action: action)
    }
}
