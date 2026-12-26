// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import MarkdownEngine

/// Builds the display-only attributes of one paragraph from MarkdownEngine spans (ADR-0011).
struct ParagraphStyler {
    /// Too small to take any room, in points.
    private static let hiddenSize: CGFloat = 0.01
    /// The room above a heading, as a share of the text's size.
    private static let headingRoom: CGFloat = 0.5

    /// The fonts and metrics it builds with.
    let style: EditorStyle
    private var hidden: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: Self.hiddenSize), .foregroundColor: NSColor.clear]
    }
    /// A table's header row, the face its columns are measured with too.
    private var headerFont: NSFont { style.face(size: style.fontSize, bold: true) }

    // MARK: Text

    /// The paragraph as it is shown: fonts, colours and indents from its spans, the markup hidden off the caret line.
    /// - Parameters:
    ///   - paragraph: the paragraph text including its separator, starting at the line start.
    ///   - isRevealed: the caret is on this line, so its syntax is shown.
    ///   - isLastTableRow: the line ends its table, which leaves room under it.
    func attributedParagraph(
        _ paragraph: String, line: MarkdownDocument.Line, spans: [Span], isRevealed: Bool,
        tableColumns: [CGFloat] = [], isLastTableRow: Bool = false, showsPicture: Bool = false, pictureRoom: CGFloat = 0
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
        if info.quoteDepth > 0, !isRevealed {
            quoteIndent = CGFloat(info.quoteDepth) * style.quoteIndent
        }
        var headIndent = quoteIndent
        var spacingBefore: CGFloat = 0
        var tableRow: TableInfo.Row?  // laid out in its grid
        switch info.block {
        case .heading(let level):
            add([.font: style.headingFont(level: level)], whole)
            spacingBefore = style.fontSize * Self.headingRoom
        case .code, .fence:
            add([.font: style.codeFont], whole)
        case .table(let table):
            if table.row == .header { add([.font: headerFont], whole) }
            if !isRevealed, !tableColumns.isEmpty {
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
                    style.tableRowStyle($0, firstLineIndent: quoteIndent, isLast: isLastTableRow)
                }
                    ?? style.paragraphStyle(
                        headIndent: headIndent, firstLineIndent: quoteIndent, spacingBefore: spacingBefore,
                        spacingAfter: pictureRoom)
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
                add([.backgroundColor: NSColor.systemYellow.withAlphaComponent(EditorLook.highlightOpacity)], range)
            case .code:
                replaceFonts(in: clamp(range), of: result) {
                    .monospacedSystemFont(ofSize: ($0.pointSize * EditorLook.codeScale).rounded(), weight: .regular)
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
                add(showsPicture ? hidden : [.foregroundColor: NSColor.secondaryLabelColor], range)
            case .listMarker(let isOrdered):
                let isTask = info.listItem?.isChecked != nil
                if isOrdered {
                    add([.foregroundColor: NSColor.secondaryLabelColor], range)
                } else {
                    add([.foregroundColor: isRevealed || isTask ? NSColor.tertiaryLabelColor : NSColor.clear], range)
                    if !isRevealed, isTask { add(hidden, range) }
                }
            case .taskMarker(let isChecked):
                add([.foregroundColor: isRevealed ? NSColor.tertiaryLabelColor : NSColor.clear], range)
                if isChecked {
                    add(
                        [
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .foregroundColor: NSColor.secondaryLabelColor,
                        ],
                        NSRange(location: NSMaxRange(range), length: lineLength - NSMaxRange(range)))
                }
            case .quoteMarker:
                add(isRevealed ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
            case .calloutMarker(let type):
                add(isRevealed ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
                let title = NSRange(location: NSMaxRange(range), length: lineLength - NSMaxRange(range))
                add([.foregroundColor: EditorStyle.calloutColor(type)], title)
                addTrait(.boldFontMask, range: clamp(title), in: result)
            case .fence:
                add([.foregroundColor: NSColor.tertiaryLabelColor], range)
            case .thematicBreak:
                if !isRevealed { add([.foregroundColor: NSColor.clear], range) }
            case .tableRule:
                add(isRevealed ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, range)
            case .codeToken(let token):
                add([.foregroundColor: EditorStyle.color(for: token)], range)
            case .reminder(let time):
                // A pill like a tag's, red once its time has passed while the item is open; off the caret line the
                // parentheses step aside as markup does, the `@` staying as its sign.
                let color = (time.date().map { $0 <= Date() } ?? false) ? NSColor.systemRed : NSColor.systemOrange
                add(
                    [.foregroundColor: color, .backgroundColor: color.withAlphaComponent(EditorLook.pillOpacity)], range
                )
                if !isRevealed {
                    add(hidden, NSRange(location: range.location, length: 1))
                    add(hidden, NSRange(location: NSMaxRange(range) - 1, length: 1))
                }
            case .heading, .codeBlock, .syntax:
                break
            }
        }
        for span in spans where span.kind == .syntax {
            add(isRevealed ? [.foregroundColor: NSColor.tertiaryLabelColor] : hidden, span.range)
        }
        return result
    }

    // MARK: Decorations

    /// What is drawn around the line, its colours resolved for `appearance`; its picture and table grid are the
    /// editor's to add.
    func decorations(
        line: MarkdownDocument.Line, spans: [Span], isRevealed: Bool, appearance: NSAppearance, copyLabel: String? = nil
    ) -> Decorations {
        var decorations = Decorations()
        let info = line.info
        if case .fence(_, isOpening: true) = info.block { decorations.copyLabel = copyLabel }
        switch info.block {
        case .code, .fence(_, isOpening: true): decorations.coversEmptyLastLine = info.quoteDepth == 0  // `>` ends it
        default: break
        }
        appearance.performAsCurrentDrawingAppearance {
            decorations.markerColor = NSColor.secondaryLabelColor.cgColor
            decorations.accentColor = style.accent.cgColor
            switch info.block {
            case .code, .fence: decorations.background = NSColor.quaternarySystemFill.cgColor
            case .thematicBreak where !isRevealed: decorations.horizontalRule = NSColor.separatorColor.cgColor
            // A row showing its Markdown is set on a tint across the text, as code is, inside its table.
            case .table where isRevealed: decorations.background = NSColor.quaternarySystemFill.cgColor
            default: break
            }
            if let callout = info.callout {
                let color = EditorStyle.calloutColor(callout)
                decorations.background = color.withAlphaComponent(EditorLook.calloutOpacity).cgColor
                decorations.barColor = color.cgColor
                decorations.quoteBars = isRevealed ? 0 : 1
            } else if info.quoteDepth > 0, !isRevealed {
                decorations.quoteBars = info.quoteDepth
                decorations.barColor = NSColor.tertiaryLabelColor.cgColor
            }
        }
        guard !isRevealed else { return decorations }
        for span in spans {
            switch span.kind {
            case .listMarker(isOrdered: false) where info.listItem?.isChecked == nil:
                decorations.bulletOffset = span.range.location
            case .taskMarker(let isChecked):
                decorations.checkbox = .init(offset: span.range.location, isChecked: isChecked)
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
        var lineColor = CGColor.clear
        var headerFill = CGColor.clear
        appearance.performAsCurrentDrawingAppearance {
            lineColor = NSColor.tertiaryLabelColor.cgColor
            headerFill = NSColor.quaternarySystemFill.cgColor
        }
        return Decorations.TableGrid(
            edges: edges, isHeader: isHeader, isLast: isLast, closesBottom: closesBottom,
            padding: style.tableCellPadding, lineColor: lineColor, headerFill: headerFill)
    }

    // MARK: Tables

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
        let font = table.row == .header ? headerFont : style.baseFont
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

    // MARK: Fonts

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
