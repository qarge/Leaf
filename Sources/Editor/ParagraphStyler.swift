// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine

/// The face of the note text: one of the four system designs, or a font family by name (ADR-0012). No font files
/// are bundled.
public enum EditorFont: Hashable, Sendable, RawRepresentable {
    case system
    case rounded
    case serif
    case monospaced
    /// A family on this Mac, one downloaded from Apple, or one the user added. While it is missing, the text draws
    /// in the system face.
    case family(String)

    /// The four designs keep the values older versions stored; any other value is a family name.
    public init?(rawValue: String) {
        switch rawValue {
        case "": return nil
        case "system": self = .system
        case "rounded": self = .rounded
        case "serif": self = .serif
        case "monospaced": self = .monospaced
        default: self = .family(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .system: "system"
        case .rounded: "rounded"
        case .serif: "serif"
        case .monospaced: "monospaced"
        case .family(let name): name
        }
    }

    var design: NSFontDescriptor.SystemDesign {
        switch self {
        case .system, .family: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

/// Fonts and metrics of the editor.
public struct EditorStyle: Equatable {
    public var font = EditorFont.system
    public var fontSize: CGFloat = 15
    /// Space between lines, as a share of the font size.
    public var lineSpacing: CGFloat = 0.25
    /// Leaf's accent, picked in Settings: tags, ticked checkboxes and a picture's hover frame are drawn in it (DS-3.24).
    public var accent = NSColor.controlAccentColor
    /// Indentation per block quote level while its `>` markers are hidden.
    var quoteIndent: CGFloat = 16

    public init() {}

    var baseFont: NSFont { face(size: fontSize) }
    /// Code always stays monospaced, whatever the text face is.
    var codeFont: NSFont { .monospacedSystemFont(ofSize: (fontSize * 0.92).rounded(), weight: .regular) }

    func headingFont(level: Int) -> NSFont {
        let scale: [CGFloat] = [1.6, 1.4, 1.25, 1.1, 1.0, 0.95]
        return face(size: (fontSize * scale[level - 1]).rounded(), bold: true)
    }

    /// The text face at a size. A family without a bold member keeps its regular one, so headings match the text;
    /// a missing family gives way to the system face. The lookup takes about 3 µs, so nothing is cached.
    private func face(size: CGFloat, bold: Bool = false) -> NSFont {
        if case .family(let name) = font {
            let fonts = NSFontManager.shared
            let face =
                (bold ? fonts.font(withFamily: name, traits: .boldFontMask, weight: 9, size: size) : nil)
                ?? fonts.font(withFamily: name, traits: [], weight: 5, size: size)
            if let face { return face }
        }
        return Self.font(font.design, size: size, weight: bold ? .bold : .regular)
    }

    static func font(_ design: NSFontDescriptor.SystemDesign, size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont
    {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: baseFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraphStyle()]
    }

    /// Room above and below the text of a table cell, inside its lines.
    var tableCellPadding: CGFloat { (fontSize * 0.35).rounded() }
    /// Room left and right of the text of a table cell.
    var tableCellInset: CGFloat { (fontSize * 0.7).rounded() }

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
        style.paragraphSpacingBefore = padding + (row == .header ? 4 : 0)
        style.paragraphSpacing = padding + (isLast ? EditorLook.sidewaysRoom : 0)  // for its scroll bar, and a gap
        return style
    }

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

/// What a layout fragment draws around its text. Colors are resolved for the view's appearance when the
/// fragment is created, because TextKit 2 may draw fragments off the main thread.
struct Decorations: Sendable, Equatable {
    var background: CGColor?
    var quoteBars = 0
    var barColor: CGColor?
    var bulletOffset: Int?
    var checkbox: Checkbox?
    var horizontalRule: CGColor?
    /// Colors for bullets, unchecked boxes and ticked boxes.
    var markerColor: CGColor?
    var accentColor: CGColor?
    /// "Copy" / "Copied", drawn at the right of an opening code fence.
    var copyLabel: String?
    /// A picture drawn under the line of an `![alt](file)` that stands on its own.
    var image: Image?
    /// Focus mode: the line is not the one being written, so what is drawn around it fades like its text.
    var dimmed = false
    /// A table row drawn in a grid of cells, off the caret line.
    var table: TableGrid?
    /// A table or a picture wider than the text, scrolled sideways.
    var sideways: Sideways?
    /// The picture is under the pointer: its outline and the corner that resizes it show.
    var imageHovered = false

    /// A row of a table drawn in its grid. Each row draws the line above it; the header closes the grid at the top
    /// with round corners, the last row at the bottom.
    struct TableGrid: Sendable, Equatable {
        /// Where the columns start and end, from the start of the text: the table's left edge first, its right last.
        var edges: [CGFloat]
        var isHeader: Bool
        var isLast: Bool
        /// The row below shows its Markdown, so this one draws the line under it too.
        var closesBottom: Bool
        /// Room above and below the text, inside the cell.
        var padding: CGFloat
        var lineColor: CGColor
        var headerFill: CGColor
    }

    /// A table or a picture wider than the text, moved left by `offset`, with a bar under it saying where it is.
    struct Sideways: Sendable, Equatable {
        var offset: CGFloat
        var contentWidth: CGFloat
        /// The width of the text, where the block shows.
        var viewport: CGFloat
        /// Under the last row of a table and under a picture.
        var showsBar: Bool
    }

    /// `CGImage` is immutable, so it is safe to hand to the layout fragment on another thread.
    struct Image: @unchecked Sendable, Equatable {
        let image: CGImage
        /// How large it is drawn, in points.
        let size: CGSize

        static func == (a: Self, b: Self) -> Bool { a.image === b.image && a.size == b.size }
    }

    struct Checkbox: Sendable, Equatable {
        var offset: Int
        var checked: Bool
    }

    var isEmpty: Bool {
        background == nil && quoteBars == 0 && bulletOffset == nil && checkbox == nil && horizontalRule == nil
            && copyLabel == nil && image == nil && table == nil
    }
}

/// Builds the display-only attributes of one paragraph from MarkdownEngine spans (ADR-0011).
struct ParagraphStyler {
    let style: EditorStyle

    /// Too small to take any room, in points.
    private static let hiddenSize: CGFloat = 0.01
    private var hidden: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: Self.hiddenSize), .foregroundColor: NSColor.clear]
    }

    /// - Parameters:
    ///   - paragraph: the paragraph text including its separator, starting at the line start.
    ///   - active: the caret is on this line, so its syntax is shown.
    ///   - lastTableRow: the line ends its table, which leaves room under it.
    func attributedParagraph(
        _ paragraph: String, line: MarkdownDocument.Line, spans: [Span], active: Bool,
        tableColumns: [CGFloat] = [], lastTableRow: Bool = false, imageShown: Bool = false, imageRoom: CGFloat = 0
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString(string: paragraph, attributes: style.baseAttributes)
        let lineLength = min(line.range.length, result.length)
        let info = line.info
        func clamp(_ range: NSRange) -> NSRange { NSIntersectionRange(range, NSRange(location: 0, length: lineLength)) }
        func add(_ attributes: [NSAttributedString.Key: Any], _ range: NSRange) {
            let range = clamp(range)
            if range.length > 0 { result.addAttributes(attributes, range: range) }
        }
        let whole = NSRange(location: 0, length: lineLength)

        // Block-level fonts, colors and indentation.
        var quoteIndent: CGFloat = 0
        if info.quoteDepth > 0, !active {
            quoteIndent = CGFloat(info.quoteDepth) * style.quoteIndent
        }
        var headIndent = quoteIndent
        var spacingBefore: CGFloat = 0
        var tableRow: TableInfo.Row?  // laid out in its grid
        switch info.block {
        case .heading(let level):
            add([.font: style.headingFont(level: level)], whole)
            spacingBefore = style.fontSize * 0.5
        case .code, .fence:
            add([.font: style.codeFont], whole)
        case .table(let table):
            if table.row == .header { addTrait(.boldFontMask, range: whole, in: result) }
            if !active, !tableColumns.isEmpty {
                quoteIndent += layOutCells(
                    of: table, columns: tableColumns, spans: spans, lineLength: lineLength, in: result, add: add)
                tableRow = table.row
                // Its line break too: at the text's size it would make the row as tall as a line.
                if table.row == .delimiter {
                    result.addAttributes(hidden, range: NSRange(location: 0, length: result.length))
                }
            }
        default:
            break
        }
        if info.quoteDepth > 0, info.callout == nil {
            add([.foregroundColor: NSColor.secondaryLabelColor], whole)
        }
        if let item = info.listItem {
            // Wrapped lines of a list item align with its text, not its marker.
            let prefix = (paragraph as NSString).substring(to: min(item.contentStart, lineLength))
            headIndent += (prefix as NSString).size(withAttributes: [.font: style.baseFont]).width
        }
        add(
            [
                .paragraphStyle: tableRow.map {
                    style.tableRowStyle($0, firstLineIndent: quoteIndent, isLast: lastTableRow)
                }
                    ?? style.paragraphStyle(
                        headIndent: headIndent, firstLineIndent: quoteIndent, spacingBefore: spacingBefore,
                        spacingAfter: imageRoom)
            ],
            NSRange(location: 0, length: result.length))

        // Spans, except syntax markers, which are applied last so no font change can un-hide them.
        for span in spans {
            let range = span.range
            switch span.kind {
            case .strong: addTrait(.boldFontMask, range: clamp(range), in: result)
            case .emphasis: addTrait(.italicFontMask, range: clamp(range), in: result)
            case .strikethrough:
                add(
                    [
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .foregroundColor: NSColor.secondaryLabelColor,
                    ], range)
            case .highlight:
                add([.backgroundColor: NSColor.systemYellow.withAlphaComponent(0.35)], range)
            case .code:
                replaceFonts(in: clamp(range), of: result) {
                    .monospacedSystemFont(ofSize: $0.pointSize * 0.92, weight: .regular)
                }
                add([.backgroundColor: NSColor.quaternarySystemFill], range)
            case .link, .url, .wikiLink:
                add([.foregroundColor: NSColor.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue], range)
            case .tag:
                add(
                    [
                        .foregroundColor: style.accent,
                        .backgroundColor: style.accent.withAlphaComponent(EditorLook.pillOpacity),
                    ], range)
            case .image:
                // The picture is drawn under the line, so its markup steps aside, as other markup does.
                add(imageShown ? hidden : [.foregroundColor: NSColor.secondaryLabelColor], range)
            case .listMarker(let ordered):
                let isTask = info.listItem?.checked != nil
                if ordered {
                    add([.foregroundColor: NSColor.secondaryLabelColor], range)
                } else {
                    add([.foregroundColor: active || isTask ? NSColor.tertiaryLabelColor : NSColor.clear], range)
                    if !active, isTask { add(hidden, range) }
                }
            case .taskMarker(let checked):
                add([.foregroundColor: active ? NSColor.tertiaryLabelColor : NSColor.clear], range)
                if checked {
                    add(
                        [
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .foregroundColor: NSColor.secondaryLabelColor,
                        ],
                        NSRange(location: NSMaxRange(range), length: lineLength - NSMaxRange(range)))
                }
            case .quoteMarker:
                add(active ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
            case .calloutMarker(let type):
                add(active ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
                let title = NSRange(location: NSMaxRange(range), length: lineLength - NSMaxRange(range))
                add([.foregroundColor: EditorStyle.calloutColor(type)], title)
                addTrait(.boldFontMask, range: clamp(title), in: result)
            case .fence:
                add([.foregroundColor: NSColor.tertiaryLabelColor], range)
            case .thematicBreak:
                if !active { add([.foregroundColor: NSColor.clear], range) }
            case .tableRule:
                add(active ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
            case .codeToken(let token):
                add([.foregroundColor: EditorStyle.color(for: token)], range)
            case .reminder(let time):
                // A pill like a tag's, red once its time has passed while the item is open; off the caret line the
                // parentheses step aside as markup does, the `@` staying as its sign.
                let color = (time.date().map { $0 <= Date() } ?? false) ? NSColor.systemRed : NSColor.systemOrange
                add(
                    [.foregroundColor: color, .backgroundColor: color.withAlphaComponent(EditorLook.pillOpacity)], range
                )
                if !active {
                    add(hidden, NSRange(location: range.location, length: 1))
                    add(hidden, NSRange(location: NSMaxRange(range) - 1, length: 1))
                }
            case .heading, .codeBlock, .syntax:
                break
            }
        }
        for span in spans where span.kind == .syntax {
            add(active ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, span.range)
        }
        return result
    }

    func decorations(
        line: MarkdownDocument.Line, spans: [Span], active: Bool, appearance: NSAppearance, copyLabel: String? = nil
    ) -> Decorations {
        var decorations = Decorations()
        let info = line.info
        if case .fence(_, isOpening: true) = info.block { decorations.copyLabel = copyLabel }
        appearance.performAsCurrentDrawingAppearance {
            decorations.markerColor = NSColor.secondaryLabelColor.cgColor
            decorations.accentColor = style.accent.cgColor
            switch info.block {
            case .code, .fence: decorations.background = NSColor.quaternarySystemFill.cgColor
            case .thematicBreak where !active: decorations.horizontalRule = NSColor.separatorColor.cgColor
            // A row showing its Markdown is set on a tint across the text, as code is, inside its table.
            case .table where active: decorations.background = NSColor.quaternarySystemFill.cgColor
            default: break
            }
            if let callout = info.callout {
                let color = EditorStyle.calloutColor(callout)
                decorations.background = color.withAlphaComponent(0.1).cgColor
                decorations.barColor = color.cgColor
                decorations.quoteBars = active ? 0 : 1
            } else if info.quoteDepth > 0, !active {
                decorations.quoteBars = info.quoteDepth
                decorations.barColor = NSColor.tertiaryLabelColor.cgColor
            }
        }
        guard !active else { return decorations }
        for span in spans {
            switch span.kind {
            case .listMarker(ordered: false) where info.listItem?.checked == nil:
                decorations.bulletOffset = span.range.location
            case .taskMarker(let checked):
                decorations.checkbox = .init(offset: span.range.location, checked: checked)
            default:
                break
            }
        }
        return decorations
    }

    /// The grid of a table row drawn off the caret line, its colours resolved for `appearance`.
    func tableGrid(
        columns: [CGFloat], isHeader: Bool, isLast: Bool, closesBottom: Bool, appearance: NSAppearance
    ) -> Decorations.TableGrid {
        var edges: [CGFloat] = [0]
        for width in columns { edges.append(edges[edges.count - 1] + width) }
        var grid = Decorations.TableGrid(
            edges: edges, isHeader: isHeader, isLast: isLast, closesBottom: closesBottom,
            padding: style.tableCellPadding, lineColor: CGColor(gray: 0.5, alpha: 0.5),
            headerFill: CGColor(gray: 0.5, alpha: 0.1))
        appearance.performAsCurrentDrawingAppearance {
            grid.lineColor = NSColor.tertiaryLabelColor.cgColor
            grid.headerFill = NSColor.quaternarySystemFill.cgColor
        }
        return grid
    }

    /// The text of a cell as it shows: without the markup that is hidden off the caret line (`**`, backticks),
    /// which takes no room on screen and must not widen its column (audit ED-10).
    static func visibleText(of cell: NSRange, in line: NSString, spans: [Span]) -> String {
        var hidden = IndexSet()
        for span in spans where span.kind == .syntax {
            let overlap = NSIntersectionRange(span.range, cell)
            if overlap.length > 0 { hidden.insert(integersIn: overlap.location..<NSMaxRange(overlap)) }
        }
        guard !hidden.isEmpty else { return line.substring(with: cell) }
        var shown = IndexSet(integersIn: cell.location..<NSMaxRange(cell))
        shown.subtract(hidden)
        return shown.rangeView.map { line.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }
            .joined()
    }

    /// Lines the cells of a table row up in columns. Everything outside the cells (the pipes and the spaces
    /// around them) is hidden, and the space each column needs is added as kerning on the last hidden character
    /// before the cell, so the text itself is never touched. Returns the indent of the first cell.
    private func layOutCells(
        of table: TableInfo, columns: [CGFloat], spans: [Span], lineLength: Int, in result: NSMutableAttributedString,
        add: ([NSAttributedString.Key: Any], NSRange) -> Void
    ) -> CGFloat {
        guard table.row != .delimiter else { return 0 }
        let font =
            table.row == .header
            ? NSFontManager.shared.convert(style.baseFont, toHaveTrait: .boldFontMask) : style.baseFont
        var firstIndent: CGFloat = 0
        var pending: CGFloat = 0  // space owed after the previous cell
        var gapStart = 0
        for (column, cell) in table.cells.enumerated() where column < columns.count {
            let text = Self.visibleText(
                of: NSIntersectionRange(cell, NSRange(location: 0, length: lineLength)), in: result.string as NSString,
                spans: spans)
            let width = (text as NSString).size(withAttributes: [.font: font]).width
            let inset = style.tableCellInset
            let free = max(0, columns[column] - 2 * inset - width)
            let leading: CGFloat =
                inset
                + {
                    switch table.alignments[column] {
                    case .right: free
                    case .center: free / 2
                    case .left, .none: 0
                    }
                }()
            let gap = NSRange(location: gapStart, length: max(0, cell.location - gapStart))
            add(hidden, gap)
            if gap.length > 0 {
                add([.kern: pending + leading], NSRange(location: NSMaxRange(gap) - 1, length: 1))
            } else {
                firstIndent = pending + leading  // nothing to hang the space on: indent the line instead
            }
            pending = columns[column] - leading - width
            gapStart = NSMaxRange(cell)
        }
        add(hidden, NSRange(location: gapStart, length: max(0, lineLength - gapStart)))
        return firstIndent
    }

    private func addTrait(_ trait: NSFontTraitMask, range: NSRange, in string: NSMutableAttributedString) {
        replaceFonts(in: range, of: string) { NSFontManager.shared.convert($0, toHaveTrait: trait) }
    }

    private func replaceFonts(in range: NSRange, of string: NSMutableAttributedString, _ transform: (NSFont) -> NSFont)
    {
        guard range.length > 0 else { return }
        string.enumerateAttribute(.font, in: range) { value, subrange, _ in
            if let font = value as? NSFont { string.addAttribute(.font, value: transform(font), range: subrange) }
        }
    }
}
