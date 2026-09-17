// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Editor
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

/// Settings, shown inside the sheet as glass cards.
struct SettingsView: View {
    let onBack: () -> Void
    let onHide: () -> Void
    let onNotesFolderChange: (URL) -> Void

    @AppStorage(Preferences.notesFolderPath) private var notesFolderPath = Preferences.defaultNotesFolder.path
    @AppStorage(Preferences.showDockIcon, store: Preferences.store) private var showDockIcon = false
    @AppStorage(Preferences.theme, store: Preferences.store) private var theme = Theme.system.rawValue
    @AppStorage(Preferences.sheetTransparency, store: Preferences.store) private var transparency = Preferences
        .defaultTransparency
    @AppStorage(Preferences.hideFromScreenCapture, store: Preferences.store) private var hideFromScreenCapture = false
    @AppStorage(Preferences.editorFont, store: Preferences.store) private var editorFont = EditorFont.system.rawValue
    @AppStorage(Preferences.editorFontSize, store: Preferences.store) private var fontSize = Preferences.defaultFontSize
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
            .padding(.top, 6)
            .padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 12) {
                    card("Shortcuts") {
                        shortcut("Show or hide the sheet", .toggleSheet)
                        shortcut("New note", .newNote)
                        shortcut("All notes", .gallery)
                        shortcut("Maximize the sheet", .maximizeSheet)
                    }
                    card("Appearance") {
                        HStack {
                            Text("Theme")
                            Spacer()
                            GlassSegments(
                                selection: $theme,
                                segments: [
                                    .init(
                                        value: Theme.system.rawValue, systemImage: "circle.lefthalf.filled",
                                        label: "System"),
                                    .init(value: Theme.light.rawValue, systemImage: "sun.max", label: "Light"),
                                    .init(value: Theme.dark.rawValue, systemImage: "moon", label: "Dark"),
                                ])
                        }
                        HStack(spacing: 12) {
                            Text("Transparency")
                            GlassSlider(value: $transparency, label: "Transparency")
                        }
                        toggle("Hide from screen capture", $hideFromScreenCapture)
                    }
                    card("Text") {
                        HStack {
                            Text("Font")
                            Spacer()
                            GlassSegments(
                                selection: $editorFont,
                                segments: [
                                    .init(value: EditorFont.system.rawValue, label: "Default"),
                                    .init(value: EditorFont.rounded.rawValue, label: "Rounded"),
                                    .init(value: EditorFont.serif.rawValue, label: "Serif"),
                                    .init(value: EditorFont.monospaced.rawValue, label: "Mono"),
                                ])
                        }
                        HStack(spacing: 12) {
                            Text("Size")
                            GlassSlider(value: $fontSize, range: 12...22, label: "Size")
                            Text(fontSize.formatted(.number.precision(.fractionLength(0))))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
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
