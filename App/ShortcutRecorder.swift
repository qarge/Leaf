// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import KeyboardShortcuts
import LeafCore
import SwiftUI

/// Every shortcut recorder (DS-3.10): KeyboardShortcuts' recorder, the button that puts the default back inside it,
/// and beside it what the rules say about the shortcut it has (audit AP-7). One set before the rules existed is never
/// removed behind the user's back: it is flagged, with a way back to the default, and the recorder takes a new one.
struct ShortcutRecorder: View {
    /// KeyboardShortcuts' recorder at `ShortcutRecorder.width`.
    private struct Recorder: NSViewRepresentable {
        final class Coordinator {
            var onChange: () -> Void = {}
        }

        /// The action whose shortcut it is.
        let name: KeyboardShortcuts.Name
        /// What VoiceOver calls the recorder: on its own it was a nameless "Record Shortcut" field.
        let title: LocalizedStringResource
        let onChange: () -> Void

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
            CGSize(width: ShortcutRecorder.width, height: recorder.intrinsicContentSize.height)
        }
    }

    /// The recorder's width, in points: 30 wider than the 130 KeyboardShortcuts' SwiftUI view keeps to, so the
    /// shortcut, centred, stays clear of the reset button laid inside it.
    private static let width: CGFloat = 160
    /// The rule's mark and the reset button, in points: they keep their 16 beside and inside the recorder (DS-3.2).
    private static let markSide: CGFloat = 16
    /// How far the reset button stands in from the recorder's end, in points, so its centre is the ×'s, 12.5 in.
    private static let crossInset: CGFloat = 4.5
    /// How much further in it stands while the × shows, in points: the ×'s width and a gap.
    private static let crossRoom: CGFloat = 17

    /// The action whose shortcut it records.
    let name: KeyboardShortcuts.Name
    /// What the shortcut does: VoiceOver's name for the recorder and the rule's mark.
    let title: LocalizedStringResource
    /// What the rules say about the shortcut it has.
    let issues: [ShortcutIssue]
    /// After the shortcut changed, so the warnings here and beside the other shortcuts are worked out again.
    let onChange: () -> Void

    var body: some View {
        HStack(spacing: Look.Space.m) {
            issueMark
            Recorder(name: name, title: title, onChange: onChange)
                .overlay(alignment: .trailing) { resetButton }
        }
    }

    /// What the rules say, as a mark beside the recorder whose words show on a click and for VoiceOver. Written under
    /// the row, the words came and went while a shortcut was being recorded, and everything below jumped (the owner's
    /// report, 2026-10-02); the mark keeps its place when there is nothing to say.
    private var issueMark: some View {
        let isBlocking = issues.contains(where: \.blocks)
        return InfoMark(
            title: Text(title), systemImage: isBlocking ? "exclamationmark.triangle.fill" : "info.circle",
            tint: isBlocking ? AnyShapeStyle(Look.warning) : AnyShapeStyle(Look.muted),
            words: issues.sorted { $0.blocks && !$1.blocks }.map(\.message).joined(separator: "\n")
        )
        .opacity(issues.isEmpty ? 0 : 1)
        .disabled(issues.isEmpty)
        .accessibilityHidden(issues.isEmpty)
    }

    /// Back to the shortcut Leaf comes with, which follows the rules: inside the recorder, drawn like its ×, left of
    /// it, or in its place while there is no shortcut and so no × (the owner's request, 2026-10-02). Shown only while
    /// the shortcut is another one, as the × is only while there is one; a shortcut with no default has only the ×.
    @ViewBuilder private var resetButton: some View {
        let shortcut = KeyboardShortcuts.getShortcut(for: name)
        if name.initialShortcut != nil, shortcut != name.initialShortcut {
            Button {
                KeyboardShortcuts.reset(name)
                onChange()
            } label: {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.leafIcon)
                    .foregroundStyle(Look.faint)
                    .frame(width: Self.markSide, height: Self.markSide)
                    .contentShape(Circle())
            }
            .buttonStyle(SoftButtonStyle(shape: Circle(), isRaised: false))
            .pointerStyle(.default)
            .padding(.trailing, shortcut == nil ? Self.crossInset : Self.crossInset + Self.crossRoom)
            .help(Text("Use the default, \(name.initialShortcut?.description ?? "—")"))
            .accessibilityLabel(Text("Use the default, \(name.initialShortcut?.description ?? "—")"))
            .accessibilityIdentifier("resetShortcut-\(name.rawValue)")
        }
    }
}

/// A shortcut that can be changed: what it does, the recorder, and beside it what the rules say about the one it
/// has (audit AP-7). One set before the rules existed is never removed behind the user's back: it is flagged, with
/// a way back to the default, and the recorder beside it takes a new one.
struct ShortcutRecorderRow: View {
    /// The action whose shortcut it is.
    let name: KeyboardShortcuts.Name
    /// What the shortcut does.
    let title: LocalizedStringResource
    /// The shortcut as text, for VoiceOver, which hears it by the keys' names (audit A11Y-4).
    let keys: String
    /// What the rules say about the shortcut it has.
    let issues: [ShortcutIssue]
    /// After the shortcut changed, so the warnings here and beside the other shortcuts are worked out again.
    let onChange: () -> Void

    var body: some View {
        HStack(spacing: Look.Space.m) {
            Text(title)
                .accessibilityLabel(
                    keys == "—"
                        ? Text(title)
                        : Text(
                            "\(Text(title)), \(KeyCombo.spoken(keys))",
                            comment:
                                "Two things VoiceOver says in a row: a state or a mark, then what follows (Pinned, the text), or what a shortcut does, then its keys"
                        ))
            Spacer(minLength: Look.Space.m)
            ShortcutRecorder(name: name, title: title, issues: issues, onChange: onChange)
        }
    }
}

extension ShortcutRecorderRow {
    /// A row with the shortcut's own keys and what the rules say about it now, as Settings and Welcome show it.
    init(_ name: KeyboardShortcuts.Name, title: LocalizedStringResource, onChange: @escaping () -> Void) {
        self.init(name: name, title: title, keys: name.label, issues: name.issues(), onChange: onChange)
    }
}
