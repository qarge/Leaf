// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CoreGraphics

/// What a layout fragment draws around its text. Colors are resolved for the view's appearance when the
/// fragment is created, because TextKit 2 may draw fragments off the main thread.
struct Decorations: Sendable, Equatable {
    /// A row of a table drawn in its grid. Each row draws the line above it; the header closes the grid at the top
    /// with round corners, the last row at the bottom.
    struct TableGrid: Sendable, Equatable {
        /// Where the columns start and end, from the start of the text: the table's left edge first, its right last.
        var edges: [CGFloat]
        /// The header row, which closes the grid at the top.
        var isHeader: Bool
        /// The last row, which closes it at the bottom.
        var isLast: Bool
        /// The row below shows its Markdown, so this one draws the line under it too.
        var closesBottom: Bool
        /// Room above and below the text, inside the cell.
        var padding: CGFloat
        /// The colour of the grid's lines.
        var lineColor: CGColor
        /// The tint behind the header.
        var headerFill: CGColor
    }

    /// A table or a picture wider than the text, moved left by `offset`, with a bar under it saying where it is.
    struct Sideways: Sendable, Equatable {
        /// How far the block is moved, in points.
        var offset: CGFloat
        /// The width of the whole block.
        var contentWidth: CGFloat
        /// The width of the text, where the block shows.
        var viewport: CGFloat
        /// Under the last row of a table and under a picture.
        var showsBar: Bool
    }

    /// `CGImage` is immutable, so it is safe to hand to the layout fragment on another thread.
    struct Picture: @unchecked Sendable, Equatable {
        /// The decoded picture.
        let image: CGImage
        /// How large it is drawn, in points.
        let size: CGSize

        /// The same decoded picture at the same size: the pixels are not compared.
        static func == (a: Self, b: Self) -> Bool { a.image === b.image && a.size == b.size }
    }

    /// The checkbox drawn over a task's `[ ]` or `[x]`.
    struct Checkbox: Sendable, Equatable {
        /// The character of the line it is drawn at.
        var offset: Int
        /// Whether it is ticked.
        var isChecked: Bool
    }

    /// The tint across the text's width: code, a callout, a table row showing its Markdown.
    var background: CGColor?
    /// The background goes on over the empty line TextKit adds after a line break at the very end: a code block is
    /// still open there. A callout's does not: that line is outside it.
    var coversEmptyLastLine = false
    /// How many bars stand left of the text: one per quote level, a single one for a callout at any level.
    var quoteBars = 0
    /// The colour of those bars.
    var barColor: CGColor?
    /// The character of the line the list bullet is drawn at.
    var bulletOffset: Int?
    /// The checkbox of a task.
    var checkbox: Checkbox?
    /// The colour of a horizontal rule, when the line is one.
    var horizontalRule: CGColor?
    /// The colour of bullets, empty checkboxes and the copy label.
    var markerColor: CGColor?
    /// The colour of ticked checkboxes and of a picture's hover frame.
    var accentColor: CGColor?
    /// "Copy" / "Copied", drawn at the right of an opening code fence.
    var copyLabel: String?
    /// A picture drawn under the line of an `![alt](file)` that stands on its own.
    var picture: Picture?
    /// Focus mode: the line is not the one being written, so what is drawn around it fades like its text.
    var isDimmed = false
    /// A table row drawn in a grid of cells, off the caret line.
    var table: TableGrid?
    /// A table or a picture wider than the text, scrolled sideways.
    var sideways: Sideways?
    /// The picture is under the pointer: its outline and the corner that resizes it show.
    var isPictureHovered = false

    /// Nothing to draw around the text: a plain paragraph needs no fragment of its own.
    var isEmpty: Bool {
        background == nil && quoteBars == 0 && bulletOffset == nil && checkbox == nil && horizontalRule == nil
            && copyLabel == nil && picture == nil && table == nil
    }
}
