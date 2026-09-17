// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let onNotesFolderChange: (URL) -> Void

    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.showDockIcon) private var showDockIcon = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        Form {
            KeyboardShortcuts.Recorder("Show or hide the sheet:", name: .toggleSheet)
            KeyboardShortcuts.Recorder("New note:", name: .newNote)
            KeyboardShortcuts.Recorder("All notes:", name: .gallery)

            LabeledContent("Notes folder:") {
                HStack {
                    Text((notesFolderPath as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(notesFolderPath)
                    Button("Choose…", action: chooseNotesFolder)
                }
            }

            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
            if let loginItemError {
                Text(loginItemError).font(.caption).foregroundStyle(.red)
            }

            Toggle("Show icon in Dock", isOn: $showDockIcon)
                .onChange(of: showDockIcon) { _, show in
                    NSApp.setActivationPolicy(show ? .regular : .accessory)
                }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: true, vertical: true)
    }

    private func chooseNotesFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = String(localized: "Choose a folder for your notes")
        panel.directoryURL = URL(filePath: notesFolderPath)
        guard panel.runModal() == .OK, let url = panel.url, url.path != notesFolderPath else { return }
        notesFolderPath = url.path
        onNotesFolderChange(url)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = String(localized: "Could not change the login item: \(error.localizedDescription)")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
