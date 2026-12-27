// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Carbon.HIToolbox
import LeafCore
import SwiftUI

/// The rows of a menu of choices, shown in a `MenuPanel`: an icon beside each choice and a check at the right of the
/// chosen one.
struct ChoiceMenu<Value: Hashable>: View {
    /// One row: a value with its name and symbol.
    struct Choice {
        /// What choosing the row selects.
        let value: Value
        /// The row's name.
        let label: LocalizedStringKey
        /// The row's symbol.
        let systemImage: String
        /// A colour of its own for the icon, such as a label's; otherwise the accent when chosen, muted when not.
        var tint: Color?
    }

    /// The rows, from the top.
    let choices: [Choice]
    /// The current choice.
    @Binding var selection: Value
    /// Closes the menu.
    let onDismiss: () -> Void

    var body: some View {
        ForEach(choices.indices, id: \.self) { index in
            let choice = choices[index]
            MenuRow(
                title: Text(choice.label), systemImage: choice.systemImage, tint: choice.tint,
                isSelected: choice.value == selection
            ) {
                selection = choice.value
                onDismiss()
            }
        }
    }
}

/// A menu's glass panel (DS-3.4): its rows `xxs` apart under an optional header, inset by `Inset.menu`, at least
/// `menuMinWidth` wide and no taller than the room it has (DS-3.5).
struct MenuPanel<Content: View>: View {
    /// A small header; none for a menu that drops from a button already naming it.
    var title: Text?
    /// At least as wide as the button it drops from.
    var minWidth = Look.menuMinWidth
    /// The room it has, in points: a menu taller than that scrolls its rows. Nil for one that lies in a screen which
    /// scrolls itself, or whose rows do.
    var maxHeight: CGFloat?
    /// The rows.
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
            if maxHeight == nil {
                content
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Look.Space.xxs) { content }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(Look.Inset.menu)
        .frame(minWidth: minWidth)
        .frame(maxHeight: maxHeight)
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

    /// The `room` accessory's height, in points: any will do, since only its width keeps the room.
    private static let roomHeight: CGFloat = 1

    /// The row's name.
    let title: Text
    /// Nil keeps the icon's room empty: a choice unfolded under its item.
    var systemImage: String?
    /// A line of small print under the title, such as the day a self-deleting note goes.
    var detail: Text?
    /// A colour of its own for the icon, such as a label's; otherwise the accent when selected, muted when not.
    var tint: Color?
    /// The current choice.
    var isSelected = false
    /// Red: it deletes something.
    var isDestructive = false
    /// Dimmed, and does nothing: it cannot apply here.
    var isDisabled = false
    /// What stands at the row's end.
    var accessory = Accessory.check
    /// Lit while the pointer is on the button laid over the row, so the row stays highlighted around it.
    var isLit = false
    /// Off for a row with no icon at all, such as a heading in the outline: its title starts at the row's inset.
    var keepsIconRoom = true
    /// How much farther in the row starts, in points, such as a heading by its level in the outline.
    var indent: CGFloat = 0
    /// What a click does.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Look.Space.l) {
                if systemImage != nil || keepsIconRoom {
                    icon
                        // Lower than the text's line, so the text alone sets the row's height: a light bulb or a
                        // hammer is up to 19 points tall, and its row grew past the others (the owner's report,
                        // 2026-10-12).
                        .frame(width: Look.rowIcon.width, height: Look.rowIcon.height)
                }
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
            .padding(.leading, indent)
            .contentShape(Rectangle())
        }
        .buttonStyle(
            SoftButtonStyle(shape: RoundedRectangle(cornerRadius: Look.Radius.small), isRaised: false, isLit: isLit)
        )
        .disabled(isDisabled)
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
                .accessibilityHidden(true)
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
            Color.clear.frame(width: width, height: Self.roomHeight)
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
            return detail.map {
                Text(
                    "\(state), \($0)",
                    comment:
                        "Two things VoiceOver says in a row: a state or a mark, then what follows (Pinned, the text), or what a shortcut does, then its keys"
                )
            } ?? state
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

