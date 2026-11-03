// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Carbon.HIToolbox
import LeafCore
import SwiftUI

/// A menu of choices under a small header, drawn like `ActionMenu`: an icon beside each choice, a grey highlight
/// under the pointer that deepens while pressed, and a check at the right of the chosen one.
struct ChoiceMenu<Value: Hashable>: View {
    struct Choice {
        let value: Value
        let label: LocalizedStringKey
        let systemImage: String
        /// A colour of its own for the icon, such as a label's; otherwise the accent when chosen, muted when not.
        var tint: Color?
    }

    /// A small header; none for a menu that drops from a button already naming the choice.
    let title: LocalizedStringKey?
    let choices: [Choice]
    @Binding var selection: Value
    /// At least as wide as the button it drops from.
    var minWidth: CGFloat = 210
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.leafCaption)
                    .foregroundStyle(Look.faint)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
            }
            ForEach(choices.indices, id: \.self) { index in
                let choice = choices[index]
                ChoiceRow(
                    title: Text(choice.label), systemImage: choice.systemImage, tint: choice.tint,
                    chosen: choice.value == selection
                ) {
                    selection = choice.value
                    dismiss()
                }
            }
        }
        .padding(6)
        .frame(minWidth: minWidth)
        .fixedSize()
        .pointerStyle(.default)
    }
}

/// One row of a menu of choices: an icon, the name, and a check at the right when it is the chosen one.
struct ChoiceRow: View {
    let title: Text
    let systemImage: String
    var tint: Color?
    let chosen: Bool
    /// In place of the check, room at the right end for a button laid over the row, such as a notebook's pencil, or
    /// 0 for neither: a menu whose icons light up for the chosen row needs no check.
    var accessoryWidth: CGFloat?
    /// Lit while the pointer is on that button, so the row stays highlighted around it.
    var lit = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(
                        tint.map { AnyShapeStyle($0) }
                            ?? (chosen ? AnyShapeStyle(Look.accent) : AnyShapeStyle(Look.muted))
                    )
                    // Lower than the text's line, so the text alone sets the row's height: a light bulb or a hammer
                    // is up to 19 points tall, and its row grew past the others (the owner's report of 2026-10-12).
                    .frame(width: 18, height: 16)
                title.font(.leafBody).lineLimit(1)
                Spacer(minLength: 12)
                if let accessoryWidth {
                    Color.clear.frame(width: accessoryWidth, height: 1)
                } else {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                        .opacity(chosen ? 1 : 0)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false, lit: lit))
        .accessibilityLabel(title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A menu of actions, each with an icon: a note's right-click menu, the table's and the note's More menus. Rows light up grey under the pointer and
/// darker while pressed, like every menu in the sheet; a destructive action is red, set apart by a line.
struct ActionMenu: View {
    struct Item {
        let title: LocalizedStringKey
        let systemImage: String
        var destructive = false
        /// A line above it.
        var separated = false
        /// Shown dimmed, and does nothing: it cannot apply here.
        var disabled = false
        /// A mode that is on or off: a check at the row's end while it is on.
        var checked: Bool?
        /// Choices that unfold under it on a click, the menu staying open (Delete When Unused, the owner's choice of
        /// 2026-10-15). A choice is drawn without an icon, its title under the item's.
        var unfolds: [Item] = []
        /// A line of small print under the title, such as the day a self-deleting note goes.
        var detail: Text?
        var action: () -> Void = {}
    }

    let items: [Item]
    /// A note's colour label, chosen from a row of swatches above the actions.
    var colorLabel: (current: NoteColor?, choose: (NoteColor?) -> Void)?
    let dismiss: () -> Void
    /// The item whose choices show.
    @State private var unfolded: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let colorLabel {
                ColorLabelRow(current: colorLabel.current) { color in
                    dismiss()
                    colorLabel.choose(color)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .accessibilityIdentifier("colorLabelRow")
            }
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                if item.separated { Divider().padding(.horizontal, 8).padding(.vertical, 3) }
                row(item, unfolded: item.unfolds.isEmpty ? nil : unfolded == index) {
                    guard item.unfolds.isEmpty else {
                        return withAnimation(.snappy(duration: 0.2)) { unfolded = unfolded == index ? nil : index }
                    }
                    dismiss()
                    item.action()
                }
                if unfolded == index {
                    ForEach(item.unfolds.indices, id: \.self) { choice in
                        row(item.unfolds[choice], indented: true) {
                            dismiss()
                            item.unfolds[choice].action()
                        }
                    }
                }
            }
        }
        .padding(6)
        .frame(minWidth: 210)
        .fixedSize()
        .pointerStyle(.default)
    }

    /// - Parameters:
    ///   - unfolded: for an item with choices, whether they show (its chevron points down); nil for any other item.
    ///   - indented: a choice under its item: no icon, its title under the item's.
    private func row(_ item: Item, unfolded: Bool? = nil, indented: Bool = false, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            HStack(spacing: 10) {
                if indented {
                    Color.clear.frame(width: 18, height: 16)
                } else {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(Look.muted))
                        .frame(width: 18, height: 16)  // as in `ChoiceRow`: the pin is taller than the text
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.leafBody)
                        .foregroundStyle(item.destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    if let detail = item.detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                }
                Spacer(minLength: 0)
                if let unfolded {
                    // Redrawn in ink, never turned: icons do not move (the owner's rule of 2026-10-13).
                    InkSymbol(unfolded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Look.muted)
                } else if item.checked == true {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Look.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .disabled(item.disabled)
        .opacity(item.disabled ? 0.4 : 1)
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(spokenValue(of: item, unfolded: unfolded))
        .accessibilityIdentifier("noteMenuItem")
    }

    /// On or Off for a mode; for an item with choices, whether they show, as its chevron does; then the small print.
    private func spokenValue(of item: Item, unfolded: Bool?) -> Text {
        if let checked = item.checked { return Text(checked ? "On" : "Off") }
        guard let unfolded else { return item.detail ?? Text(verbatim: "") }
        let state = Text(unfolded ? "Expanded" : "Collapsed")
        return item.detail.map { state + Text(verbatim: ", ") + $0 } ?? state
    }
}

