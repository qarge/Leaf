// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// One suggestion: the row the list shows and the text it types.
struct Suggestion: Equatable, Sendable {
    let label: String
    let insert: String
}

/// The list of suggestions shown under a partial `:shortcode`, `[[note name` or `#tag`. It never becomes key: the
/// text view keeps the keyboard, and the editor forwards arrow keys, Return, Tab and Esc to it.
final class CompletionPanel: NSPanel {
    private final class Row: NSView {
        let label: NSTextField
        var onClick: (() -> Void)?
        /// Called when the pointer moves onto the row, so it becomes the selected one.
        var onHover: (() -> Void)?
        var isSelected = false {
            didSet { updateColors() }
        }

        init(_ suggestion: Suggestion) {
            label = NSTextField(labelWithString: suggestion.label)
            super.init(frame: .zero)
            wantsLayer = true
            layer?.cornerRadius = 5
            label.font = .systemFont(ofSize: 13)
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: Self.height),
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
            updateColors()
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        static let height: CGFloat = 24

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { onClick?() }
        override func mouseEntered(with event: NSEvent) { onHover?() }

        /// The pointer selects the row it is over, like a menu does.
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            for area in trackingAreas { removeTrackingArea(area) }
            addTrackingArea(
                NSTrackingArea(
                    rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        /// The panel floats over the text view, which would otherwise keep the I-beam.
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .arrow)
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            updateColors()
        }

        private func updateColors() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = isSelected ? NSColor.selectedContentBackgroundColor.cgColor : nil
            }
            label.textColor = isSelected ? .alternateSelectedControlTextColor : .labelColor
        }
    }

    private let stack = NSStackView()

    /// What VoiceOver calls the list; the app sets it in the user's language.
    var listLabel = "Suggestions" {
        didSet { stack.setAccessibilityLabel(listLabel) }
    }
    private var rows: [Row] = []
    private(set) var entries: [Suggestion] = []
    private(set) var selectedIndex = 0
    var onPick: ((Suggestion) -> Void)?

    static let width: CGFloat = 260

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 100),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: true)
        level = .popUpMenu
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: Self.width, height: 100))
        background.material = .menu
        background.state = .active
        // A corner radius on the layer leaves a sharp white corner outside the blur; a mask image does not.
        background.maskImage = Self.roundedMask(radius: 8)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setAccessibilityLabel(listLabel)
        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
        ])
        contentView = background
    }

    /// A resizable rounded-rectangle mask for `NSVisualEffectView`.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    override var canBecomeKey: Bool { false }

    /// Shows `entries` under (or, near the bottom of the screen, above) `anchor`, in screen coordinates.
    func show(_ entries: [Suggestion], near anchor: NSRect, parent: NSWindow) {
        if entries != self.entries {
            self.entries = entries
            for row in rows { row.removeFromSuperview() }
            rows = entries.enumerated().map { index, entry in
                let row = Row(entry)
                row.onClick = { [weak self] in self?.onPick?(entry) }
                row.onHover = { [weak self] in self?.select(index) }
                stack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalToConstant: Self.width - 8).isActive = true
                return row
            }
            select(0)
        }
        let size = NSSize(width: Self.width, height: CGFloat(entries.count) * Row.height + 8)
        var origin = NSPoint(x: anchor.minX, y: anchor.minY - size.height - 4)
        if let screen = parent.screen, origin.y < screen.visibleFrame.minY {
            origin.y = anchor.maxY + 4
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        if self.parent !== parent {
            self.parent?.removeChildWindow(self)
            parent.addChildWindow(self, ordered: .above)
        }
        orderFront(nil)
    }

    func hide() {
        parent?.removeChildWindow(self)
        orderOut(nil)
    }

    var selectedEntry: Suggestion? {
        entries.indices.contains(selectedIndex) ? entries[selectedIndex] : nil
    }

    func moveSelection(by delta: Int) {
        guard !entries.isEmpty else { return }
        select(min(max(selectedIndex + delta, 0), entries.count - 1))
    }

    private func select(_ index: Int) {
        selectedIndex = index
        for (position, row) in rows.enumerated() { row.isSelected = position == index }
    }
}
