// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A capsule naming the current choice, with the menu of choices dropping from it, as the gallery's places do. The
/// menu is drawn by `dropdownMenus()` on the view that holds the dropdown, over everything in it, and closes like a Mac
/// menu: on a choice, on a click anywhere else, which does nothing more, or on a scroll, which goes on.
struct ChoiceDropdown<Value: Hashable>: View {
    /// What is chosen, for VoiceOver and the tooltip.
    let label: LocalizedStringKey
    /// The menu's rows.
    let choices: [ChoiceMenu<Value>.Choice]
    /// The current choice.
    @Binding var selection: Value
    /// The menu shows. The holder has it, so it can close the menu and keep others closed.
    @Binding var isOpen: Bool
    @State private var events = MenuEvents()
    @State private var button = ViewAnchor()
    @State private var menu = ViewAnchor()

    var body: some View {
        let current = choices.first { $0.value == selection }
        Button {
            isOpen.toggle()
        } label: {
            DropdownLabel(
                systemImage: current?.systemImage ?? "questionmark", title: Text(current?.label ?? ""),
                isOpen: isOpen)
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), staysPressed: isOpen))
        .pointerStyle(.default)
        .background(AnchorView(anchor: button))
        // Not an overlay of the button: the rows and cards after it were drawn over such a menu and took its clicks,
        // and its rows took the button's name for their own (the owner's report, 2026-10-01).
        .anchorPreference(key: DropdownMenus.self, value: .bounds) { bounds in
            isOpen ? [DropdownMenus.Entry(button: bounds, content: AnyView(menuView))] : []
        }
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(current?.label ?? ""))
        .onChange(of: isOpen) { _, isOpen in
            if isOpen { events.start(handlesEscape: true, decide) } else { events.stop() }
        }
        .onDisappear {
            events.stop()
            isOpen = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in isOpen = false }
        .onReceive(NotificationCenter.default.publisher(for: .cardDidShow)) { _ in isOpen = false }
    }

    private var menuView: some View {
        MenuPanel {
            ChoiceMenu(choices: choices, selection: $selection) { isOpen = false }
        }
        .background(AnchorView(anchor: menu))
    }

    private func decide(_ event: MenuEvents.Event) -> Bool {
        MenuEvents.decide(event, inside: [menu, button]) { isOpen = false }
    }
}

/// A button's face for a menu that drops from it: the choice's icon and name, and a chevron that points up while the
/// menu is open.
struct DropdownLabel: View {
    /// One face: the icon, the name unless it is nil, and the chevron.
    private struct Face: View {
        let systemImage: String
        let title: Text?
        let isOpen: Bool

        var body: some View {
            HStack(spacing: Look.Space.m) {
                InkSymbol(systemImage)  // a new choice's icon is redrawn in ink as its name morphs into the new one
                    .font(.leafIcon)
                    .foregroundStyle(Look.accent)
                    .frame(width: Look.rowIcon.width)
                if let title { title.font(.leafBody.weight(.semibold)).lineLimit(1).contentTransition(.interpolate) }
                Spacer(minLength: Look.Space.xs)
                // Redrawn in ink, never turned: icons do not move (DS-2.16).
                InkSymbol(isOpen ? "chevron.up" : "chevron.down").font(.leafMark).foregroundStyle(Look.muted)
            }
            .padding(.horizontal, Look.Space.xl)
            .frame(minHeight: Look.controlHeight)
        }
    }

    /// How much wider than its least width a long name makes it, in points.
    private static let growth: CGFloat = 38

    /// The current choice's symbol.
    let systemImage: String
    /// The current choice's name.
    let title: Text
    /// The menu shows: the chevron points up.
    let isOpen: Bool
    /// As wide as the menu under it, at least while there is room; in a narrow sheet it gives way: as wide as its
    /// name, then its icon alone (the name is in the menu, and VoiceOver hears it from the button).
    var width: CGFloat = 200

    var body: some View {
        // Each face fits whole or not at all: the last face is laid out in whatever room is left, and a name squeezed
        // there showed one clipped letter.
        ViewThatFits(in: .horizontal) {
            Face(systemImage: systemImage, title: title, isOpen: isOpen)
                .frame(minWidth: width, maxWidth: width + Self.growth)
                .fixedSize()
            Face(systemImage: systemImage, title: title, isOpen: isOpen).fixedSize()
            Face(systemImage: systemImage, title: nil, isOpen: isOpen).fixedSize()
        }
        .contentShape(Capsule())
    }
}

/// The open dropdowns' menus, handed up to the view that draws them with `dropdownMenus()`.
struct DropdownMenus: PreferenceKey {
    /// An open menu and the button it drops from.
    struct Entry {
        /// Where the button is.
        let button: Anchor<CGRect>
        /// The menu, drawn over everything in the view.
        let content: AnyView
    }

    static let defaultValue: [Entry] = []
    static func reduce(value: inout [Entry], nextValue: () -> [Entry]) { value += nextValue() }

    /// Where a menu dropping from a button starts (DS-3.5): under the button's left edge when the button is in the
    /// left half of the room, under its right edge in the right half, moved in as far as it must to stay `Space.m`
    /// inside the room. Nonisolated, as alignment guides are worked out off the main actor.
    nonisolated static func x(under button: CGRect, width: CGFloat, room: CGFloat) -> CGFloat {
        let x = button.midX < room / 2 ? button.minX : button.maxX - width
        return max(Look.Space.m, min(x, room - width - Look.Space.m))
    }
}

extension View {
    /// Draws the menus of the dropdowns inside this view over all of it, each `Space.s` under its button, from the
    /// button's nearer edge.
    func dropdownMenus() -> some View {
        overlayPreferenceValue(DropdownMenus.self, alignment: .topLeading) { menus in
            GeometryReader { proxy in
                ForEach(menus.indices, id: \.self) { index in
                    let button = proxy[menus[index].button]
                    let room = proxy.size.width
                    menus[index].content
                        .fixedSize()
                        // The guide knows the menu's width in its first frame, so the menu never jumps into place.
                        .alignmentGuide(.leading) { -DropdownMenus.x(under: button, width: $0.width, room: room) }
                        .offset(y: button.maxY + Look.Space.s)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .transition(Look.Motion.menu)
                }
            }
        }
    }
}
