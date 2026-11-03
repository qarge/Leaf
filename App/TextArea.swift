// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A few lines of text in a soft, pressed-in field, such as a template. A click anywhere outside it, or Esc, lets
/// the keyboard go, so no caret is left blinking in it.
struct TextArea: View {
    @Binding var text: String
    let label: LocalizedStringKey
    var height: CGFloat = 76
    @State private var clicks: Any?
    @FocusState private var editing: Bool

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 13, design: .monospaced))
            .scrollContentBackground(.hidden)
            .focused($editing)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(height: height)
            .softInset(in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel(Text(label))
            .onExitCommand { release() }
            .onChange(of: editing) { _, isEditing in isEditing ? watchClicks() : stopWatchingClicks() }
            .onDisappear(perform: stopWatchingClicks)
    }

    private func editorView() -> NSTextView? {
        guard let view = NSApp.keyWindow?.firstResponder as? NSTextView, !view.isFieldEditor else { return nil }
        return view
    }

    private func release() {
        let window = editorView()?.window
        editing = false
        window?.makeFirstResponder(nil)
    }

    /// The click goes on to whatever it was aimed at, so it also presses the button under it.
    private func watchClicks() {
        guard clicks == nil else { return }
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if let area = editorView()?.enclosingScrollView,
                !area.bounds.contains(area.convert(event.locationInWindow, from: nil))
            {
                release()
            }
            return event
        }
    }

    private func stopWatchingClicks() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
    }
}
