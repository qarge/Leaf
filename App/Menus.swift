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
                MenuRow(
                    title: Text(choice.label), systemImage: choice.systemImage, tint: choice.tint,
                    isSelected: choice.value == selection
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

/// A menu's glass panel (DS-3.4): its rows `xxs` apart under an optional header, inset by `Inset.menu`, at least
/// `menuMinWidth` wide.
struct MenuPanel<Content: View>: View {
    /// A small header; none for a menu that drops from a button already naming it.
    var title: Text?
    /// At least as wide as the button it drops from.
    var minWidth = Look.menuMinWidth
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Look.Space.xxs) {
            if let title {
                title
                    .font(.leafCaption)
                    .foregroundStyle(Look.faint)
                    .padding(.horizontal, Look.Space.l)
                    .padding(.top, Look.Space.s)
                    .padding(.bottom, Look.Space.xs)
            }
            content
        }
        .padding(Look.Inset.menu)
        .frame(minWidth: minWidth)
        .fixedSize()
        .pointerStyle(.default)
        .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.medium))
        .shadow(color: Look.Shadow.menu.color, radius: Look.Shadow.menu.radius, y: Look.Shadow.menu.y)
    }
}

/// One row of a menu (DS-3.4): an icon, the title with an optional detail under it, and at the right end a check, a
/// chevron or room for a button laid over the row. A destructive row is red; one that cannot act is dimmed and does
/// nothing. A grey highlight shows under the pointer and deepens while pressed.
struct MenuRow: View {
    /// What the row shows at its right end.
    enum Accessory {
        /// Nothing.
        case none
        /// A choice's check, shown while the row is selected; its room is kept otherwise, so the titles line up.
        case check
        /// A mode's check, shown while it is on; VoiceOver hears On or Off.
        case mode(isOn: Bool)
        /// A chevron for the choices that unfold under the row, pointing down while they show.
        case unfolds(isUnfolded: Bool)
        /// Room for a button laid over the row's end, such as a notebook's pencil, in place of the check: the
        /// selected row's icon takes the accent instead.
        case room(CGFloat)
    }

    let title: Text
    /// Nil keeps the icon's room empty: a choice unfolded under its item.
    var systemImage: String?
    /// A line of small print under the title, such as the day a self-deleting note goes.
    var detail: Text?
    /// A colour of its own for the icon, such as a label's; otherwise the accent when selected, muted when not.
    var tint: Color?
    var isSelected = false
    var isDestructive = false
    var isDisabled = false
    var accessory = Accessory.check
    /// Lit while the pointer is on the button laid over the row, so the row stays highlighted around it.
    var isLit = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Look.Space.l) {
                icon
                    // Lower than the text's line, so the text alone sets the row's height: a light bulb or a hammer
                    // is up to 19 points tall, and its row grew past the others (the owner's report, 2026-10-12).
                    .frame(width: Look.rowIcon.width, height: Look.rowIcon.height)
                VStack(alignment: .leading, spacing: Look.Space.xxs) {
                    title
                        .font(.leafBody)
                        .foregroundStyle(isDestructive ? Look.danger : Color.primary)
                        .lineLimit(1)
                    if let detail { detail.font(.leafCaption).foregroundStyle(Look.muted) }
                }
                Spacer(minLength: 0)
                trailing
            }
            .padding(Look.Inset.menuRow)
            .contentShape(Rectangle())
        }
        .buttonStyle(
            SoftButtonStyle(shape: RoundedRectangle(cornerRadius: Look.Radius.small), raised: false, lit: isLit)
        )
        .disabled(isDisabled)
        .opacity(isDisabled ? Look.disabled : 1)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var icon: some View {
        if let systemImage {
            Image(systemName: systemImage)
                .font(.leafIcon)
                .foregroundStyle(tint ?? (isDestructive ? Look.danger : isSelected ? Look.accent : Look.muted))
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch accessory {
        case .none:
            EmptyView()
        case .check:
            check.opacity(isSelected ? 1 : 0)
        case .mode(let isOn):
            check.opacity(isOn ? 1 : 0)
        case .unfolds(let isUnfolded):
            // Redrawn in ink, never turned: icons do not move (DS-2.16).
            InkSymbol(isUnfolded ? "chevron.down" : "chevron.right").font(.leafMark).foregroundStyle(Look.muted)
        case .room(let width):
            Color.clear.frame(width: width, height: 1)
        }
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.leafMark).foregroundStyle(Look.accent)
    }

    /// On or Off for a mode; for a row with choices, whether they show, as its chevron does; then the small print.
    private var spokenValue: Text {
        switch accessory {
        case .mode(let isOn):
            return Text(isOn ? "On" : "Off")
        case .unfolds(let isUnfolded):
            let state = Text(isUnfolded ? "Expanded" : "Collapsed")
            return detail.map { state + Text(verbatim: ", ") + $0 } ?? state
        default:
            return detail ?? Text(verbatim: "")
        }
    }
}

/// A line between groups of a menu's rows: `m` from the sides, `xs` above and below (DS-3.4).
struct MenuSeparator: View {
    var body: some View {
        Divider().padding(.horizontal, Look.Space.m).padding(.vertical, Look.Space.xs)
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
                        .frame(width: 18, height: 16)  // as in `MenuRow`: the pin is taller than the text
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
