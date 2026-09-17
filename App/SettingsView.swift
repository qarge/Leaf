// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import KeyboardShortcuts
import ServiceManagement
import SwiftUI

/// Settings, shown inside the sheet as glass cards.
struct SettingsView: View {
    let onBack: () -> Void
    let onHide: () -> Void
    let onNotesFolderChange: (URL) -> Void

    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.showDockIcon) private var showDockIcon = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                GlassIconButton(systemImage: "chevron.left", label: "Back", action: onBack)
                    .accessibilityIdentifier("backButton")
                Text("Settings").font(.headline)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ScrollView {
                VStack(spacing: 12) {
                    card("Shortcuts") {
                        shortcut("Show or hide the sheet", .toggleSheet)
                        shortcut("New note", .newNote)
                        shortcut("All notes", .gallery)
                    }
                    card("Notes") {
                        HStack {
                            Text((notesFolderPath as NSString).abbreviatingWithTildeInPath)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(notesFolderPath)
                            Spacer()
                            Button(action: chooseNotesFolder) {
                                Text("Choose…").padding(.horizontal, 12).padding(.vertical, 5)
                            }
                            .buttonStyle(.plain)
                            .glassSurface(in: Capsule(), interactive: true)
                        }
                    }
                    card("General") {
                        toggle("Launch at login", $launchAtLogin)
                            .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                        if let loginItemError {
                            Text(loginItemError).font(.caption).foregroundStyle(.red)
                        }
                        toggle("Show icon in Dock", $showDockIcon)
                            .onChange(of: showDockIcon) { _, show in
                                NSApp.setActivationPolicy(show ? .regular : .accessory)
                            }
                    }
                }
                .padding(12)
            }
        }
        .onExitCommand(perform: onHide)
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14))
    }

    private func shortcut(_ title: LocalizedStringKey, _ name: KeyboardShortcuts.Name) -> some View {
        HStack {
            Text(title)
            Spacer()
            KeyboardShortcuts.Recorder(for: name)
        }
    }

    private func toggle(_ title: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn).toggleStyle(.switch).labelsHidden()
        }
    }

    private func chooseNotesFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = String(localized: "Choose a folder for your notes")
        panel.directoryURL = URL(filePath: notesFolderPath)
        // The sheet never activates the app, but a modal open panel needs it.
        NSApp.activate()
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
