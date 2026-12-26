// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The `editorFont` setting, read and written by views only here (CV-11.5): the Font segments and the font chooser
/// choose the same font.
@Observable
final class EditorFontModel {
    /// The one font of the editor.
    static let shared = EditorFontModel()

    /// The font in use, as the setting stores it (`EditorFont.rawValue`). Another one chosen wins over a family still
    /// downloading, which no longer becomes the choice when it ends.
    var choice: String {
        didSet {
            Preferences.store.set(choice, forKey: Preferences.editorFont)
            if choice != oldValue { requested = nil }  // the same one: an arrow at the end, or VoiceOver's press
        }
    }
    /// The family asked for last, in any chooser. A download that ends later is chosen only while it is still this
    /// one; kept here, so a closed chooser's download never wins over a later choice.
    @ObservationIgnored var requested: String?

    private init() {
        choice = Preferences.store.string(forKey: Preferences.editorFont) ?? Preferences.defaultFont.rawValue
    }
}
