// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// Draws block decorations behind and over a paragraph: code and callout backgrounds, quote bars, list bullets,
/// checkboxes, horizontal rules, the grid of a table row and pictures. The characters it covers stay in the text,
/// transparent and full width. A table or a picture wider than the text is drawn moved sideways and cut at the
/// text's edges.
///
/// Not main-actor isolated: TextKit 2 may lay out and draw fragments off the main thread (ADR-0011),
/// so everything it draws is captured, already resolved, in `decorations`.
nonisolated final class DecoratedLayoutFragment: NSTextLayoutFragment {
    /// The room above and below a picture, half on each side, in points.
    private static let pictureSpacing: CGFloat = 8
    /// The corner of a picture that resizes it, as a square around the corner, in points.
    static let handleSide: CGFloat = 18
    /// The scroll bar's thickness and its shortest length, and the gap above it, in points.
    private static let barHeight = 2 * EditorLook.Radius.scrollBar
    private static let shortestBar: CGFloat = 24
    private static let barGap: CGFloat = 3
    /// A quote bar's width and its place in its level's indent, in points.
    private static let quoteBarWidth: CGFloat = 3
    private static let quoteBarInset: CGFloat = 2
    /// A horizontal rule's distance from both edges of the text, in points.
    private static let ruleInset: CGFloat = 4
    /// The knob's distance from the picture's edges, in points.
    private static let knobInset: CGFloat = 3
    /// How far past a picture's edges its hover frame may reach when it is cut at the text's, in points.
    private static let hoverRoom: CGFloat = 2
    /// A checkbox's tick, its points as shares of the box's side.
    private static let tick = [CGPoint(x: 0.26, y: 0.52), CGPoint(x: 0.43, y: 0.70), CGPoint(x: 0.75, y: 0.32)]

    /// What to draw, resolved already.
    let decorations: Decorations
    private let quoteIndent: CGFloat

    /// A fragment that draws `decorations` with its text.
    /// - Parameter quoteIndent: how far each level of a quote moves the text in, so its bars stand in that room.
    init(textElement: NSTextElement, range: NSTextRange?, decorations: Decorations, quoteIndent: CGFloat) {
        self.decorations = decorations
        self.quoteIndent = quoteIndent
        super.init(textElement: textElement, range: range)
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    // MARK: Geometry

    /// A picture's room is its line's paragraph spacing (`room(for:in:)`), so TextKit lays out what follows under it —
    /// the next line, and the empty line it adds after a line break at the very end, where the caret goes after
    /// Return. TextKit leaves out the spacing after the text's last paragraph: there the fragment still reaches the
    /// picture's bottom, so the view scrolls to all of it.
    override var layoutFragmentFrame: CGRect {
        var frame = super.layoutFragmentFrame
        if let picture = pictureFrame {
            let bar = decorations.sideways?.showsBar == true ? EditorLook.sidewaysRoom : 0
            frame.size.height = max(frame.size.height, picture.maxY + Self.pictureSpacing / 2 + bar)
        }
        return frame
    }

    /// A table's first row in the text has no room above it, so its cell reaches above the fragment.
    override var renderingSurfaceBounds: CGRect {
        let above = (decorations.table?.padding ?? 0) + 1
        return super.renderingSurfaceBounds.union(
            CGRect(
                x: -layoutFragmentFrame.minX, y: -above, width: containerWidth,
                height: layoutFragmentFrame.height + above + EditorLook.sidewaysRoom))
    }

    /// How far down the paragraph's background reaches: as far as its other marks, or over the empty last line too when
    /// code is open there.
    var backgroundHeight: CGFloat { decorations.coversEmptyLastLine ? layoutFragmentFrame.height : markedHeight }

    /// How far down what marks the paragraph reaches: a quote's bars, a rule. Not over the empty line TextKit adds
    /// after a line break at the very end, which is no part of it.
    var markedHeight: CGFloat {
        guard textLineFragments.count > 1, textLineFragments.last?.characterRange.length == 0 else {
            return layoutFragmentFrame.height
        }
        return textLineFragments.dropLast().last?.typographicBounds.maxY ?? 0
    }

    /// Where the picture is drawn, in fragment coordinates, moved by its sideways offset.
    var pictureFrame: CGRect? {
        guard let picture = decorations.picture else { return nil }
        // Under the last line that holds text, however many the markup wraps to; not under the empty line TextKit adds
        // after a line break at the very end, which comes after the picture's room.
        let textBottom =
            textLineFragments.filter { $0.characterRange.length > 0 }.map(\.typographicBounds.maxY).max() ?? 0
        return CGRect(
            x: -(decorations.sideways?.offset ?? 0), y: textBottom + Self.pictureSpacing / 2, width: picture.size.width,
            height: picture.size.height)
    }

    /// The room a picture takes under its line, its bar included when it is wider than the text.
    static func room(for picture: Decorations.Picture, in viewport: CGFloat) -> CGFloat {
        picture.size.height + pictureSpacing
            + (picture.size.width > viewport + EditorLook.tolerance ? EditorLook.sidewaysRoom : 0)
    }

    /// Where the copy label of a code fence is drawn, in fragment coordinates. Shared with click hit-testing.
    static func copyLabelFrame(_ label: String, line: CGRect, containerWidth: CGFloat, fragmentMinX: CGFloat) -> CGRect
    {
        let size = (label as NSString).size(withAttributes: [.font: EditorLook.copyLabelFont])
        return CGRect(
            x: containerWidth - fragmentMinX - size.width - EditorLook.copyLabelInset, y: line.midY - size.height / 2,
            width: size.width, height: size.height)
    }

    private var containerWidth: CGFloat {
        textLayoutManager?.textContainer?.size.width ?? layoutFragmentFrame.width
    }

    // MARK: Drawing

    override func draw(at point: CGPoint, in context: CGContext) {
        let full = CGRect(
            x: point.x - layoutFragmentFrame.minX, y: point.y, width: containerWidth, height: markedHeight)
        context.saveGState()
        if decorations.isDimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        if let background = decorations.background {
            context.setFillColor(background)
            context.fill(CGRect(origin: full.origin, size: CGSize(width: full.width, height: backgroundHeight)))
        }
        if decorations.quoteBars > 0, let color = decorations.barColor {
            context.setFillColor(color)
            for level in 0..<decorations.quoteBars {
                context.fill(
                    CGRect(
                        x: full.minX + CGFloat(level) * quoteIndent + Self.quoteBarInset, y: full.minY,
                        width: Self.quoteBarWidth, height: full.height))
            }
        }
        if let rule = decorations.horizontalRule {
            context.setFillColor(rule)
            context.fill(
                CGRect(
                    x: full.minX + Self.ruleInset, y: full.midY.rounded(), width: full.width - 2 * Self.ruleInset,
                    height: EditorLook.Stroke.line))
        }
        context.restoreGState()

        if let table = decorations.table {
            drawTableRow(table, at: point, in: context)
            return
        }
        super.draw(at: point, in: context)

        // The text dims through its colours; only what is drawn here takes the alpha.
        context.saveGState()
        defer { context.restoreGState() }
        if decorations.isDimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        if let picture = decorations.picture, let local = pictureFrame {
            let frame = local.offsetBy(dx: point.x, dy: point.y)
            context.saveGState()
            if let sideways = decorations.sideways {
                context.clip(
                    to: CGRect(
                        x: point.x, y: frame.minY - Self.hoverRoom, width: sideways.viewport,
                        height: frame.height + 2 * Self.hoverRoom))
            }
            context.saveGState()
            // The context is flipped: draw the image the right way up.
            context.translateBy(x: 0, y: frame.midY)
            context.scaleBy(x: 1, y: -1)
            context.draw(
                picture.image, in: CGRect(origin: CGPoint(x: frame.minX, y: -frame.height / 2), size: frame.size))
            context.restoreGState()
            if decorations.isPictureHovered, let accent = decorations.accentColor {
                drawHandle(on: frame, accent, context)
            }
            context.restoreGState()
            if let sideways = decorations.sideways {
                drawBar(sideways, x: point.x, y: frame.maxY + Self.barGap, in: context)
            }
        }

        guard let line = textLineFragments.first else { return }
        let bounds = line.typographicBounds
        func characterOrigin(_ offset: Int) -> CGPoint {
            let location = line.locationForCharacter(at: offset)
            return CGPoint(x: point.x + bounds.minX + location.x, y: point.y + bounds.minY)
        }
        context.saveGState()
        defer { context.restoreGState() }
        if let label = decorations.copyLabel, let color = decorations.markerColor {
            let frame = Self.copyLabelFrame(
                label, line: bounds, containerWidth: containerWidth, fragmentMinX: layoutFragmentFrame.minX)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            NSAttributedString(
                string: label,
                attributes: [
                    .font: EditorLook.copyLabelFont, .foregroundColor: NSColor(cgColor: color) ?? .secondaryLabelColor,
                ]
            ).draw(at: CGPoint(x: point.x + frame.minX, y: point.y + frame.minY))
            NSGraphicsContext.restoreGraphicsState()
        }
        if let offset = decorations.bulletOffset, let color = decorations.markerColor {
            let origin = characterOrigin(offset)
            context.setFillColor(color)
            let side = EditorLook.bulletSide
            context.fillEllipse(
                in: CGRect(x: origin.x, y: origin.y + (bounds.height - side) / 2, width: side, height: side))
        }
        if let checkbox = decorations.checkbox {
            let origin = characterOrigin(checkbox.offset)
            let side = min(EditorLook.checkboxSide, bounds.height)
            let box = CGRect(x: origin.x + 1, y: origin.y + (bounds.height - side) / 2, width: side, height: side)
            let inset = EditorLook.Stroke.mark / 2
            let radius = EditorLook.Radius.checkbox
            let path = CGPath(
                roundedRect: box.insetBy(dx: inset, dy: inset), cornerWidth: radius, cornerHeight: radius,
                transform: nil)
            if checkbox.isChecked, let accent = decorations.accentColor {
                context.setFillColor(accent)
                context.addPath(path)
                context.fillPath()
                // The context is flipped: y grows downwards.
                context.setStrokeColor(EditorLook.onAccent)
                context.setLineWidth(EditorLook.Stroke.mark)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.addLines(
                    between: Self.tick.map {
                        CGPoint(x: box.minX + box.width * $0.x, y: box.minY + box.height * $0.y)
                    })
                context.strokePath()
            } else if let color = decorations.markerColor {
                context.setStrokeColor(color)
                context.setLineWidth(EditorLook.Stroke.line)
                context.addPath(path)
                context.strokePath()
            }
        }
    }

    /// A row of a table in its grid: the cells' lines, the header's tint and the text, moved left by the table's
    /// sideways offset and cut at the edges of the text.
    private func drawTableRow(_ table: Decorations.TableGrid, at point: CGPoint, in context: CGContext) {
        guard let left = table.edges.first, let right = table.edges.last else {
            return super.draw(at: point, in: context)
        }
        let viewport = decorations.sideways?.viewport ?? containerWidth
        let line = textLineFragments.first?.typographicBounds ?? .zero
        let box = CGRect(
            x: point.x + left, y: point.y + line.minY - table.padding, width: right - left,
            height: line.height + 2 * table.padding)
        // The outline's round corners close the grid at the header and at the last row; between them the rect
        // reaches past the row, so only its straight sides show.
        let stroke = EditorLook.Stroke.line
        // At most half of a narrow table: macOS 27 fits corners that are too wide itself, older ones trapped on them.
        let radius = max(0, min(EditorLook.Radius.small, (min(box.width, box.height) - stroke) / 2))
        var outline = box
        if !table.isHeader {
            outline.origin.y -= 2 * radius
            outline.size.height += 2 * radius
        }
        if !table.isLast { outline.size.height += 2 * radius }
        let path = CGPath(
            roundedRect: outline.insetBy(dx: stroke / 2, dy: stroke / 2), cornerWidth: radius, cornerHeight: radius,
            transform: nil)

        context.saveGState()
        context.clip(to: CGRect(x: point.x - 1, y: box.minY - 1, width: viewport + 2, height: box.height + 2))
        context.translateBy(x: -(decorations.sideways?.offset ?? 0), y: 0)
        if table.isHeader {
            context.saveGState()
            if decorations.isDimmed { context.setAlpha(MarkdownEditor.focusDimming) }
            context.clip(to: box)
            context.addPath(path)
            context.setFillColor(table.headerFill)
            context.fillPath()
            context.restoreGState()
        }
        super.draw(at: point, in: context)
        context.saveGState()
        if decorations.isDimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        context.clip(to: box)
        context.setFillColor(table.lineColor)
        for edge in table.edges.dropFirst().dropLast() {
            context.fill(CGRect(x: point.x + edge - stroke / 2, y: box.minY, width: stroke, height: box.height))
        }
        if !table.isHeader { context.fill(CGRect(x: box.minX, y: box.minY, width: box.width, height: stroke)) }
        if table.closesBottom, !table.isLast {
            context.fill(CGRect(x: box.minX, y: box.maxY - stroke, width: box.width, height: stroke))
        }
        context.addPath(path)
        context.setStrokeColor(table.lineColor)
        context.setLineWidth(stroke)
        context.strokePath()
        context.restoreGState()
        context.restoreGState()
        if let sideways = decorations.sideways, sideways.showsBar {
            drawBar(sideways, x: point.x, y: box.maxY + Self.barGap, in: context)
        }
    }

    /// A thin bar under a block wider than the text: its length is the share of the block that shows, its place
    /// how far along it is.
    private func drawBar(_ sideways: Decorations.Sideways, x: CGFloat, y: CGFloat, in context: CGContext) {
        guard sideways.showsBar, sideways.contentWidth > sideways.viewport else { return }
        let track = sideways.viewport
        let length = max(Self.shortestBar, track * track / sideways.contentWidth)
        let position = (track - length) * sideways.offset / (sideways.contentWidth - track)
        let bar = CGRect(x: x + position, y: y, width: length, height: Self.barHeight)
        context.saveGState()
        if decorations.isDimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        context.setFillColor(EditorLook.scrollBar)
        let radius = EditorLook.Radius.scrollBar
        context.addPath(CGPath(roundedRect: bar, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
        context.restoreGState()
    }

    /// The outline of a picture under the pointer, and the knob in its lower right corner that resizes it.
    private func drawHandle(on frame: CGRect, _ accent: CGColor, _ context: CGContext) {
        context.setStrokeColor(accent)
        context.setLineWidth(EditorLook.Stroke.mark)
        context.stroke(frame.insetBy(dx: EditorLook.Stroke.mark / 2, dy: EditorLook.Stroke.mark / 2))
        let side = EditorLook.knobSide
        let inset = side + Self.knobInset
        let knob = CGRect(x: frame.maxX - inset, y: frame.maxY - inset, width: side, height: side)
        context.setFillColor(EditorLook.onAccent)
        context.fillEllipse(in: knob)
        context.strokeEllipse(in: knob)
    }
}
