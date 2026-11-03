// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import KeyboardShortcuts
import LeafCore
import SwiftUI

/// Every shortcut Leaf knows (⌘/, or All Shortcuts… in Settings), grouped: the ones that can be changed with a
/// recorder, the fixed keys drawn as keys.
struct ShortcutsView: View {
    let onBack: () -> Void
    let onHide: () -> Void
    /// Bumped by every recorder, so the warnings under the shortcuts are worked out again.
    @State private var changes = 0

    private struct Group: Identifiable {
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
        let icon: String
        let colors: [Color]
        /// Shortcuts that can be changed.
        var names: [(name: KeyboardShortcuts.Name, title: LocalizedStringResource)] = []
        /// Keys that stay as they are.
        var fixed: [(keys: String, what: LocalizedStringResource)] = []
        var id: String { icon }
    }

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
                CardColumns(minColumnWidth: 340, maxColumns: 3, spacing: 12) {
                    ForEach(groups) { group in card(group, issues: issues) }
                }
                .padding(12)
                .dropdownMenus()  // the marks' words, over the cards after theirs
            }
        }
        .onExitCommand(perform: onHide)
    }

    private var groups: [Group] {
        [
            Group(
                title: "Everywhere", detail: "Work in any app, even when the sheet is hidden.", icon: "globe",
                colors: Look.Tile.general, names: KeyboardShortcuts.Name.global),
            Group(
                title: "In the sheet", detail: "Work while the sheet is in front.", icon: "note.text",
                colors: Look.Tile.keys, names: KeyboardShortcuts.Name.inSheet, fixed: [("Esc", "Hide the sheet")]),
            Group(
                title: "Writing", detail: "Work while you are in a note.", icon: "pencil", colors: Look.Tile.writing,
                names: KeyboardShortcuts.Name.writing,
                fixed: [
                    ("Tab", "Indent a list item"), ("⇧Tab", "Outdent a list item"),
                    ("⌘⌫", "Delete to the start of the line"),
                ]),
            Group(
                title: "Find and replace", detail: "The bar in a note, and the gallery's search.",
                icon: "magnifyingglass", colors: Look.Tile.finding, names: KeyboardShortcuts.Name.finding),
            Group(
                title: "Gallery", detail: "While the notes are shown.", icon: "square.grid.2x2.fill",
                colors: Look.Tile.gallery,
                fixed: [("← →", "Choose a note"), ("Return", "Open it"), ("⌘⌫", "Move to Trash")]),
        ]
    }

    private func card(_ group: Group, issues: [KeyboardShortcuts.Name: [ShortcutIssue]]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                IconTile(systemImage: group.icon, colors: group.colors)
                VStack(alignment: .leading, spacing: 1) {
                    Text(group.title).font(.leafHeadline)
                    Text(group.detail).font(.leafCaption).foregroundStyle(Look.muted)
                }
            }
            ForEach(group.names, id: \.name.rawValue) { item in
                ShortcutRecorderRow(
                    name: item.name, title: item.title, keys: item.name.label, issues: issues[item.name] ?? []
                ) { changes += 1 }
            }
            ForEach(Array(group.fixed.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.what)
                    Spacer(minLength: 8)
                    KeyCombo(shortcut: item.keys)
                }
            }
        }
        .font(.leafBody)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
    }
}

