// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import Editor
import KeyboardShortcuts
import LeafCore
import SwiftUI
import os

extension KeyboardShortcuts.Name {
    /// ⇧⌘Space avoids the macOS defaults for Spotlight, Finder search, input sources and the emoji viewer.
    static let toggleSheet = Self("toggleSheet", initial: .init(.space, modifiers: [.command, .shift]))
    /// ⌃⌥N rather than ⌃N: ⌃N moves down a line in every macOS text field, and a global shortcut would take it away.
    static let newNote = Self("newNote", initial: .init(.n, modifiers: [.control, .option]))
    static let gallery = Self("gallery", initial: .init(.g, modifiers: [.control, .option]))
    /// Fills the screen's working area, and restores the previous size on the next press.
    static let maximizeSheet = Self("maximizeSheet", initial: .init(.m, modifiers: [.control, .option]))
}

enum Preferences {
    static let notesFolderPath = "notesFolderPath"
    static let recoveryFolderPath = "recoveryFolderPath"  // Debug builds only, for UI tests
    static let lastNoteID = "lastNoteID"
    static let lastNotePath = "lastNotePath"
    /// Recently used notes and where their caret was: `[["id": UUID string, "location": Int]]`, newest first.
    static let caretPositions = "caretPositions"
    static let showDockIcon = "showDockIcon"
    static let welcomeShown = "welcomeShown"
    static let theme = "theme"
    /// How much of what is behind the sheet shows through, 0…1.
    static let sheetTransparency = "sheetTransparency"
    static let hideFromScreenCapture = "hideFromScreenCapture"
    static let editorFont = "editorFont"
    static let editorFontSize = "editorFontSize"

    static let defaultNotesFolder = URL.documentsDirectory.appending(path: "Leaf")
    static let defaultTransparency = 0.35

    static let defaultFontSize = 15.0

    static var editorStyle: EditorStyle {
        var style = EditorStyle()
        style.font = EditorFont(rawValue: store.string(forKey: editorFont) ?? "") ?? .system
        style.fontSize = store.object(forKey: editorFontSize) as? Double ?? defaultFontSize
        return style
    }

    /// Whether the first-launch tour is done. UI tests pass `-welcomeShown YES` to skip it.
    static var welcomeWasShown: Bool {
        store.bool(forKey: welcomeShown) || UserDefaults.standard.bool(forKey: welcomeShown)
    }

    static var transparency: Double {
        store.object(forKey: sheetTransparency) as? Double ?? defaultTransparency
    }

    static var notesFolder: URL {
        UserDefaults.standard.string(forKey: notesFolderPath).map { URL(filePath: $0) } ?? defaultNotesFolder
    }

    /// Where Leaf keeps its settings, the last note, carets and gallery choices. UI tests and manual checks (Debug
    /// builds started with `-recoveryFolderPath`) use a separate domain, so they never touch the owner's values.
    /// The notes folder is the exception: it is read from the standard domain, where launch arguments land.
    static var store: UserDefaults {
        #if DEBUG
            if UserDefaults.standard.string(forKey: recoveryFolderPath) != nil,
                let testing = UserDefaults(suiteName: "com.example.Leaf.testing")
            {
                return testing
            }
        #endif
        return .standard
    }

    /// The search index, a cache that can be deleted at any time. UI tests and manual checks keep theirs apart.
    static var searchIndex: URL {
        #if DEBUG
            if UserDefaults.standard.string(forKey: recoveryFolderPath) != nil {
                return recoveryFolder.deletingLastPathComponent().appending(path: "search.sqlite")
            }
        #endif
        return URL.cachesDirectory.appending(path: "Leaf/search.sqlite")
    }

    /// Earlier versions of notes, kept locally. UI tests and manual checks keep theirs apart.
    static var historyFolder: URL {
        #if DEBUG
            if UserDefaults.standard.string(forKey: recoveryFolderPath) != nil {
                return recoveryFolder.deletingLastPathComponent().appending(path: "history")
            }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Leaf/History")
    }

    static var recoveryFolder: URL {
        #if DEBUG
            if let path = UserDefaults.standard.string(forKey: recoveryFolderPath) { return URL(filePath: path) }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Leaf/Recovery")
    }
}

/// Light, dark or whatever the system uses.
enum Theme: String, CaseIterable {
    case system
    case light
    case dark