/// The rows of a menu of actions, shown in a `MenuPanel`: a note's right-click menu, the table's and the note's More
/// menus. An item's choices unfold under it; a note's colour label is chosen from swatches above the actions.
struct ActionMenu: View {
    /// One action.
    struct Item {
        /// The action's name.
        let title: Text
        /// None for a choice that unfolds under an item.
        let systemImage: String?
        /// Red: it deletes something.
        var isDestructive = false
        /// A line above it.
        var startsGroup = false
        /// Shown dimmed, and does nothing: it cannot apply here.
        var isDisabled = false
        /// A mode that is on or off: a check at the row's end while it is on.
        var isChecked: Bool?
        /// Choices that unfold under it on a click, the menu staying open (Delete When Unused, the owner's choice,
        /// 2026-10-15). A choice is drawn without an icon, its title under the item's.
        var unfolds: [Item] = []
        /// A line of small print under the title, such as the day a self-deleting note goes.
        var detail: Text?
        /// What a click does.
        var action: () -> Void = {}
    }

    /// The actions, from the top.
    let items: [Item]
    /// A note's colour label, chosen from a row of swatches above the actions.
    var colorLabel: (current: NoteColor?, onChoose: (NoteColor?) -> Void)?
    /// Closes the menu.
    let onDismiss: () -> Void
    /// The item whose choices show.
    @State private var unfolded: Int?

    var body: some View {
        // In a menu where any row can be checked, every row keeps the check's room (DS-3.4).
        let keepsCheckRoom = items.contains { $0.isChecked != nil || $0.unfolds.contains { $0.isChecked != nil } }
        if let colorLabel {
            ColorLabelRow(current: colorLabel.current) { color in
                onDismiss()
                colorLabel.onChoose(color)
            }
            .padding(.horizontal, Look.Space.s)
            .padding(.vertical, Look.Space.xxs)
            .accessibilityIdentifier("colorLabelRow")
        }
        ForEach(items.indices, id: \.self) { index in
            let item = items[index]
            if item.startsGroup { MenuSeparator() }
            MenuRow(
                title: item.title, systemImage: item.systemImage, detail: item.detail,
                isDestructive: item.isDestructive, isDisabled: item.isDisabled,
                accessory: item.unfolds.isEmpty
                    ? Self.accessory(of: item, keepsCheckRoom: keepsCheckRoom) : .unfolds(isUnfolded: unfolded == index)
            ) {
                guard item.unfolds.isEmpty else {
                    return withAnimation(Look.Motion.unfold) { unfolded = unfolded == index ? nil : index }
                }
                onDismiss()
                item.action()
            }
            .accessibilityIdentifier("noteMenuItem")
            if unfolded == index {
                ForEach(item.unfolds.indices, id: \.self) { index in
                    let choice = item.unfolds[index]
                    // No icon: its title stands under the item's.
                    MenuRow(
                        title: choice.title, detail: choice.detail, isDestructive: choice.isDestructive,
                        isDisabled: choice.isDisabled,
                        accessory: Self.accessory(of: choice, keepsCheckRoom: keepsCheckRoom)
                    ) {
                        onDismiss()
                        choice.action()
                    }
                    .accessibilityIdentifier("noteMenuItem")
                }
            }
        }
    }

    /// A mode's check, the check's room in a menu that has one, or nothing.
    private static func accessory(of item: Item, keepsCheckRoom: Bool) -> MenuRow.Accessory {
        item.isChecked.map { .mode(isOn: $0) } ?? (keepsCheckRoom ? .check : .none)
    }
}

extension ActionMenu.Item {
    /// An item whose title is a string of the catalog, as most are.
    init(
        title: LocalizedStringKey, systemImage: String?, isDestructive: Bool = false, startsGroup: Bool = false,
        isDisabled: Bool = false, isChecked: Bool? = nil, unfolds: [ActionMenu.Item] = [], detail: Text? = nil,
        action: @escaping () -> Void = {}
    ) {
        self.init(
            title: Text(title), systemImage: systemImage, isDestructive: isDestructive, startsGroup: startsGroup,
            isDisabled: isDisabled, isChecked: isChecked, unfolds: unfolds, detail: detail, action: action)
    }

    /// Delete When Unused, its choices unfolding under it (the owner's choice, 2026-10-15): never, or after a day,
    /// a week or a month without an edit. `deletes` is the day the note goes, shown under the name.
    static func deleteWhenUnused(days: Int?, deletes: Date?, onChoose: @escaping (Int?) -> Void) -> Self {
        .init(
            title: "Delete When Unused", systemImage: "hourglass",
            unfolds: SelfDelete.choices.map { choice in
                .init(title: Text(verbatim: choice.title), systemImage: nil, isChecked: choice.days == days) {
                    onChoose(choice.days)
                }
            },
            detail: deletes.map { Text("Goes to the trash on \($0, format: .dateTime.day().month(.wide))") })
    }
}

