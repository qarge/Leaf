// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import MarkdownEngine

/// The face of the note text. All of these ship with macOS, so no font files are bundled.
public enum EditorFont: String, CaseIterable, Sendable {
    case system
    case rounded
    case serif
    case monospaced

    var design: NSFontDescriptor.SystemDesign {
        switch self {
        case .system: .default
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
    /// Indentation per block quote level while its `>` markers are hidden.
    var quoteIndent: CGFloat = 16

    public init() {}

    var baseFont: NSFont { Self.font(font.design, size: fontSize) }
    /// Code always stays monospaced, whatever the text face is.
    var codeFont: NSFont { .monospacedSystemFont(ofSize: (fontSize * 0.92).rounded(), weight: .regular) }

    func headingFont(level: Int) -> NSFont {
        let scale: [CGFloat] = [1.6, 1.4, 1.25, 1.1, 1.0, 0.95]
        return Self.font(font.design, size: (fontSize * scale[level - 1]).rounded(), weight: .bold)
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

    func paragraphStyle(headIndent: CGFloat = 0, firstLineIndent: CGFloat = 0, spacingBefore: CGFloat = 0)
        -> NSParagraphStyle
    {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = fontSize * lineSpacing
        style.headIndent = headIndent
        style.firstLineHeadIndent = firstLineIndent
        style.paragraphSpacingBefore = spacingBefore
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

    struct Checkbox: Sendable, Equatable {
        var offset: Int
        var checked: Bool
    }

    var isEmpty: Bool {
        background == nil && quoteBars == 0 && bulletOffset == nil && checkbox == nil && horizontalRule == nil
            && copyLabel == nil
    }
}

/// Builds the display-only attributes of one paragraph from MarkdownEngine spans (ADR-0011).
struct ParagraphStyler {
    let style: EditorStyle

    private var hidden: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 0.01), .foregroundColor: NSColor.clear]
    }

    /// - Parameters:
    ///   - paragraph: the paragraph text including its separator, starting at the line start.
    ///   - active: the caret is on this line, so its syntax is shown.
    func attributedParagraph(
        _ paragraph: String, line: MarkdownDocument.Line, spans: [Span], active: Bool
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
        switch info.block {
        case .heading(let level):
            add([.font: style.headingFont(level: level)], whole)
            spacingBefore = style.fontSize * 0.5
        case .code, .fence:
            add([.font: style.codeFont], whole)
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
                .paragraphStyle: style.paragraphStyle(
                    headIndent: headIndent, firstLineIndent: quoteIndent, spacingBefore: spacingBefore)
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
                        .foregroundColor: NSColor.systemTeal,
                        .backgroundColor: NSColor.systemTeal.withAlphaComponent(0.12),
                    ], range)
            case .image:
                add([.foregroundColor: NSColor.secondaryLabelColor], range)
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
            case .codeToken(let token):
                add([.foregroundColor: EditorStyle.color(for: token)], range)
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
            decorations.accentColor = NSColor.controlAccentColor.cgColor
            switch info.block {
            case .code, .fence: decorations.background = NSColor.quaternarySystemFill.cgColor
            case .thematicBreak where !active: decorations.horizontalRule = NSColor.separatorColor.cgColor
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
