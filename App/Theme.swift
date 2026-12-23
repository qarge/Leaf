// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// Light, dark or whatever the system uses.
enum Theme: String, CaseIterable {
    case system
    case light
    case dark

    /// The one chosen in Settings.
    static var current: Theme {
        Theme(rawValue: Preferences.store.string(forKey: Preferences.theme) ?? "") ?? Preferences.defaultTheme
    }

    /// The appearance the app takes; nil follows the system.
    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
