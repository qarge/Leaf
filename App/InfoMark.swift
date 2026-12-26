// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A mark beside a control whose words show in a bubble under it on a click, and go on the next click anywhere or
/// Esc (the owner's request, 2026-10-06: on hover they came late and went as soon as the pointer moved). VoiceOver
/// hears it named for what it marks, with its words as its value (DS-3.26).
struct InfoMark: View {
    /// The mark's side, in points: it keeps its 16 beside the control (DS-3.2).
    private static let side: CGFloat = 16
    /// The bubble's width, in points.
    private static let bubbleWidth: CGFloat = 240

    /// What it marks, such as the shortcut it speaks of.
    let title: Text
    /// The mark's symbol.
    let systemImage: String
    /// The mark's colour.
    let tint: AnyShapeStyle
    /// What the bubble says.
    let words: String
    @State private var isOpen = false
    @State private var events = MenuEvents()
    @State private var button = ViewAnchor()
    @State private var bubble = ViewAnchor()

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            // Filled while its bubble shows, as a menu's button stays pressed in while the menu is open; redrawn in
            // ink (DS-2.16).
            InkSymbol(isOpen && !systemImage.hasSuffix(".fill") ? systemImage + ".fill" : systemImage)
                .font(.leafIcon)
                .foregroundStyle(tint)
                .frame(width: Self.side, height: Self.side)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), isRaised: false))
        .pointerStyle(.default)
        .background(AnchorView(anchor: button))
        .anchorPreference(key: DropdownMenus.self, value: .bounds) { bounds in
            isOpen ? [DropdownMenus.Entry(button: bounds, content: AnyView(bubbleView))] : []
        }
        .accessibilityLabel(title)
        .accessibilityValue(Text(verbatim: words))
        .onChange(of: isOpen) { _, isShown in
            if isShown {
                events.start(handlesEscape: true) {
                    MenuEvents.decide($0, inside: [bubble, button]) { isOpen = false }
                }
            } else {
                events.stop()
            }
        }
        .onDisappear {
            events.stop()
            isOpen = false
        }
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in isOpen = false }
        .onReceive(NotificationCenter.default.publisher(for: .cardDidShow)) { _ in isOpen = false }
    }

    private var bubbleView: some View {
        Text(verbatim: words)
            .font(.leafCallout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: Self.bubbleWidth, alignment: .leading)
            .padding(Look.Inset.bubble)
            .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.medium))
            .shadow(color: Look.Shadow.menu.color, radius: Look.Shadow.menu.radius, y: Look.Shadow.menu.y)
            .background(AnchorView(anchor: bubble))
    }
}
