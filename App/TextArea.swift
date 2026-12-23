// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A few lines of text in a soft, pressed-in field, such as a template. A click anywhere outside it, or Esc, lets
/// the keyboard go, so no caret is left blinking in it.
struct TextArea: View {
    /// The text.
    @Binding var text: String
    /// What the text is, for VoiceOver.
    let label: LocalizedStringKey
    /// The field's height, in points; longer text scrolls.
    var height: CGFloat = 76
    @State private var clicks = MenuEvents()
    @FocusState private var isEditing: Bool

    var body: some View {
        TextEditor(text: $text)
            .font(.leafCallout.monospaced())
            .scrollContentBackground(.hidden)
            .focused($isEditing)
            .padding(.horizontal, Look.Space.m)
            .padding(.vertical, Look.Space.s)
            .frame(height: height)
            .softInset(in: RoundedRectangle(cornerRadius: Look.Radius.small))
            .accessibilityLabel(Text(label))
            .onExitCommand { release() }
            .onChange(of: isEditing) { _, isNowEditing in isNowEditing ? clicks.start(decide) : clicks.stop() }
            .onDisappear { clicks.stop() }
    }

    private func editorView() -> NSTextView? {
        guard let view = NSApp.keyWindow?.firstResponder as? NSTextView, !view.isFieldEditor else { return nil }
        return view
    }

    private func release() {
        let window = editorView()?.window
        isEditing = false
        window?.makeFirstResponder(nil)
    }

    /// A click outside the field lets the keyboard go. Every event goes on to whatever it was aimed at, so the click
    /// also presses the button under it, and a scroll scrolls.
    private func decide(_ event: MenuEvents.Event) -> Bool {
        if event.type != .scrollWheel, let area = editorView()?.enclosingScrollView,
            !area.bounds.contains(area.convert(event.locationInWindow, from: nil))
        {
            release()
        }
        return true
    }
}
