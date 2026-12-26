// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A row that is chosen or not: a round check, an icon and a title, like the notes to import or the places to put
/// notes back. A group whose rows are only partly chosen shows a dash. VoiceOver hears On, Off or Mixed (DS-3.26).
struct RoundCheck: View {
    /// Whether the row is chosen; `some` is for a group chosen in part.
    enum Extent { case all, some, none }

    /// The check's size, in points (DS-2.4).
    private static let checkSize: CGFloat = 15

    /// The row's name.
    let title: Text
    /// A line under the title, for a choice that needs saying what it does.
    var detail: Text?
    /// A symbol before the name.
    var systemImage: String?
    /// How much of it is chosen.
    let state: Extent
    /// What a click does.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: detail == nil ? .center : .firstTextBaseline, spacing: Look.Space.m) {
                // Redrawn in ink as it changes (DS-2.16).
                InkSymbol(
                    state == .all ? "checkmark.circle.fill" : state == .some ? "minus.circle.fill" : "circle"
                )
                .font(.system(size: Self.checkSize))
                .foregroundStyle(state == .none ? Look.faint : Look.accent)
                .accessibilityHidden(true)
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.leafIcon)
                        .foregroundStyle(Look.muted)
                        .frame(width: Look.rowIcon.width)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Look.Space.xxs) {
                    title.font(.leafBody).lineLimit(1)
                    if let detail {
                        detail.font(.leafCaption).foregroundStyle(Look.muted).fixedSize(
                            horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Look.Space.m)
            .padding(.vertical, Look.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: Look.Radius.small), isRaised: false))
        .accessibilityValue(Text(state == .all ? "On" : state == .some ? "Mixed" : "Off"))
    }
}
