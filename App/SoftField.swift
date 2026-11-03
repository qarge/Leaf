// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A line of text (DS-3.11): a plain field in a pressed-in box `controlHeight` high, its text `Inset.field` from the
/// box's edge, with an optional icon before it and buttons after it. The bare variant sits on glass without the box,
/// as the find bar's fields do. `title` names the field to VoiceOver, since a placeholder alone goes silent once there
/// is text. The field itself is the caller's `TextField` or `SecureField`, so its focus, submit and identifier stay on
/// it.
struct SoftField<Field: View, Trailing: View>: View {
    let title: LocalizedStringKey
    var systemImage: String?
    var isBare = false
    @ViewBuilder let field: Field
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: Look.Space.s) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(Look.muted).accessibilityHidden(true)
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
        .frame(minHeight: isBare ? nil : Look.controlHeight)
        .background {
            if !isBare { InsetFill(shape: RoundedRectangle(cornerRadius: Look.Radius.small)) }
        }
    }
}

extension SoftField where Trailing == EmptyView {
    /// A field with nothing after it.
    init(
        title: LocalizedStringKey, systemImage: String? = nil, isBare: Bool = false, @ViewBuilder field: () -> Field
    ) {
        self.init(title: title, systemImage: systemImage, isBare: isBare, field: field) { EmptyView() }
    }
}
