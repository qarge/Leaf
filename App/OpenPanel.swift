// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import UniformTypeIdentifiers

/// The open panel, run over the sheet (CV-14.14): the sheet never activates the app, but a modal open panel needs it.
enum OpenPanel {
    /// Asks for one folder, starting at `path` when there is one: the folder chosen, or nil.
    static func chooseFolder(_ message: String, from path: String? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = path.map { URL(filePath: $0) }
        return run(panel, message).first
    }

    /// Asks for files of `types`: those chosen, or none.
    static func chooseFiles(_ message: String, of types: [UTType]) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = true
        return run(panel, message)
    }

    private static func run(_ panel: NSOpenPanel, _ message: String) -> [URL] {
        panel.message = message
        NSApp.activate()
        return panel.runModal() == .OK ? panel.urls : []
    }
}
