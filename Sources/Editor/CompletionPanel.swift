// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The list of suggestions shown under a partial `:shortcode`, `[[note name` or `#tag`. It never becomes key: the
/// text view keeps the keyboard, and the editor forwards arrow keys, Return, Tab and Esc to it.
final class CompletionPanel: NSPanel {
    /// One suggestion of the list.
    private final class Row: NSView {
        static let height: CGFloat = 24
        /// The text's distance from the row's sides, in points.
        private static let inset: CGFloat = 8

        let label: NSTextField
        /// Called on a click, which takes the suggestion.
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
            layer?.cornerRadius = EditorLook.Radius.small
            label.font = EditorLook.suggestionFont
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: Self.height),
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
                label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.inset),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
            updateColors()
        }

        required init?(coder: NSCoder) { fatalError("not used") }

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

    /// The list's width, in points.
    private static let width: CGFloat = 260
    /// Around the rows, in points: the panel's corners stay concentric with theirs (DS-2.3).
    private static let inset = EditorLook.Radius.medium - EditorLook.Radius.small
    /// Between the text and the panel, in points.
    private static let gap: CGFloat = 4
    private static let material = NSVisualEffectView.Material.menu

    private let stack = NSStackView()
    /// What VoiceOver calls the list; the app sets it in the user's language.
    var listLabel = "" {
        didSet { stack.setAccessibilityLabel(listLabel) }
    }
    private var rows: [Row] = []
    /// The suggestions listed, in order.
    private(set) var entries: [Suggestion] = []
    /// The place in `entries` of the selected one.
    private var selectedIndex = 0
    /// Called with the suggestion a click takes.
    var onPick: ((Suggestion) -> Void)?

    /// An empty list, out of view until `show(_:near:parent:)`.
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Row.height),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: true)
        level = .popUpMenu
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: Self.width, height: Row.height))
        background.material = Self.material
        background.state = .active
        // A corner radius on the layer leaves a sharp white corner outside the blur; a mask image does not.
        background.maskImage = Self.roundedMask(radius: EditorLook.Radius.medium)

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.edgeInsets = NSEdgeInsets(
            top: Self.inset, left: Self.inset, bottom: Self.inset, right: Self.inset)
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

    // MARK: Showing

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
                row.widthAnchor.constraint(equalToConstant: Self.width - 2 * Self.inset).isActive = true
                return row
            }
            select(0)
        }
        let size = NSSize(width: Self.width, height: CGFloat(entries.count) * Row.height + 2 * Self.inset)
        var origin = NSPoint(x: anchor.minX, y: anchor.minY - size.height - Self.gap)
        if let screen = parent.screen, origin.y < screen.visibleFrame.minY {
            origin.y = anchor.maxY + Self.gap
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        if self.parent !== parent {
            self.parent?.removeChildWindow(self)
            parent.addChildWindow(self, ordered: .above)
        }
        orderFront(nil)
    }

    /// Takes the list off the screen.
    func hide() {
        parent?.removeChildWindow(self)
        orderOut(nil)
    }

    // MARK: Selection

    /// The suggestion Return takes.
    var selectedEntry: Suggestion? {
        entries.indices.contains(selectedIndex) ? entries[selectedIndex] : nil
    }

    /// Selects the row `delta` places away, stopping at both ends.
    func moveSelection(by delta: Int) {
        guard !entries.isEmpty else { return }
        select(min(max(selectedIndex + delta, 0), entries.count - 1))
    }

    private func select(_ index: Int) {
        selectedIndex = index
        for (position, row) in rows.enumerated() { row.isSelected = position == index }
    }
}