    static var current: Theme {
        Theme(rawValue: Preferences.store.string(forKey: Preferences.theme) ?? "") ?? .system
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum Log {
    static let app = Logger(subsystem: "Leaf", category: "App")
}

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sheet = SheetController()
    private var statusItem: NSStatusItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["NSDisabledCharacterPaletteMenuItem": true])
        let showDockIcon = Preferences.store.bool(forKey: Preferences.showDockIcon)
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
        NSApp.appearance = Theme.current.appearance
        NSApp.mainMenu = makeMainMenu()
        statusItem = makeStatusItem()
        KeyboardShortcuts.onKeyDown(for: .toggleSheet) { [weak self] in self?.sheet.toggle() }
        KeyboardShortcuts.onKeyDown(for: .newNote) { [weak self] in self?.newNote() }
        KeyboardShortcuts.onKeyDown(for: .gallery) { [weak self] in self?.showGallery() }
        KeyboardShortcuts.onKeyDown(for: .maximizeSheet) { [weak self] in self?.sheet.toggleMaximize() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        // Settings write straight into user defaults; the app and the sheet follow along.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: Preferences.store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                NSApp.appearance = Theme.current.appearance
                self?.sheet.applyAppearanceSettings()
            }
        }
        sheet.onNotesFolderChange = { [weak self] folder in self?.openNotesFolder(folder) }
        openNotesFolder(Preferences.notesFolder)
        if !Preferences.welcomeWasShown { sheet.showWelcome() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await sheet.flush(renaming: true)
            guard sheet.hasUnsavedChanges else {
                sender.reply(toApplicationShouldTerminate: true)
                return
            }
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Leaf could not save your note")
            alert.informativeText = String(
                localized:
                    "The unsaved text stays in the recovery journal and will be restored the next time Leaf opens.")
            alert.addButton(withTitle: String(localized: "Quit Anyway"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            NSApp.activate()
            sender.reply(toApplicationShouldTerminate: alert.runModal() == .alertFirstButtonReturn)
        }
        return .terminateLater
    }

    private func openNotesFolder(_ folder: URL) {
        let store = NoteStore(
            folder: folder, recoveryFolder: Preferences.recoveryFolder,
            history: VersionHistory(folder: Preferences.historyFolder))
        Task { await sheet.start(store: store) }
    }

    private func saveNow() {
        Task { await sheet.flush() }
    }

    // MARK: Actions

    @objc private func toggleSheet() {
        sheet.toggle()
    }

    @objc private func hideSheet() {
        sheet.hide()
    }

    @objc private func newNote() {
        Task { await sheet.newNote() }
    }

    @objc private func showGallery() {
        Task { await sheet.toggleGallery() }
    }

    @objc private func trashNote() {
        Task { await sheet.trashNote() }
    }

    @objc private func showHistory() {
        Task { await sheet.toggleHistory() }
    }

    @objc private func archiveNote() {
        Task { await sheet.archiveNote() }
    }

    @objc private func showShortcuts() {
        sheet.toggleShortcuts()
    }

    @objc private func findInNote() {
        sheet.toggleFind()
    }

    @objc private func findNext() {
        sheet.stepFind(1)
    }

    @objc private func findPrevious() {
        sheet.stepFind(-1)
    }

    @objc private func searchNotes() {
        sheet.toggleQuickOpen()
    }

    @objc private func showSettings() {
        sheet.showSettings()
    }

    // MARK: Menus

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "leaf", accessibilityDescription: "Leaf")
        item.button?.setAccessibilityIdentifier("leafStatusItem")

        let menu = NSMenu()
        let toggle = menu.addItem(
            withTitle: String(localized: "Show or Hide Sheet"), action: #selector(toggleSheet), keyEquivalent: "")
        toggle.target = self
        toggle.identifier = NSUserInterfaceItemIdentifier("toggleSheet")
        toggle.setShortcut(for: .toggleSheet)
        let new = menu.addItem(withTitle: String(localized: "New Note"), action: #selector(newNote), keyEquivalent: "")
        new.target = self
        new.identifier = NSUserInterfaceItemIdentifier("newNote")
        new.setShortcut(for: .newNote)
        let all = menu.addItem(
            withTitle: String(localized: "All Notes"), action: #selector(showGallery), keyEquivalent: "")
        all.target = self
        all.identifier = NSUserInterfaceItemIdentifier("gallery")
        all.setShortcut(for: .gallery)
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(showSettings), keyEquivalent: ",")
            .target = self
        menu.addItem(
            withTitle: String(localized: "Quit Leaf"), action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        item.menu = menu
        return item
    }

    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: String(localized: "Settings…"), action: #selector(showSettings), keyEquivalent: ",")
            .target = self
        appMenu.addItem(withTitle: String(localized: "Hide Sheet"), action: #selector(hideSheet), keyEquivalent: "w")
            .target = self
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: String(localized: "Quit Leaf"), action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")

        let editMenu = NSMenu(title: String(localized: "Edit"))
        editMenu.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(
            withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: String(localized: "Find…"), action: #selector(findInNote), keyEquivalent: "f")
            .target = self
        editMenu.addItem(withTitle: String(localized: "Find Next"), action: #selector(findNext), keyEquivalent: "g")
            .target = self
        let previous = editMenu.addItem(
            withTitle: String(localized: "Find Previous"), action: #selector(findPrevious), keyEquivalent: "G")
        previous.target = self
        editMenu.addItem(.separator())
        // Replaces the item AppKit would add on its own (disabled at launch), which cannot reach the non-activating sheet.
        editMenu.addItem(
            withTitle: String(localized: "Emoji & Symbols"), action: #selector(MarkdownTextView.showEmojiPicker(_:)),
            keyEquivalent: " "
        ).keyEquivalentModifierMask = [.control, .command]

        // Formatting commands are handled by the editor's text view through the responder chain.
        let formatMenu = NSMenu(title: String(localized: "Format"))
        for (title, action, key, modifiers) in [
            (String(localized: "Bold"), #selector(MarkdownTextView.toggleBold(_:)), "b", NSEvent.ModifierFlags.command),
            (String(localized: "Italic"), #selector(MarkdownTextView.toggleItalic(_:)), "i", [.command]),
            (
                String(localized: "Strikethrough"), #selector(MarkdownTextView.toggleStrikethrough(_:)), "x",
                [.command, .shift]
            ),
            (String(localized: "Highlight"), #selector(MarkdownTextView.toggleHighlight(_:)), "h", [.command, .shift]),
            (String(localized: "Link"), #selector(MarkdownTextView.insertMarkdownLink(_:)), "k", [.command]),
        ] {
            formatMenu.addItem(withTitle: title, action: action, keyEquivalent: key).keyEquivalentModifierMask =
                modifiers
        }

        let viewMenu = NSMenu(title: String(localized: "View"))
        viewMenu.addItem(
            withTitle: String(localized: "Show Markdown Source"),
            action: #selector(MarkdownTextView.toggleMarkdownSource(_:)), keyEquivalent: "u"
        ).keyEquivalentModifierMask = [.command, .option]

        let fileMenu = NSMenu(title: String(localized: "File"))
        fileMenu.addItem(withTitle: String(localized: "New Note"), action: #selector(newNote), keyEquivalent: "n")
            .target =
            self
        fileMenu.addItem(withTitle: String(localized: "All Notes"), action: #selector(showGallery), keyEquivalent: "o")
            .target = self
        fileMenu.addItem(
            withTitle: String(localized: "Search Notes…"), action: #selector(searchNotes), keyEquivalent: "p"
        ).target = self
        fileMenu.addItem(.separator())
        fileMenu.addItem(
            withTitle: String(localized: "Archive Note"), action: #selector(archiveNote), keyEquivalent: "e"
        )
        .target = self
        fileMenu.addItem(
            withTitle: String(localized: "Move Note to Trash"), action: #selector(trashNote), keyEquivalent: ""
        )
        .target = self
        let history = fileMenu.addItem(
            withTitle: String(localized: "Version History"), action: #selector(showHistory), keyEquivalent: "h")
        history.keyEquivalentModifierMask = [.command, .option]
        history.target = self

        let helpMenu = NSMenu(title: String(localized: "Help"))
        helpMenu.addItem(
            withTitle: String(localized: "Keyboard Shortcuts"), action: #selector(showShortcuts), keyEquivalent: "/"
        ).target = self

        let mainMenu = NSMenu()
        for submenu in [appMenu, fileMenu, editMenu, formatMenu, viewMenu, helpMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        return mainMenu
    }
}
