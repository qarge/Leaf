// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A small number field with − and + on either side, for a value such as the text size. The text can be cleared and
/// anything typed into it; it settles into the range when you press Return or click away (`settle` otherwise).
struct NumberField: View {
    /// The number's width between the buttons, in points.
    private static let fieldWidth: CGFloat = 40

    /// The number, changed once it settles.
    @Binding var value: Double
    /// The least and the most it can be.
    let range: ClosedRange<Double>
    /// What the number is, for VoiceOver.
    let label: LocalizedStringKey
    @State private var text = ""
    @State private var clicks = MenuEvents()
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(spacing: Look.Space.xxs) {
            SoftIconButton(systemImage: "minus", label: "Smaller", size: Look.IconButtonSize.medium, isBordered: false)
            {
                step(-1)
            }
            TextField(label, text: $text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .frame(width: Self.fieldWidth)
                .focused($isEditing)
                .onSubmit { releaseKeyboard() }
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("fontSizeField")
            SoftIconButton(systemImage: "plus", label: "Larger", size: Look.IconButtonSize.medium, isBordered: false) {
                step(1)
            }
        }
        .padding(Look.Space.xxs)
        .softInset(in: Capsule())
        .onAppear { text = format(value) }
        .onChange(of: value) { _, new in if !isEditing { text = format(new) } }
        .onChange(of: isEditing) { _, isNowEditing in
            if isNowEditing {
                clicks.start(decide)
            } else {
                settle()
                clicks.stop()
            }
        }
        .onDisappear { clicks.stop() }
    }

    /// Return keeps SwiftUI's focus, and AppKit then selects the whole number; a click on a button outside the
    /// field leaves the caret blinking in it. Both are the window's field editor, so the window has to let it go.
    private func releaseKeyboard() {
        let window = fieldEditor()?.window
        commit()
        isEditing = false
        window?.makeFirstResponder(nil)
    }

    private func fieldEditor() -> NSTextView? {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        return editor
    }

    /// A click anywhere but inside the field ends the editing. Every event goes on to whatever it was aimed at, so
    /// the same click also presses the button under it, and a scroll scrolls.
    private func decide(_ event: MenuEvents.Event) -> Bool {
        if event.type != .scrollWheel, let editor = fieldEditor(),
            !editor.bounds.contains(editor.convert(event.locationInWindow, from: nil))
        {
            releaseKeyboard()
        }
        return true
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

    /// The keyboard went without Return or a click away: a card that came on its own, the sheet hiding. A number
    /// within the range stays; a half-typed one ("1" of "16") puts the current value back instead of settling at 8.
    private func settle() {
        if let number = Double(text.replacingOccurrences(of: ",", with: ".")), range.contains(number) { value = number }
        text = format(value)
    }

    /// Within the range; "nan" and "inf", which `Double` reads, keep the current value (the clamp keeps NaN).
    private func clamped(_ number: Double) -> Double {
        number.isFinite ? min(max(number, range.lowerBound), range.upperBound) : value
    }
    private func format(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(0))) }
}
