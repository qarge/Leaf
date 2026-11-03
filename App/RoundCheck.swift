// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A row that is chosen or not: a round check, an icon and a title, like the notes to import or the places to put
/// notes back. A group whose rows are only partly chosen shows a dash.
struct RoundCheck: View {
    enum State { case all, some, none }

    let title: Text
    /// A line under the title, for a choice that needs saying what it does.
    var detail: Text?
    var icon: String?
    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: detail == nil ? .center : .firstTextBaseline, spacing: 8) {
                Image(
                    systemName: state == .all
                        ? "checkmark.circle.fill" : state == .some ? "minus.circle.fill" : "circle"
                )
                .font(.system(size: 15))
                .foregroundStyle(state == .none ? AnyShapeStyle(Look.faint) : AnyShapeStyle(Look.accent))
                if let icon { Image(systemName: icon).foregroundStyle(Look.muted).frame(width: 16) }
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.leafBody).lineLimit(1)
                    if let detail {
                        detail.font(.leafCaption).foregroundStyle(Look.muted).fixedSize(
                            horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .accessibilityAddTraits(state == .all ? .isSelected : [])
    }
}
