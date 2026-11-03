// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A small number field with − and + on either side, for a value such as the text size. The text can be cleared and
/// anything typed into it; it settles into the range when you press Return or click away.
struct NumberField: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: LocalizedStringKey
    @State private var text = ""
    @State private var clicks: Any?
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 2) {
            SoftIconButton(systemImage: "minus", label: "Smaller", size: Look.IconButtonSize.medium, bordered: false) {
                step(-1)
            }
            TextField(label, text: $text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .frame(width: 40)
                .focused($editing)
                .onSubmit { releaseKeyboard() }
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("fontSizeField")
            SoftIconButton(systemImage: "plus", label: "Larger", size: Look.IconButtonSize.medium, bordered: false) {
                step(1)
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
        .softInset(in: Capsule())
        .onAppear { text = format(value) }
        .onChange(of: value) { _, new in if !editing { text = format(new) } }
        .onChange(of: editing) { _, isEditing in
            if isEditing {
                watchClicks()
            } else {
                commit()
                stopWatchingClicks()
            }
        }
        .onDisappear(perform: stopWatchingClicks)
    }

    /// Return keeps SwiftUI's focus, and AppKit then selects the whole number; a click on a button outside the
    /// field leaves the caret blinking in it. Both are the window's field editor, so the window has to let it go.
    private func releaseKeyboard() {
        let window = fieldEditor()?.window
        commit()
        editing = false
        window?.makeFirstResponder(nil)
    }

    private func fieldEditor() -> NSTextView? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        return editor
    }

    /// A click anywhere but inside the field ends the editing. The event goes on to whatever was clicked, so the
    /// same click also presses the button under it.
    private func watchClicks() {
        guard clicks == nil else { return }
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if let editor = fieldEditor(),
                !editor.bounds.contains(editor.convert(event.locationInWindow, from: nil))
            {
                releaseKeyboard()
            }
            return event
        }
    }

    private func stopWatchingClicks() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
    }

    private func step(_ delta: Double) {
        value = clamped((Double(text) ?? value).rounded() + delta)
        text = format(value)
    }

    /// Takes what was typed, or puts the current value back when it is not a number.
    private func commit() {
        guard let number = Double(text.replacingOccurrences(of: ",", with: ".")) else {
            text = format(value)
            return
        }
        value = clamped(number)
        text = format(value)
    }

    private func clamped(_ number: Double) -> Double { min(max(number, range.lowerBound), range.upperBound) }
    private func format(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0))) }
}