/// Watches the sheet's clicks and scrolls while a menu, a bubble or a field is open (see `GalleryView.decide`): the
/// one local monitor of its kind (CV-11.8). It sees each event before any view does, so a right-click can close one
/// menu and still open the next.
final class MenuEvents {
    /// The facts of an event that the decision needs; the event itself stays on its own path.
    struct Event {
        /// What happened: a click, a scroll or a key.
        let type: NSEvent.EventType
        /// Where the pointer was, in the window's coordinates.
        let locationInWindow: NSPoint
        /// The window the event went to.
        let windowNumber: Int
        /// A right-click, or a Control-click.
        let isSecondary: Bool
        /// Esc, when the monitor watches the keys too.
        let isEscape: Bool
    }

    /// Measured as the menu is laid out; kept out of SwiftUI's state, so it never redraws the gallery.
    var menuSize = CGSize.zero
    private var monitor: Any?

    /// `handlesEscape` also hands over Esc, for a menu whose view never holds the keyboard.
    func start(handlesEscape: Bool = false, _ decide: @escaping @MainActor (Event) -> Bool) {
        stop()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitor = NSEvent.addLocalMonitorForEvents(matching: handlesEscape ? clicks.union(.keyDown) : clicks) { event in
            if event.type == .keyDown, event.keyCode != UInt16(kVK_Escape) { return event }
            let facts = Event(
                type: event.type, locationInWindow: event.locationInWindow, windowNumber: event.windowNumber,
                isSecondary: Self.isSecondary(event),
                isEscape: event.type == .keyDown)
            let goesOn = MainActor.assumeIsolated { decide(facts) }
            return goesOn ? event : nil
        }
    }

    /// Stops watching; nothing when it is not.
    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// A right-click, or a Control-click as the Mac takes one.
    static func isSecondary(_ event: NSEvent) -> Bool {
        event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
    }

    /// The answer for a menu or a bubble dropping from a button: clicks on it and on the button go on; anything else,
    /// or Esc, closes it, and only a scroll or a right-click goes on after that. A menu left open in a window that is
    /// no longer key, such as a sticky note's under the sheet, closes on another window's event and lets it go on:
    /// that Esc or click is the other window's.
    static func decide(_ event: Event, inside anchors: [ViewAnchor], onDismiss: () -> Void) -> Bool {
        if let window = anchors.lazy.compactMap({ $0.view?.window }).first, !window.isKeyWindow,
            window.windowNumber != event.windowNumber
        {
            onDismiss()
            return true
        }
        if event.isEscape {
            onDismiss()
            return false
        }
        for anchor in anchors {
            guard let view = anchor.view, view.window?.windowNumber == event.windowNumber else { continue }
            if view.bounds.contains(view.convert(event.locationInWindow, from: nil)) { return true }
        }
        onDismiss()
        return event.type == .scrollWheel || event.isSecondary
    }
}

/// Holds a SwiftUI view's AppKit view, found by `AnchorView`, to turn a click's window position into its
/// coordinates.
final class ViewAnchor {
    /// The view, while it is on screen.
    weak var view: NSView?
}

/// The one click-through AppKit view (CV-11.11): every click goes on to what is under it, except a right-click or a
/// Control-click when it has `onSecondaryClick`, which it answers itself (a note's or a stack's menu).
struct AnchorView: NSViewRepresentable {
    private final class PassThroughView: NSView {
        var onSecondaryClick: ((CGPoint) -> Void)?

        override var isFlipped: Bool { true }  // top-left origin, like SwiftUI

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard onSecondaryClick != nil, let event = NSApp.currentEvent, MenuEvents.isSecondary(event) else {
                return nil
            }
            return super.hitTest(point)
        }

        override func rightMouseDown(with event: NSEvent) { onSecondaryClick?(event.locationInWindow) }
        override func mouseDown(with event: NSEvent) { onSecondaryClick?(event.locationInWindow) }
    }

    /// Takes the view it finds.
    let anchor: ViewAnchor
    /// A right-click or Control-click on it, at this window position.
    var onSecondaryClick: ((CGPoint) -> Void)?

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        anchor.view = view
        (view as? PassThroughView)?.onSecondaryClick = onSecondaryClick
    }
}
