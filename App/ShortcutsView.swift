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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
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
                items: [
                    (global(.toggleSheet), "Show or hide the sheet"),
                    (global(.newNote), "New note"),
                    (global(.gallery), "All notes"),
                    (global(.maximizeSheet), "Maximize the sheet"),
                ]),
            Group(
                title: "Notes", icon: "note.text", colors: [.cyan, .blue],
                items: [
                    (KeyboardShortcuts.Name.sheetNewNote.label, "New note"),
                    (KeyboardShortcuts.Name.sheetGallery.label, "All notes"),
                    (KeyboardShortcuts.Name.sheetSearch.label, "Search notes"),
                    (KeyboardShortcuts.Name.sheetArchive.label, "Archive the note"), ("⌘,", "Settings"),
                    ("Esc", "Hide the sheet"),
                ]),
            Group(
                title: "Writing", icon: "pencil", colors: [.orange, .red],
                items: [
                    ("⌘B", "Bold"), ("⌘I", "Italic"), ("⇧⌘X", "Strikethrough"), ("⇧⌘H", "Highlight"),
                    ("⌘K", "Link"), ("Tab", "Indent a list item"), ("⇧Tab", "Outdent a list item"),
                    ("⌘⌫", "Delete to the start of the line"), ("⌃⌘Space", "Emoji & Symbols"),
                    ("⌥⌘U", "Show Markdown Source"),
                ]),
            Group(
                title: "Find", icon: "magnifyingglass", colors: [.purple, .indigo],
                items: [
                    (KeyboardShortcuts.Name.sheetFind.label, "Find in the note or the gallery"),
                    (KeyboardShortcuts.Name.sheetOutline.label, "Outline: jump to a heading"),
                    ("⌘G", "Find Next"), ("⇧⌘G", "Find Previous"),
                ]),
            Group(
                title: "Gallery", icon: "square.grid.2x2.fill", colors: [.pink, .purple],
                items: [
                    ("← →", "Choose a note"), ("Return", "Open it"), ("⌘⌫", "Move to Trash"),
                    (KeyboardShortcuts.Name.sheetShortcuts.label, "This cheat sheet"),
                ]),
        ]
    }

    private func card(_ group: Group) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 9) {
                IconTile(systemImage: group.icon, colors: group.colors)
                Text(group.title).font(.leafHeadline)
            }
            ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 10) {
                    Text(item.what).font(.leafBody)
                    Spacer(minLength: 8)
                    KeyCombo(shortcut: item.keys)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
    }

    private func global(_ name: KeyboardShortcuts.Name) -> String { name.label }
}
