// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// Draws block decorations behind and over a paragraph: code and callout backgrounds, quote bars, list bullets,
/// checkboxes and horizontal rules. The characters it covers stay in the text, transparent and full width.
///
/// Not main-actor isolated: TextKit 2 may lay out and draw fragments off the main thread (ADR-0011),
/// so everything it draws is captured, already resolved, in `decorations`.
nonisolated final class DecoratedLayoutFragment: NSTextLayoutFragment {
    let decorations: Decorations
    private let quoteIndent: CGFloat

    init(textElement: NSTextElement, range: NSTextRange?, decorations: Decorations, quoteIndent: CGFloat) {
        self.decorations = decorations
        self.quoteIndent = quoteIndent
        super.init(textElement: textElement, range: range)
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    static var copyLabelFont: NSFont { .systemFont(ofSize: 11, weight: .medium) }

    /// Where the copy label of a code fence is drawn, in fragment coordinates. Shared with click hit-testing.
    static func copyLabelFrame(_ label: String, line: CGRect, containerWidth: CGFloat, fragmentMinX: CGFloat) -> CGRect
    {
        let size = (label as NSString).size(withAttributes: [.font: copyLabelFont])
        return CGRect(
            x: containerWidth - fragmentMinX - size.width - 10, y: line.midY - size.height / 2, width: size.width,
            height: size.height)
    }

    private var containerWidth: CGFloat {
        textLayoutManager?.textContainer?.size.width ?? layoutFragmentFrame.width
    }

    /// A picture hangs under the text line, so the fragment is taller than its text.
    override var layoutFragmentFrame: CGRect {
        var frame = super.layoutFragmentFrame
        if let image = decorations.image { frame.size.height += image.size.height + Self.imageSpacing }
        return frame
    }

    static let imageSpacing: CGFloat = 8

    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(
            CGRect(x: -layoutFragmentFrame.minX, y: 0, width: containerWidth, height: layoutFragmentFrame.height))
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        let full = CGRect(
            x: point.x - layoutFragmentFrame.minX, y: point.y, width: containerWidth, height: layoutFragmentFrame.height
        )
        context.saveGState()
        if decorations.dimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        if let background = decorations.background {
            context.setFillColor(background)
            context.fill(full)
        }
        if decorations.quoteBars > 0, let color = decorations.barColor {
            context.setFillColor(color)
            for level in 0..<decorations.quoteBars {
                context.fill(
                    CGRect(x: full.minX + CGFloat(level) * quoteIndent + 2, y: full.minY, width: 3, height: full.height)
                )
            }
        }
        if let rule = decorations.horizontalRule {
            context.setFillColor(rule)
            context.fill(CGRect(x: full.minX + 4, y: full.midY.rounded(), width: full.width - 8, height: 1))
        }
        context.restoreGState()

        super.draw(at: point, in: context)

        // The text dims through its colours; only what is drawn here takes the alpha.
        context.saveGState()
        defer { context.restoreGState() }
        if decorations.dimmed { context.setAlpha(MarkdownEditor.focusDimming) }
        if let picture = decorations.image {
            let textHeight = textLineFragments.first?.typographicBounds.height ?? 0
            let frame = CGRect(
                x: point.x, y: point.y + textHeight + Self.imageSpacing / 2, width: picture.size.width,
                height: picture.size.height)
            context.saveGState()
            // The context is flipped: draw the image the right way up.
            context.translateBy(x: 0, y: frame.midY)
            context.scaleBy(x: 1, y: -1)
            context.draw(
                picture.image, in: CGRect(origin: CGPoint(x: frame.minX, y: -frame.height / 2), size: frame.size))
            context.restoreGState()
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
                    .font: Self.copyLabelFont, .foregroundColor: NSColor(cgColor: color) ?? .secondaryLabelColor,
                ]
            ).draw(at: CGPoint(x: point.x + frame.minX, y: point.y + frame.minY))
            NSGraphicsContext.restoreGraphicsState()
        }
        if let offset = decorations.bulletOffset, let color = decorations.markerColor {
            let origin = characterOrigin(offset)
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(x: origin.x, y: origin.y + bounds.height / 2 - 2.5, width: 5, height: 5))
        }
        if let checkbox = decorations.checkbox {
            let origin = characterOrigin(checkbox.offset)
            let side = min(14, bounds.height)
            let box = CGRect(x: origin.x + 1, y: origin.y + (bounds.height - side) / 2, width: side, height: side)
            let path = CGPath(
                roundedRect: box.insetBy(dx: 0.75, dy: 0.75), cornerWidth: 3, cornerHeight: 3, transform: nil)
            if checkbox.checked, let accent = decorations.accentColor {
                context.setFillColor(accent)
                context.addPath(path)
                context.fillPath()
                // The context is flipped: y grows downwards.
                context.setStrokeColor(CGColor(gray: 1, alpha: 1))
                context.setLineWidth(1.8)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.move(to: CGPoint(x: box.minX + box.width * 0.26, y: box.minY + box.height * 0.52))
                context.addLine(to: CGPoint(x: box.minX + box.width * 0.43, y: box.minY + box.height * 0.70))
                context.addLine(to: CGPoint(x: box.minX + box.width * 0.75, y: box.minY + box.height * 0.32))
                context.strokePath()
            } else if let color = decorations.markerColor {
                context.setStrokeColor(color)
                context.setLineWidth(1.2)
                context.addPath(path)
                context.strokePath()
            }
        }
    }
}
