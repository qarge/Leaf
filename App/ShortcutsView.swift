// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import KeyboardShortcuts
import LeafCore
import SwiftUI

/// Every shortcut Leaf knows (⌘/, or All Shortcuts in Settings), grouped: the ones that can be changed with a
/// recorder, the fixed keys drawn as keys.
struct ShortcutsView: View {
    /// The narrowest a column of cards gets, in points, and the most columns side by side.
    private static let minColumnWidth: CGFloat = 340
    private static let maxColumns = 3

    /// Back to the screen the list came from.
    let onBack: () -> Void
    /// Hides the sheet.
    let onDismiss: () -> Void
    /// Bumped by every recorder, so the warnings beside the shortcuts are worked out again.
    @State private var changes = 0

    var body: some View {
        let _ = changes  // read so the warnings follow every change
        let issues = KeyboardShortcuts.Name.everyIssue()
        VStack(spacing: 0) {
            SheetToolbar {
                SoftIconButton(systemImage: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("shortcutsBackButton")
                Text("Keyboard Shortcuts").font(.leafTitle)
                Spacer()
            }
            ScrollView {
                CardColumns(minColumnWidth: Self.minColumnWidth, maxColumns: Self.maxColumns, spacing: Look.Space.xl) {
                    ForEach(groups) { group in ShortcutCard(group: group, issues: issues) { changes += 1 } }
                }
                .padding(Look.Space.xl)
                .dropdownMenus()  // the marks' words, over the cards after theirs
            }
        }
        .onExitCommand(perform: onDismiss)
    }

    private var groups: [ShortcutGroup] {
        // The fixed keys' names, as their caps read (CV-12.5).
        let esc = String(localized: "key.esc", defaultValue: "Esc", comment: "The Escape key, as its cap reads")
        let tab = String(localized: "key.tab", defaultValue: "Tab")
        let enter = String(localized: "key.return", defaultValue: "Return")
        return [
            ShortcutGroup(
                title: "Everywhere", detail: "Work in any app, even when the sheet is hidden.", systemImage: "globe",
                colors: Look.Tile.general, names: KeyboardShortcuts.Name.global),
            ShortcutGroup(
                title: "In the Sheet", detail: "Work while the sheet is in front.", systemImage: "note.text",
                colors: Look.Tile.keys, names: KeyboardShortcuts.Name.inSheet, fixed: [(esc, "Hide the Sheet")]),
            ShortcutGroup(
                title: "Writing", detail: "Work while you are in a note.", systemImage: "pencil",
                colors: Look.Tile.writing,
                names: KeyboardShortcuts.Name.writing,
                fixed: [
                    (tab, "Indent a list item"), ("⇧" + tab, "Outdent a list item"),
                    ("⌘⌫", "Delete to the start of the line"),
                ]),
            ShortcutGroup(
                title: "Find and Replace", detail: "The bar in a note, and the gallery’s search.",
                systemImage: "magnifyingglass", colors: Look.Tile.finding, names: KeyboardShortcuts.Name.finding),
            ShortcutGroup(
                title: "Gallery", detail: "While the notes are shown.", systemImage: "square.grid.2x2.fill",
                colors: Look.Tile.gallery,
                fixed: [("← →", "Choose a note"), (enter, "Open it"), ("⌘⌫", "Delete")]),
        ]
    }
}

/// The shortcuts of one part of Leaf, on one card.
private struct ShortcutGroup: Identifiable {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let systemImage: String
    let colors: [Color]
    /// Shortcuts that can be changed, named as the shortcut lists name them.
    var names: [(name: KeyboardShortcuts.Name, title: LocalizedStringResource)] = []
    /// Keys that stay as they are.
    var fixed: [(keys: String, title: LocalizedStringKey)] = []
    var id: String { systemImage }
}

/// One group's card (DS-3.8): its recorders, then its fixed keys drawn as keys.
private struct ShortcutCard: View {
    let group: ShortcutGroup
    let issues: [KeyboardShortcuts.Name: [ShortcutIssue]]
    /// After a recorder changed its shortcut.
    let onChange: () -> Void

    var body: some View {
        ScreenCard(Text(group.title), systemImage: group.systemImage, colors: group.colors, detail: Text(group.detail))
        {
            ForEach(group.names, id: \.name.rawValue) { item in
                ShortcutRecorderRow(
                    name: item.name, title: item.title, keys: item.name.label, issues: issues[item.name] ?? [],
                    onChange: onChange)
            }
            ForEach(Array(group.fixed.enumerated()), id: \.offset) { _, item in
                HStack(spacing: Look.Space.m) {
                    Text(item.title)
                    Spacer(minLength: Look.Space.m)
                    KeyCombo(shortcut: item.keys)
                }
            }
        }
    }
}

/// Cards in as many columns as fit, each card under the shortest column so far, so a short card is followed by the
/// next one instead of a gap (a grid would align every row to its tallest card). One layout rather than a stack per
/// column: when a resize changes the number of columns, the cards move but keep their views and recorders.
private struct CardColumns: Layout {
    struct Cache {
        var width: CGFloat = -1
        var frames: [CGRect] = []
    }

    let minColumnWidth: CGFloat
    let maxColumns: Int
    let spacing: CGFloat

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? minColumnWidth
        let frames = frames(for: subviews, width: width, cache: &cache)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let frames = frames(for: subviews, width: bounds.width, cache: &cache)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    private func frames(for subviews: Subviews, width: CGFloat, cache: inout Cache) -> [CGRect] {
        if cache.width == width, cache.frames.count == subviews.count { return cache.frames }
        let count = max(1, min(maxColumns, Int((width + spacing) / (minColumnWidth + spacing))))
        let columnWidth = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
        var heights = [CGFloat](repeating: 0, count: count)
        let frames = subviews.map { subview in
            let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0
            let height = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
            defer { heights[column] += height + spacing }
            return CGRect(
                x: CGFloat(column) * (columnWidth + spacing), y: heights[column], width: columnWidth, height: height)
        }
        cache = Cache(width: width, frames: frames)
        return frames
    }
}
