// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import SwiftUI

/// A folder setting (DS-3.9), in Settings and in Welcome: the folder in use, shortened with a tilde, and Choose….
struct FolderRow: View {
    /// The most the path takes beside the button, in points: a long one is cut in the middle.
    private static let pathMaxWidth: CGFloat = 170

    let title: LocalizedStringKey
    let path: String
    let detail: LocalizedStringKey
    /// What VoiceOver calls Choose…: what a press does (DS-3.26).
    let chooseName: LocalizedStringKey
    let choose: () -> Void

    var body: some View {
        SettingRow(title, detail: detail) {
            HStack(spacing: Look.Space.m) {
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .foregroundStyle(Look.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: Self.pathMaxWidth, alignment: .trailing)
                    .help(path)
                SoftTextButton(title: "Choose…", action: choose).accessibilityLabel(chooseName)
            }
        }
    }

    /// Asks for a folder in an open panel that starts at `path`: the one chosen, or nil.
    static func chooseFolder(_ message: String, from path: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = message
        panel.directoryURL = URL(filePath: path)
        // The sheet never activates the app, but a modal open panel needs it.
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
}
