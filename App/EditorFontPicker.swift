// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import SwiftUI

/// The editor's font, in Settings and in Welcome: the four faces every Mac has, then Choose…, which opens the font
/// chooser and, once a family is chosen, shows its name, selected.
struct EditorFontPicker: View {
    @AppStorage(Preferences.editorFont, store: Preferences.store) private var editorFont = EditorFont.system.rawValue
    /// Opens the font chooser, which the screen shows over itself.
    let onChoose: () -> Void

    var body: some View {
        let choice = FontChooserModel.segmentChoice(of: $editorFont)
        // Five choices side by side need about 400 points; a narrower sheet stacks them.
        ViewThatFits(in: .horizontal) {
            SoftSegments(selection: choice, segments: choices)
            SoftSegments(selection: choice, segments: choices, axis: .vertical)
        }
    }

    private var choices: [SoftSegments<String>.Segment] {
        let family: String? = if case .family(let name) = EditorFont(rawValue: editorFont) { name } else { nil }
        return [
            .init(value: EditorFont.system.rawValue, label: "Default"),
            .init(value: EditorFont.rounded.rawValue, label: "Rounded"),
            .init(value: EditorFont.serif.rawValue, label: "Serif"),
            .init(value: EditorFont.monospaced.rawValue, label: "Mono"),
            .init(
                value: family == nil ? "choose" : editorFont,
                label: family.map { Text(verbatim: $0) } ?? Text("Choose…"),
                name: family == nil ? Text("Choose Font") : nil,
                isName: family != nil, action: onChoose, identifier: "otherFontsButton"),
        ]
    }
}
