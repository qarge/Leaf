// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A setting (DS-3.9): its name, a line on what it does, and the control at the right while it fits beside them, or
/// under them in a narrow sheet.
struct SettingRow<Control: View>: View {
    /// The setting's name.
    let title: LocalizedStringKey
    /// What the setting does, in a line.
    var detail: LocalizedStringKey?
    /// What changes it.
    @ViewBuilder let control: Control

    var body: some View {
        SettingRowLayout {
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.leafCaption)
                        .foregroundStyle(Look.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            control
        }
    }
}

extension SettingRow {
    /// A setting's row, its name first.
    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        self.init(title: title, detail: detail, control: control)
    }
}

/// The name beside the control, the control at the right; when the sheet is too narrow for both, the control goes
/// under the name. Side by side in a narrow sheet, the control took the room and the name shrank to nothing: its
/// line on what the setting does wrapped letter by letter into a tall blank, and the rows under it went out of sight.
private struct SettingRowLayout: Layout {
    private struct Arrangement {
        var isSideBySide: Bool
        var title: CGSize
        var control: CGSize
    }

    /// Between the name and the control side by side, and between them stacked, in points.
    private static let gap: CGFloat = 32
    private static let lineGap = Look.Space.m
    /// The least room the name keeps beside the control, in points; a shorter name needs only its own width.
    private static let minTitleWidth: CGFloat = 120
    /// How much a control may go over its room and still fit, in points: sizes come rounded.
    private static let slack: CGFloat = 0.5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width =
            proposal.width
            ?? subviews[0].sizeThatFits(.unspecified).width + Self.gap + subviews[1].sizeThatFits(.unspecified).width
        let arrangement = arrange(width, subviews)
        let height =
            arrangement.isSideBySide
            ? max(arrangement.title.height, arrangement.control.height)
            : arrangement.title.height + Self.lineGap + arrangement.control.height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let arrangement = arrange(bounds.width, subviews)
        let title = arrangement.title
        let control = arrangement.control
        if arrangement.isSideBySide {
            let height = max(title.height, control.height)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + (height - title.height) / 2),
                proposal: ProposedViewSize(width: bounds.width - control.width - Self.gap, height: nil))
            subviews[1].place(
                at: CGPoint(x: bounds.maxX - control.width, y: bounds.minY + (height - control.height) / 2),
                proposal: ProposedViewSize(width: control.width, height: nil))
        } else {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + title.height + Self.lineGap),
                proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    /// The control is asked to fit beside the name first, so one that can give way (a long font name, a dropdown)
    /// does, and only one that cannot goes under the name. One that would grow taller beside it goes under it too:
    /// the five fonts stood in a column beside their name, and Welcome's look page had to scroll.
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> Arrangement {
        let titleWidth = min(subviews[0].sizeThatFits(.unspecified).width, Self.minTitleWidth)
        let room = max(width - titleWidth - Self.gap, 0)
        let control = subviews[1].sizeThatFits(ProposedViewSize(width: room, height: nil))
        let under = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        if control.width <= room + Self.slack, control.height <= under.height + Self.slack {
            let title = subviews[0].sizeThatFits(ProposedViewSize(width: width - control.width - Self.gap, height: nil))
            return Arrangement(isSideBySide: true, title: title, control: control)
        }
        return Arrangement(
            isSideBySide: false, title: subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil)),
            control: under)
    }
}
