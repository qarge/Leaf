// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import UniformTypeIdentifiers

/// The open panel, run over the sheet (CV-14.14): the sheet never activates the app, but a modal open panel needs it.
enum OpenPanel {
    /// Asks for one folder, starting at `path` when there is one: the folder chosen, or nil.
    static func chooseFolder(_ message: String, from path: String? = nil) -> URL? {
        run(message) { panel in
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.directoryURL = path.map { URL(filePath: $0) }
        }.first
    }

    /// Asks for another notes folder, starting at the one in use at `path`: the folder chosen, or nil when it is that
    /// one.
    static func chooseNotesFolder(from path: String) -> URL? {
        let url = chooseFolder(String(localized: "Choose a folder for your notes"), from: path)
        return url?.path == path ? nil : url
    }

    /// Asks for files of `types`, and folders too when `includesFolders`: those chosen, or none.
    static func chooseFiles(_ message: String, of types: [UTType], includesFolders: Bool = false) -> [URL] {
        run(message) { panel in
            panel.allowedContentTypes = includesFolders ? types + [.folder] : types
            panel.canChooseDirectories = includesFolders
            panel.allowsMultipleSelection = true
        }
    }

    private static func run(_ message: String, setUp: (NSOpenPanel) -> Void) -> [URL] {
        let panel = NSOpenPanel()
        setUp(panel)
        panel.message = message
        NSApp.activate()
        return panel.runModal() == .OK ? panel.urls : []
    }
}
