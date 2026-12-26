// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A line of text (DS-3.11): a plain field in a pressed-in box, its text `Inset.field` from the box's edge, with an
/// optional icon before it and buttons after it. `title` names the field to VoiceOver, since a placeholder alone goes
/// silent once there is text. The field itself is the caller's `TextField` or `SecureField`, so its focus, submit and
/// identifier stay on it.
struct SoftField<Field: View, Trailing: View>: View {
    /// How the field stands where it is.
    enum Kind {
        /// In its box, `controlHeight` high.
        case boxed
        /// Without the box, on glass, as the find bar's fields are.
        case bare
        /// In its box, as tall as the row it is laid over and no taller, so the row keeps its height: only for a field
        /// in an overlay of an unseen `MenuRow` (the places menu's name fields).
        case inRow
    }

    /// What the field is, for VoiceOver.
    let title: LocalizedStringKey
    /// A symbol before the text.
    var systemImage: String?
    /// How the field stands.
    var kind = Kind.boxed
    /// The `TextField` or `SecureField`.
    @ViewBuilder let field: Field
    /// The buttons after the text.
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let isBare = kind == .bare
        HStack(spacing: Look.Space.s) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.leafIcon)
                    .foregroundStyle(Look.muted)
                    .accessibilityHidden(true)
            }
            field
                .textFieldStyle(.plain)
                .font(.leafBody)
                .accessibilityLabel(Text(title))
            trailing
        }
        .padding(.leading, isBare ? 0 : Look.Inset.field)
        // A button at the end sits closer to the edge than text does.
        .padding(.trailing, isBare ? 0 : Trailing.self == EmptyView.self ? Look.Inset.field : Look.Space.xs)
        .frame(minHeight: kind == .boxed ? Look.controlHeight : nil, maxHeight: kind == .inRow ? .infinity : nil)
        .background {
            if !isBare { InsetFill(shape: RoundedRectangle(cornerRadius: Look.Radius.small)) }
        }
    }
}

extension SoftField where Trailing == EmptyView {
    /// A field with nothing after it.
    init(
        title: LocalizedStringKey, systemImage: String? = nil, kind: Kind = .boxed, @ViewBuilder field: () -> Field
    ) {
        self.init(title: title, systemImage: systemImage, kind: kind, field: field) { EmptyView() }
    }
}

extension View {
    /// Tab and ⇧Tab go round `fields`, in their order. The sheet's window keeps no order of fields, so without this Tab
    /// stays where it is; one of the window's own would lead from a card into the note under it.
    func tabGoesRound<Field: Hashable>(_ fields: [Field], focus: FocusState<Field?>.Binding) -> some View {
        onKeyPress(keys: [.tab, "\u{19}"], phases: .down) { press in  // ⇧Tab comes as a character of its own
            // ⌥Tab types a tab, and Tab is the input method's while it composes.
            guard press.modifiers.isDisjoint(with: [.command, .option, .control]),
                (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() != true,
                let field = focus.wrappedValue, let index = fields.firstIndex(of: field)
            else { return .ignored }
            let step = press.modifiers.contains(.shift) ? -1 : 1
            focus.wrappedValue = fields[(index + step + fields.count) % fields.count]
            return .handled
        }
    }
}
