// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine

/// Fonts and metrics of the editor.
public struct EditorStyle: Equatable {
    /// The extra room between a table and the line above it, in points.
    private static let roomAboveTable: CGFloat = 4
    /// The sizes of the headings of level 1 to 6, as shares of the text's.
    private static let headingScales: [CGFloat] = [1.6, 1.4, 1.25, 1.1, 1.0, 0.95]
    /// The room in a table's cell above and below its text, and left and right of it, as shares of the text's size.
    private static let cellPaddingShare: CGFloat = 0.35
    private static let cellInsetShare: CGFloat = 0.7
    /// The weights a family is asked for, on `NSFontManager`'s scale of 0 to 15.
    private static let regularWeight = 5
    private static let boldWeight = 9

    /// The face of the text; code stays monospaced.
    public var font = EditorFont.system
    /// The text's size, in points; headings and code follow it.
    public var fontSize: CGFloat = 15
    /// Space between lines, as a share of the font size.
    public var lineSpacing: CGFloat = 0.25
    /// Leaf's accent, picked in Settings (DS-3.24): tags, ticked checkboxes and a picture's hover frame are drawn in
    /// it. The app hands it over; the system's accent stands in until then.
    public var accent = NSColor.controlAccentColor
    /// Indentation per block quote level while its `>` markers are hidden.
    var quoteIndent: CGFloat = 16

    /// The style before any setting is read.
    public init() {}

    // MARK: Fonts

    /// The font of plain text.
    var baseFont: NSFont { face(size: fontSize) }
    /// Code always stays monospaced, whatever the text face is.
    var codeFont: NSFont {
        .monospacedSystemFont(ofSize: (fontSize * EditorLook.codeScale).rounded(), weight: .regular)
    }

    /// A heading's font, from the largest (level 1) to a little under the text (level 6).
    func headingFont(level: Int) -> NSFont {
        face(size: (fontSize * Self.headingScales[level - 1]).rounded(), bold: true)
    }

    /// The text face at a size. A family without a bold member keeps its regular one, so headings match the text;
    /// a missing family gives way to the system face. The lookup takes about 3 µs, so nothing is cached.
    func face(size: CGFloat, bold isBold: Bool = false) -> NSFont {
        if case .family(let name) = font {
            let fonts = NSFontManager.shared
            let face =
                (isBold
                    ? fonts.font(withFamily: name, traits: .boldFontMask, weight: Self.boldWeight, size: size) : nil)
                ?? fonts.font(withFamily: name, traits: [], weight: Self.regularWeight, size: size)
            if let face { return face }
        }
        return Self.font(font.design, size: size, weight: isBold ? .bold : .regular)
    }

    /// A system font in one of the four designs.
    static func font(_ design: NSFontDescriptor.SystemDesign, size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont
    {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    // MARK: Paragraphs

    /// What the stored text carries: all other styling is display-only (ADR-0011).
    var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: baseFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraphStyle()]
    }

    /// Room above and below the text of a table cell, inside its lines.
    var tableCellPadding: CGFloat { (fontSize * Self.cellPaddingShare).rounded() }
    /// Room left and right of the text of a table cell.
    var tableCellInset: CGFloat { (fontSize * Self.cellInsetShare).rounded() }

    /// A table row drawn in its grid: on one line however wide, as the table scrolls sideways instead of wrapping,
    /// with the cell's room above and below. The delimiter row takes no room: the line under the header stands for
    /// it.
    func tableRowStyle(_ row: TableInfo.Row, firstLineIndent: CGFloat, isLast: Bool) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byClipping
        style.firstLineHeadIndent = firstLineIndent
        let padding = row == .delimiter ? 0 : tableCellPadding
        // A row of empty cells holds only hidden pipes, which take no height: it is still a line high.
        if row != .delimiter { style.minimumLineHeight = (baseFont.ascender - baseFont.descender).rounded(.up) }
        style.paragraphSpacingBefore = padding + (row == .header ? Self.roomAboveTable : 0)
        style.paragraphSpacing = padding + (isLast ? EditorLook.sidewaysRoom : 0)  // for its scroll bar, and a gap
        return style
    }

    /// The spacing of every line but a table's drawn rows (one showing its Markdown is like any other), with the room
    /// and the indents a block asks for, in points.
    func paragraphStyle(
        headIndent: CGFloat = 0, firstLineIndent: CGFloat = 0, spacingBefore: CGFloat = 0, spacingAfter: CGFloat = 0
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = fontSize * lineSpacing
        style.headIndent = headIndent
        style.firstLineHeadIndent = firstLineIndent
        style.paragraphSpacingBefore = spacingBefore
        style.paragraphSpacing = spacingAfter
        return style
    }

    // MARK: Colours

    /// Code colours on semantic system colours, so they adapt to light and dark appearance.
    static func color(for token: CodeToken) -> NSColor {
        switch token {
        case .keyword: .systemPink
        case .type: .systemTeal
        case .string: .systemRed
        case .number: .systemPurple
        case .comment: .secondaryLabelColor
        case .function: .systemBlue
        case .property: .systemOrange
        }
    }

    /// The colour of a callout's kind, Obsidian's names; an unknown kind is blue like a note.
    static func calloutColor(_ type: String) -> NSColor {
        switch type {
        case "tip", "hint", "important", "abstract", "summary", "tldr": .systemTeal
        case "success", "check", "done": .systemGreen
        case "question", "help", "faq": .systemYellow
        case "warning", "caution", "attention": .systemOrange
        case "failure", "fail", "missing", "danger", "error", "bug": .systemRed
        case "example": .systemPurple
        case "quote", "cite": .systemGray
        default: .systemBlue
        }
    }
}