/// A shortcut that can be changed: what it does, the recorder, and beside it what the rules say about the one it
/// has (audit AP-7). One set before the rules existed is never removed behind the user's back: it is flagged, with
/// a way back to the default, and the recorder beside it takes a new one.
struct ShortcutRecorderRow: View {
    let name: KeyboardShortcuts.Name
    let title: LocalizedStringResource
    /// The shortcut as text, for VoiceOver, which hears it by the keys' names (audit A11Y-4).
    let keys: String
    let issues: [ShortcutIssue]
    /// After the shortcut changed, so the warnings here and beside the other shortcuts are worked out again.
    let onChange: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .accessibilityLabel(
                    keys == "—" ? Text(title) : Text(title) + Text(verbatim: ", \(KeyCombo.spoken(keys))"))
            Spacer(minLength: 8)
            issueMark
            WideRecorder(name: name, title: title, onChange: onChange)
                .overlay(alignment: .trailing) { resetButton }
        }
    }

    /// What the rules say, as a mark beside the recorder whose words show on a click and for VoiceOver. Written under
    /// the row, the words came and went while a shortcut was being recorded, and everything below jumped (the owner's
    /// report of 2026-10-02); the mark keeps its place when there is nothing to say.
    private var issueMark: some View {
        let blocking = issues.contains(where: \.blocks)
        return InfoMark(
            title: Text(title), systemImage: blocking ? "exclamationmark.triangle.fill" : "info.circle",
            tint: blocking ? AnyShapeStyle(.orange) : AnyShapeStyle(Look.muted),
            words: issues.sorted { $0.blocks && !$1.blocks }.map(\.message).joined(separator: "\n")
        )
        .opacity(issues.isEmpty ? 0 : 1)
        .disabled(issues.isEmpty)
        .accessibilityHidden(issues.isEmpty)
    }

    /// Back to the shortcut Leaf comes with, which follows the rules: inside the recorder, drawn like its ×, left of
    /// it, or in its place while there is no shortcut and so no × (the owner's request of 2026-10-02). Shown only
    /// while the shortcut is another one, as the × is only while there is one; a shortcut with no default has only
    /// the ×.
    @ViewBuilder private var resetButton: some View {
        let shortcut = KeyboardShortcuts.getShortcut(for: name)
        if name.initialShortcut != nil, shortcut != name.initialShortcut {
            Button {
                KeyboardShortcuts.reset(name)
                onChange()
            } label: {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .pointerStyle(.default)
            // The ×'s centre is 12.5 points in from the end; this one's is 17 points further in.
            .padding(.trailing, shortcut == nil ? 4.5 : 21.5)
            .help(Text("Use the default, \(name.initialShortcut?.description ?? "—")"))
            .accessibilityLabel(Text("Use the default, \(name.initialShortcut?.description ?? "—")"))
            .accessibilityIdentifier("resetShortcut-\(name.rawValue)")
        }
    }
}

/// KeyboardShortcuts' recorder, 30 points wider than the 130 its own SwiftUI view keeps to, so the shortcut, centred,
/// stays clear of the reset button laid inside it.
private struct WideRecorder: NSViewRepresentable {
    let name: KeyboardShortcuts.Name
    /// What VoiceOver calls the recorder: on its own it was a nameless "Record Shortcut" field.
    let title: LocalizedStringResource
    let onChange: () -> Void

    final class Coordinator {
        var onChange: () -> Void = {}
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> KeyboardShortcuts.RecorderCocoa {
        let coordinator = context.coordinator
        return KeyboardShortcuts.RecorderCocoa(for: name) { _ in coordinator.onChange() }
    }

    func updateNSView(_ recorder: KeyboardShortcuts.RecorderCocoa, context: Context) {
        context.coordinator.onChange = onChange
        recorder.shortcutName = name
        recorder.validateShortcut = name.validation
        recorder.setAccessibilityLabel(String(localized: title))
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView recorder: KeyboardShortcuts.RecorderCocoa, context: Context
    ) -> CGSize? {
        CGSize(width: 160, height: recorder.intrinsicContentSize.height)
    }
}

/// Cards in as many columns as fit, each card under the shortest column so far, so a short card is followed by the
/// next one instead of a gap (a grid would align every row to its tallest card). One layout rather than a stack per
/// column: when a resize changes the number of columns, the cards move but keep their views and recorders.
private struct CardColumns: Layout {
    let minColumnWidth: CGFloat
    let maxColumns: Int
    let spacing: CGFloat

    struct Cache {
        var width: CGFloat = -1
        var frames: [CGRect] = []
    }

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