/// Watches the sheet's clicks and scrolls while a menu is open (see `GalleryView.menuEvent`). A local monitor sees each
/// event before any view does, so a right-click can close one menu and still open the next.
final class MenuEvents {
    /// The facts of an event that the decision needs; the event itself stays on its own path.
    struct Event {
        let type: NSEvent.EventType
        let locationInWindow: NSPoint
        let windowNumber: Int
        let isSecondary: Bool
        /// Esc, when the monitor watches the keys too.
        let isEscape: Bool
    }

    /// Measured as the menu is laid out; kept out of SwiftUI's state, so it never redraws the gallery.
    var menuSize = CGSize.zero
    private var monitor: Any?

    /// `escape` also hands over Esc, for a menu whose view never holds the keyboard.
    func start(escape: Bool = false, _ decide: @escaping @MainActor (Event) -> Bool) {
        stop()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitor = NSEvent.addLocalMonitorForEvents(matching: escape ? clicks.union(.keyDown) : clicks) { event in
            if event.type == .keyDown, event.keyCode != UInt16(kVK_Escape) { return event }
            let facts = Event(
                type: event.type, locationInWindow: event.locationInWindow, windowNumber: event.windowNumber,
                isSecondary: event.type == .rightMouseDown
                    || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)),
                isEscape: event.type == .keyDown)
            let goesOn = MainActor.assumeIsolated { decide(facts) }
            return goesOn ? event : nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// The answer for a menu or a bubble dropping from a button: clicks on it and on the button go on; anything else,
    /// or Esc, closes it, and only a scroll or a right-click goes on after that.
    static func decide(_ event: Event, inside anchors: [ViewAnchor], close: () -> Void) -> Bool {
        if event.isEscape {
            close()
            return false
        }
        for anchor in anchors {
            guard let view = anchor.view, view.window?.windowNumber == event.windowNumber else { continue }
            if view.bounds.contains(view.convert(event.locationInWindow, from: nil)) { return true }
        }
        close()
        return event.type == .scrollWheel || event.isSecondary
    }
}

/// Holds a SwiftUI view's AppKit view, found by `AnchorView`, to turn a click's window position into its
/// coordinates.
final class ViewAnchor {
    weak var view: NSView?
}

struct AnchorView: NSViewRepresentable {
    let anchor: ViewAnchor

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }

    private final class PassThroughView: NSView {
        override var isFlipped: Bool { true }  // top-left origin, like SwiftUI
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
