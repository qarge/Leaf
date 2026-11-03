// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A mark beside a control whose words show in a bubble under it on a click, and go on the next click anywhere or
/// Esc (the owner's request of 2026-10-06: on hover they came late and went as soon as the pointer moved).
struct InfoMark: View {
    let systemImage: String
    let tint: AnyShapeStyle
    let words: String
    @State private var isOpen = false
    @State private var events = MenuEvents()
    @State private var button = ViewAnchor()
    @State private var bubble = ViewAnchor()

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            // Filled while its bubble shows, as a menu's button stays pressed in while the menu is open.
            Image(systemName: isOpen && !systemImage.hasSuffix(".fill") ? systemImage + ".fill" : systemImage)
                .font(.system(size: 13))
                .foregroundStyle(tint)
                .frame(width: 16, height: 16)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.default)
        .background(AnchorView(anchor: button))
        .anchorPreference(key: DropdownMenus.self, value: .bounds) { bounds in
            isOpen ? [DropdownMenus.Entry(button: bounds, content: AnyView(bubbleView))] : []
        }
        .accessibilityLabel(Text(verbatim: words))
        .onChange(of: isOpen) { _, open in
            if open {
                events.start(escape: true) {
                    MenuEvents.dropdownDecision($0, inside: [bubble, button]) { isOpen = false }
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
    }

    private var bubbleView: some View {
        Text(verbatim: words)
            .font(.leafCallout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 240, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .background(AnchorView(anchor: bubble))
    }
}
