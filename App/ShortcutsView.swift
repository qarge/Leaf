// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import KeyboardShortcuts
import SwiftUI

/// The keyboard cheat sheet (⌘/): every shortcut Leaf knows, grouped, drawn as keys.
struct ShortcutsView: View {
    let onBack: () -> Void
    let onHide: () -> Void
    /// Changes each time the sheet shows the cheat sheet, so recorded global shortcuts are read again.
    @State private var shown = UUID()

    private struct Group: Identifiable {
        let title: LocalizedStringKey
        let icon: String
        let colors: [Color]
        let items: [(keys: String, what: LocalizedStringKey)]
        var id: String { icon }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetToolbar {
                GlassIconButton(systemImage: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("shortcutsBackButton")
                Text("Keyboard Shortcuts").font(.leafTitle)
                Spacer()
            }
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 320), spacing: 12, alignment: .top)], spacing: 12
                ) {
                    ForEach(groups) { group in card(group) }
                }
                .padding(12)
                .id(shown)
            }
        }
        .onAppear { shown = UUID() }
        .onExitCommand(perform: onHide)
    }

    private var groups: [Group] {
        [
            Group(
                title: "Anywhere", icon: "globe", colors: [Look.mint, Look.teal],
                items: KeyboardShortcuts.Name.global.map { ($0.name.label, $0.title) }),
            Group(
                title: "In the sheet", icon: "note.text", colors: [.cyan, .blue],
                items: KeyboardShortcuts.Name.inSheet.map { ($0.name.label, $0.title) } + [("Esc", "Hide the sheet")]),
            Group(
                title: "Writing", icon: "pencil", colors: [.orange, .red],
                items: KeyboardShortcuts.Name.writing.map { ($0.name.label, $0.title) } + [
                    ("Tab", "Indent a list item"), ("⇧Tab", "Outdent a list item"),
                    ("⌘⌫", "Delete to the start of the line"),
                ]),
            Group(
                title: "Find", icon: "magnifyingglass", colors: [.purple, .indigo],
                items: KeyboardShortcuts.Name.finding.map { ($0.name.label, $0.title) }),
            Group(
                title: "Gallery", icon: "square.grid.2x2.fill", colors: [.pink, .purple],
                items: [("← →", "Choose a note"), ("Return", "Open it"), ("⌘⌫", "Move to Trash")]),
        ]
    }

    private func card(_ group: Group) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 9) {
                IconTile(systemImage: group.icon, colors: group.colors)
                Text(group.title).font(.leafHeadline)
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                    GridRow {
                        Text(item.what).font(.leafBody).gridColumnAlignment(.leading)
                        KeyCombo(shortcut: item.keys).gridColumnAlignment(.trailing)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
    }

    private func global(_ name: KeyboardShortcuts.Name) -> String { name.label }
}
