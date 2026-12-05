// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The theme, System, Light or Dark, in Settings and in Welcome.
struct ThemePicker: View {
    @AppStorage(Preferences.theme, store: Preferences.store) private var theme = Preferences.defaultTheme.rawValue

    var body: some View {
        SoftSegments(
            selection: $theme,
            segments: [
                .init(value: Theme.system.rawValue, systemImage: "circle.lefthalf.filled", label: "System"),
                .init(value: Theme.light.rawValue, systemImage: "sun.max", label: "Light"),
                .init(value: Theme.dark.rawValue, systemImage: "moon", label: "Dark"),
            ])
    }
}
