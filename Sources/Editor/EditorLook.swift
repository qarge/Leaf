// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The editor's drawing values, one per idea (DESIGN_SYSTEM.md DS-3.23). The app's `Look` is out of this module's
/// reach, so these sit on its steps where one fits. Nonisolated: the layout fragments draw with them.
nonisolated enum EditorLook {
    /// Corner radii, in points.
    enum Radius {
        /// `Look.Radius.small`: a table, the completion panel's rows.
        static let small: CGFloat = 8
        /// `Look.Radius.medium`: the completion panel.
        static let medium: CGFloat = 12
        /// A checkbox.
        static let checkbox: CGFloat = 3
        /// The scroll bar under a block wider than the text.
        static let scrollBar: CGFloat = 1.5
    }

    /// Line widths, in points: `Look.Stroke`'s steps.
    enum Stroke {
        /// A table's grid, a horizontal rule, an empty checkbox.
        static let line: CGFloat = 1
        /// A picture's hover frame and its knob, a checkbox's tick.
        static let mark: CGFloat = 1.5
    }

    /// Sizes and places closer than this count as the same, in points: rounding sets them apart.
    static let tolerance: CGFloat = 0.5
    /// The room under a block that scrolls sideways, a table or a picture, for its bar, in points.
    static let sidewaysRoom: CGFloat = 10
    /// That bar.
    static let scrollBar = CGColor(gray: 0.5, alpha: 0.5)
    /// A ticked checkbox's tick, a knob's fill: on the accent.
    static let onAccent = CGColor(gray: 1, alpha: 1)
    /// The copy label's distance from the text's right edge, in points (`Look.Space.l`).
    static let copyLabelInset: CGFloat = 10
    /// A bullet's diameter, in points.
    static let bulletSide: CGFloat = 5
    /// A checkbox's side at most, in points.
    static let checkboxSide: CGFloat = 14
    /// The diameter of the knob in a picture's corner that resizes it, in points.
    static let knobSide: CGFloat = 10
    /// The opacity of the fill behind a tag or a reminder, in its text's colour.
    static let pillOpacity: CGFloat = 0.12
    /// The opacity of the marker behind `==highlighted==` text.
    static let highlightOpacity: CGFloat = 0.35
    /// The opacity of a callout's background, in its kind's colour.
    static let calloutOpacity: CGFloat = 0.1
    /// The opacity of a find match's highlight.
    static let matchOpacity: CGFloat = 0.3
    /// The opacity of the highlight of the match in view.
    static let currentMatchOpacity: CGFloat = 0.55

    /// Code's size as a share of its text's, rounded to a whole point, in blocks and inline alike.
    static let codeScale: CGFloat = 0.92

    /// The copy label of a code block.
    static var copyLabelFont: NSFont { .systemFont(ofSize: 11, weight: .medium) }
    /// A suggestion in the completion panel.
    static var suggestionFont: NSFont { .systemFont(ofSize: 13) }
}
