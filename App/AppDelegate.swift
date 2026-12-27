// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreSpotlight
import CoreText
import Editor
import KeyboardShortcuts
import LeafCore
import UserNotifications

/// Leaf's shell: the menus, the global shortcuts, what other apps hand Leaf, launching and quitting. The app holds it
/// from launch to quit, so its tasks hold it too, with no `[weak self]` (CV-7.4).
@main
final class AppDelegate: NSObject {
    /// How long after launch Settings are built, so they open at once and the launch does not wait for them.
    private static let settingsDelay = Duration.seconds(1.5)

    private let sheet = SheetController()
    private var statusItem: NSStatusItem?
    /// The block observers' tokens (CV-7.5), never removed: they go with the app.
    private var observers: [any NSObjectProtocol] = []

    /// Starts the app with this delegate; it returns only as Leaf quits.
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    // MARK: Opening and saving

    /// Links and the Shortcuts actions (`LeafIntents`) come here.
    func perform(_ link: LeafLink) {
        Task { await sheet.perform(link) }
    }

    private func openNotesFolder(_ folder: URL) {
        let store = NoteStore(
            folder: folder, recoveryFolder: Preferences.recoveryFolder, archiveFolder: Preferences.archiveFolder,
            pastArchives: Preferences.pastArchiveFolders)
        Task { await sheet.start(store: store) }
    }

    private func saveNow() {
        Task { await sheet.flushEverything(renames: false) }
    }

    /// Sleep, a changed setting and changed fonts.
    private func observeChanges() {
        let sleep = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        // Settings write straight into user defaults; the app and the sheet follow along.
        let settings = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: Preferences.store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                NSApp.appearance = Theme.current.appearance
                self?.sheet.applyAppearanceSettings()
            }
        }
        // Added fonts count for this process only, so every launch registers them again (ADR-0012). Registering,
        // removing or downloading a font posts this notification; a family that was missing may draw now.
        let fonts = NotificationCenter.default.addObserver(
            forName: NSNotification.Name(kCTFontManagerRegisteredFontsChangedNotification as String), object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sheet.fontsDidChange() }
        }
        observers = [sleep, settings, fonts]
    }

    // MARK: Actions

    @objc private func toggleSheet() {
        sheet.toggle()
    }

    /// The status menu's Open Leaf: like the main shortcut, but it never hides a sheet that is already up.
    @objc private func openSheet() {
        if !sheet.isSheetShown { sheet.toggle() }
    }

    @objc private func hideSheet() {
        sheet.hide()
    }

    @objc private func newNote() {
        sheet.startNewNote()
    }

    /// File → Open as Sticky Note.
    @objc private func openInWindow() {
        Task { await sheet.openCurrentNoteInWindow() }
    }

    @objc private func goBack() {
        sheet.goInHistory(by: -1)
    }

    @objc private func goForward() {
        sheet.goInHistory(by: 1)
    }

    /// View → Focus Mode and Typewriter Mode: settings, so Settings shows them too and they last.
    @objc private func toggleFocusMode() {
        let isOn = Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault)
        Preferences.store.set(!isOn, forKey: Preferences.focusMode)
    }

    @objc private func toggleTypewriterMode() {
        let isOn = Preferences.isOn(Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
        Preferences.store.set(!isOn, forKey: Preferences.typewriterMode)
    }

    @objc private func toggleMaximize() {
        sheet.toggleMaximize()
    }

    @objc private func openTodaysNote() {
        sheet.startTodaysNote()
    }

    /// The New Leaf Note service: the text selected in any app becomes a new note.
    @objc func newNoteFromSelection(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        sheet.captureNewNote(from: pasteboard)
    }

    @objc private func showGallery() {
        Task { await sheet.toggleGallery() }
    }

    @objc private func trashNote() {
        Task { await sheet.trashInView() }
    }

    /// File → Encrypt Note…, or Remove Encryption while an encrypted note is unlocked.
    @objc private func toggleEncryption() {
        Task { await sheet.toggleEncryption() }
    }

    @objc private func changePassword() {
        sheet.openChangePasswordCard()
    }

    @objc private func archiveNote() {
        Task { await sheet.archiveInView() }
    }

    @objc private func setSelfDelete(_ sender: NSMenuItem) {
        guard let url = sheet.note?.url else { return }
        Task { await sheet.setSelfDelete(of: url, after: sender.tag == 0 ? nil : sender.tag) }
    }

    @objc private func showShortcuts() {
        sheet.toggleShortcuts()
    }

    @objc private func showOutline() {
        sheet.toggleOutline()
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
        Task { await sheet.searchGallery() }
    }

    @objc private func exportNote(_ sender: NSMenuItem) {
        guard let format = (sender.representedObject as? String).flatMap(ExportFormat.init(rawValue:)) else { return }
        sheet.exportNote(as: format)
    }

    @objc private func copyAsRichText() {
        sheet.copyAsRichText()
    }

    /// ⌘Q. While the sheet floats over another app, whose menu bar is the one on screen, it works like Esc: the
    /// note is saved and the sheet hides, and Leaf keeps running (audit AP-3). Leaf quits from
    /// its menu bar icon (Quit Leaf), or with ⌘Q while Leaf itself is the active app.
    @objc private func quitOrHideSheet(_ sender: Any?) {
        // `NSApp.isActive` is true too while the sheet has the keyboard over another app.
        if !NSRunningApplication.current.isActive, sheet.isSheetShown {
            sheet.hide()
        } else {
            NSApp.terminate(sender)
        }
    }

    @objc private func showSettings() {
        sheet.showSettings()
    }

    // MARK: Menus

    private func makeStatusItem() -> NSStatusItem {
        // As wide as the leaf and the system's own margin around it, not a square the bar's height: a square left a
        // wide dead area beside the icon that still opened the menu.
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "leaf", accessibilityDescription: "Leaf")
        item.button?.imagePosition = .imageOnly
        item.button?.setAccessibilityIdentifier("leafStatusItem")

        // Short, in two groups: open, the app. The status menu hides item images, so each icon goes into the title
        // itself.
        let menu = NSMenu()
        for command in [
            (
                String(localized: "Open Leaf"), "leaf", #selector(openSheet), KeyboardShortcuts.Name.toggleSheet,
                "toggleSheet"
            ),
            (String(localized: "New Note"), "square.and.pencil", #selector(newNote), .newNote, "newNote"),
            (String(localized: "Show Gallery"), "square.grid.2x2", #selector(showGallery), .gallery, "gallery"),
            (String(localized: "Today"), "calendar", #selector(openTodaysNote), .todaysNote, "todaysNote"),
        ] {
            let (title, systemImage, action, name, identifier) = command
            let entry = add(title, systemImage, action, name, to: menu)
            entry.identifier = NSUserInterfaceItemIdentifier(identifier)
        }
        menu.addItem(.separator())
        let settings = add(String(localized: "Settings…"), nil, #selector(showSettings), key: ",", to: menu)
        settings.identifier = NSUserInterfaceItemIdentifier("settings")
        settings.image = .settingsNut
        let quit = add(String(localized: "Quit"), "power", #selector(NSApplication.terminate(_:)), key: "q", to: menu)
        quit.target = nil
        quit.identifier = NSUserInterfaceItemIdentifier("quit")
        for entry in menu.items where !entry.isSeparatorItem { entry.showImageInTitle() }
        item.menu = menu
        return item
    }

    /// A menu item with an SF Symbol, whose key equivalent follows the shortcut recorded for `name`. `target` is
    /// nil for commands the text view answers through the responder chain.
    @discardableResult
    private func add(
        _ title: String, _ systemImage: String?, _ action: Selector, _ name: KeyboardShortcuts.Name, to menu: NSMenu,
        goesToResponder: Bool = false
    ) -> NSMenuItem {
        let item = add(title, systemImage, action, key: "", to: menu)
        item.target = goesToResponder ? nil : self
        item.setShortcut(for: name)
        return item
    }

    /// A menu item with an SF Symbol (nil for an image of Leaf's own, set after) and a fixed key equivalent (or none),
    /// aimed at the app delegate.
    @discardableResult
    private func add(_ title: String, _ systemImage: String?, _ action: Selector?, key: String, to menu: NSMenu)
        -> NSMenuItem
    {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        item.image = systemImage.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return item
    }

    /// Bold to Insert Table: Format in the menu bar, and again at the top of the editor's right-click menu, so the
    /// formatting is there for the mouse too. The text view answers them through the responder chain.
    private func makeFormatMenu() -> NSMenu {
        let formatMenu = NSMenu(title: String(localized: "Format"))
        for (title, systemImage, action, name) in [
            (
                String(localized: "Bold"), "bold", #selector(MarkdownTextView.toggleBold(_:)),
                KeyboardShortcuts.Name.formatBold
            ),
            (String(localized: "Italic"), "italic", #selector(MarkdownTextView.toggleItalic(_:)), .formatItalic),
            (
                String(localized: "Strikethrough"), "strikethrough",
                #selector(MarkdownTextView.toggleStrikethrough(_:)),
                .formatStrikethrough
            ),
            (
                String(localized: "Highlight"), "highlighter", #selector(MarkdownTextView.toggleHighlight(_:)),
                .formatHighlight
            ),
            (String(localized: "Add Link"), "link", #selector(MarkdownTextView.insertMarkdownLink(_:)), .formatLink),
            (
                String(localized: "Insert Table"), "tablecells", #selector(MarkdownTextView.insertMarkdownTable(_:)),
                .formatTable
            ),
        ] {
            add(title, systemImage, action, name, to: formatMenu, goesToResponder: true)
        }
        return formatMenu
    }

    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        add(String(localized: "Settings…"), nil, #selector(showSettings), .sheetSettings, to: appMenu).image =
            .settingsNut
        add(String(localized: "Hide the Sheet"), "eye.slash", #selector(hideSheet), .sheetHide, to: appMenu)
        appMenu.addItem(.separator())
        add(String(localized: "Quit Leaf"), "power", #selector(quitOrHideSheet), key: "q", to: appMenu)

        // Standard editing commands go to the text view through the responder chain.
        let editMenu = NSMenu(title: String(localized: "Edit"))
        for (title, systemImage, action, key) in [
            (String(localized: "Undo"), "arrow.uturn.backward", Selector(("undo:")), "z"),
            (String(localized: "Redo"), "arrow.uturn.forward", Selector(("redo:")), "Z"),
        ] {
            add(title, systemImage, action, key: key, to: editMenu).target = nil
        }
        editMenu.addItem(.separator())
        add(String(localized: "Cut"), "scissors", #selector(NSText.cut(_:)), key: "x", to: editMenu).target = nil
        add(String(localized: "Copy"), "doc.on.doc", #selector(NSText.copy(_:)), key: "c", to: editMenu).target = nil
        add(
            String(localized: "Copy with Formatting"), "doc.richtext", #selector(copyAsRichText), .copyRichText,
            to: editMenu)
        add(
            String(localized: "Copy Code Block"), "curlybraces", #selector(MarkdownTextView.copyCodeBlock(_:)),
            .copyCodeBlock, to: editMenu, goesToResponder: true)
        add(String(localized: "Paste"), "doc.on.clipboard", #selector(NSText.paste(_:)), key: "v", to: editMenu)
            .target = nil
        add(
            String(localized: "Select All"), "character.textbox", #selector(NSText.selectAll(_:)), key: "a",
            to: editMenu
        )
        .target = nil
        editMenu.addItem(.separator())
        add(String(localized: "Find in Note…"), "magnifyingglass", #selector(findInNote), .sheetFind, to: editMenu)
        add(String(localized: "Find Next"), "chevron.down", #selector(findNext), .findNext, to: editMenu)
        add(String(localized: "Find Previous"), "chevron.up", #selector(findPrevious), .findPrevious, to: editMenu)
        editMenu.addItem(.separator())
        // Replaces the item AppKit would add on its own (disabled at launch), which cannot reach the non-activating
        // sheet. The text view handles it through the responder chain, so it needs no target.
        add(
            String(localized: "Emoji & Symbols"), "face.smiling", #selector(MarkdownTextView.showEmojiPicker(_:)),
            .sheetEmoji, to: editMenu, goesToResponder: true)

        let formatMenu = makeFormatMenu()
        formatMenu.addItem(TableControls.menuItem())
        formatMenu.addItem(ReminderClock.menuItem())

        let viewMenu = NSMenu(title: String(localized: "View"))
        add(
            String(localized: "Outline of Headings"), "list.bullet.indent", #selector(showOutline), .sheetOutline,
            to: viewMenu)
        add(
            String(localized: "Show Markdown Source"), "chevron.left.forwardslash.chevron.right",
            #selector(MarkdownTextView.toggleMarkdownSource(_:)), .sheetSource, to: viewMenu, goesToResponder: true)
        add(
            String(localized: "Maximize the Sheet"), "arrow.up.left.and.arrow.down.right", #selector(toggleMaximize),
            .maximizeSheet, to: viewMenu)
        viewMenu.addItem(.separator())
        add(String(localized: "Back"), "chevron.backward", #selector(goBack), .historyBack, to: viewMenu)
        add(String(localized: "Forward"), "chevron.forward", #selector(goForward), .historyForward, to: viewMenu)
        viewMenu.addItem(.separator())
        add(String(localized: "Focus Mode"), "scope", #selector(toggleFocusMode), .focusMode, to: viewMenu)
        add(
            String(localized: "Typewriter Mode"), "text.line.first.and.arrowtriangle.forward",
            #selector(toggleTypewriterMode), .typewriterMode, to: viewMenu)

        let fileMenu = NSMenu(title: String(localized: "File"))
        for (title, systemImage, action, name) in [
            (
                String(localized: "New Note"), "square.and.pencil", #selector(newNote),
                KeyboardShortcuts.Name.sheetNewNote
            ),
            (String(localized: "Show Gallery"), "square.grid.2x2", #selector(showGallery), .sheetGallery),
            (String(localized: "Search All Notes"), "magnifyingglass", #selector(searchNotes), .sheetSearch),
            (String(localized: "Move Note to Archive"), "archivebox", #selector(archiveNote), .sheetArchive),
        ] {
            add(title, systemImage, action, name, to: fileMenu)
        }
        add(
            String(localized: "Open as Sticky Note"), "note.text", #selector(openInWindow),
            .openInWindow, to: fileMenu)
        fileMenu.addItem(.separator())
        add(String(localized: "Today’s Note"), "calendar", #selector(openTodaysNote), .sheetTodaysNote, to: fileMenu)
        fileMenu.addItem(.separator())
        let selfDeleteMenu = NSMenu(title: String(localized: "Delete When Unused"))
        for choice in SelfDelete.choices {
            add(choice.title, nil, #selector(setSelfDelete(_:)), key: "", to: selfDeleteMenu).tag = choice.days ?? 0
        }
        add(String(localized: "Delete When Unused"), "hourglass", nil, key: "", to: fileMenu).submenu = selfDeleteMenu
        add(String(localized: "Encrypt Note…"), "lock", #selector(toggleEncryption), key: "", to: fileMenu)
        add(String(localized: "Change Password…"), "key", #selector(changePassword), key: "", to: fileMenu)
        add(String(localized: "Delete Note"), "trash", #selector(trashNote), key: "", to: fileMenu)
        fileMenu.addItem(.separator())
        let exportMenu = NSMenu(title: String(localized: "Export"))
        for (title, systemImage, tag) in [
            (String(localized: "Markdown File…"), "doc.plaintext", ExportFormat.markdown),
            (String(localized: "Web Page (HTML)…"), "globe", .html),
            (String(localized: "PDF Document…"), "doc.text.image", .pdf),
            (String(localized: "Rich Text (RTF)…"), "doc.richtext", .richText),
        ] {
            add(title, systemImage, #selector(exportNote), key: "", to: exportMenu).representedObject = tag.rawValue
        }
        let export = add(String(localized: "Export Note"), "square.and.arrow.up", nil, key: "", to: fileMenu)
        export.submenu = exportMenu

        let helpMenu = NSMenu(title: String(localized: "Help"))
        add(
            String(localized: "Keyboard Shortcuts"), "keyboard", #selector(showShortcuts), .sheetShortcuts, to: helpMenu
        )

        let mainMenu = NSMenu()
        for submenu in [appMenu, fileMenu, editMenu, formatMenu, viewMenu, helpMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        return mainMenu
    }
}

// MARK: NSApplicationDelegate

extension AppDelegate: NSApplicationDelegate {
    /// Settings carried over first, then the menus and shortcuts, then the notes folder.
    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.migrateFromPlaceholderBundleID()
        KeyboardShortcuts.Name.dropOldGlobalDefaults()
        Preferences.resetTestingSettingsIfAsked()
        // Before launching ends, so a click on a reminder that started Leaf reaches it. Never in testing runs: the
        // notification settings belong to the bundle ID, shared with the installed Leaf.
        if !Preferences.isTestingRun { UNUserNotificationCenter.current().delegate = self }
        Preferences.turnOffSystemEmojiItem()
        let showDockIcon = Preferences.isOn(Preferences.showDockIcon, byDefault: Preferences.showsDockIconByDefault)
        NSApp.setActivationPolicy(showDockIcon ? .regular : .accessory)
        NSApp.appearance = Theme.current.appearance
        NSApp.mainMenu = makeMainMenu()
        let format = NSMenuItem(title: String(localized: "Format"), action: nil, keyEquivalent: "")
        format.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: nil)
        format.submenu = makeFormatMenu()
        MarkdownTextView.formatMenu = format
        statusItem = makeStatusItem()
        KeyboardShortcuts.onKeyDown(for: .toggleSheet) { [weak self] in self?.sheet.toggle() }
        KeyboardShortcuts.onKeyDown(for: .newNote) { [weak self] in self?.newNote() }
        KeyboardShortcuts.onKeyDown(for: .gallery) { [weak self] in self?.showGallery() }
        KeyboardShortcuts.onKeyDown(for: .todaysNote) { [weak self] in self?.openTodaysNote() }
        // The Services menu entries of Config/Info.plist land here.
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        observeChanges()
        Task {
            do {
                try await FontLibrary.registerAddedFonts(in: Preferences.fontsFolder)
            } catch {  // the text draws in the system face; the font chooser says why
                Log.app.error("Could not read the added fonts: \(error.localizedDescription, privacy: .private)")
            }
        }
        sheet.onNotesFolderChange = { [weak self] folder in self?.openNotesFolder(folder) }
        openNotesFolder(Preferences.notesFolder)
        if !Preferences.isWelcomeShown { sheet.showWelcome() }
        Task {
            try? await Task.sleep(for: Self.settingsDelay)  // nothing cancels it
            sheet.prepareSettings()
        }
        application(NSApp, open: Preferences.testingLinks)
    }

    /// A click on the Dock icon (when it is shown) brings the sheet up, as Open Leaf does: Leaf has no other window to
    /// show. A sheet already up stays as it is; showing the note there would close Settings or the gallery.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSheet()
        return false
    }

    /// `leaf:` links from other apps, web pages and scripts (`LeafLink`: open, search, new note).
    func application(_ application: NSApplication, open urls: [URL]) {
        for link in urls.compactMap(LeafLink.init) { perform(link) }
    }

    /// A note chosen in Spotlight (`SpotlightIndex` keys each by its path).
    func application(
        _ application: NSApplication, continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        guard userActivity.activityType == CSSearchableItemActionType,
            let path = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String
        else { return false }
        Task { await sheet.openFromSpotlight(path) }
        return true
    }

    /// Quits once everything typed is saved; when something could not be, it asks first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            guard await !sheet.saveBeforeQuitting() else {
                sender.reply(toApplicationShouldTerminate: true)
                return
            }
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Leaf could not save the note")
            alert.informativeText =
                sheet.panel.isHoldingKeys
                ? String(
                    localized:
                        "What you typed last waits for a new note, which the notes folder has not made yet. If Leaf quits now, it is lost."
                )
                : String(
                    localized:
                        "The unsaved text stays in the recovery journal and will be restored the next time Leaf opens.")
            alert.addButton(withTitle: String(localized: "Quit Anyway"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            // Not run here: a modal alert inside a task holds the main queue, and every save with it, until answered.
            sheet.presentAlert(alert, isOnSheet: false) {
                sender.reply(toApplicationShouldTerminate: $0 == .alertFirstButtonReturn)
            }
        }
        return .terminateLater
    }
}

// MARK: NSMenuItemValidation

extension AppDelegate: NSMenuItemValidation {
    /// The writing modes show a check while they are on.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        // A note's own window routes its keys through this menu too; the sheet's commands would act on the sheet's
        // note, out of sight, so only the editing commands (sent along the responder chain) and Quit work there.
        if NSApp.keyWindow is StickyPanel, menuItem.target === self, menuItem.action != #selector(quitOrHideSheet) {
            return false
        }
        switch menuItem.action {
        case #selector(toggleFocusMode):
            menuItem.state =
                Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault) ? .on : .off
        case #selector(toggleTypewriterMode):
            menuItem.state =
                Preferences.isOn(Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
                ? .on : .off
        case #selector(goBack):
            return sheet.canGoBack
        case #selector(goForward):
            return sheet.canGoForward
        case #selector(setSelfDelete(_:)):
            menuItem.state = (sheet.note.flatMap { SelfDelete.period(of: $0.text) } ?? 0) == menuItem.tag ? .on : .off
            return sheet.showsNote && sheet.note != nil
        case #selector(toggleEncryption):
            let isUnlocked = sheet.note?.lock != nil
            menuItem.title = isUnlocked ? String(localized: "Remove Encryption") : String(localized: "Encrypt Note…")
            menuItem.image = NSImage(systemSymbolName: isUnlocked ? "lock.open" : "lock", accessibilityDescription: nil)
            return sheet.showsNote && sheet.note?.isLocked == false
        case #selector(changePassword):
            menuItem.isHidden = sheet.note?.lock?.hasPassword != true  // only an unlocked note with a password
            return sheet.showsNote && !menuItem.isHidden
        case #selector(openInWindow):
            return sheet.showsNote && sheet.note?.isEncrypted != true  // it stays in the sheet (ADR-0018)
        case #selector(exportNote(_:)), #selector(copyAsRichText):
            return sheet.showsNote && sheet.note?.isLocked != true
        case #selector(trashNote):
            return sheet.canTrashInView
        case #selector(archiveNote):
            // Hidden items take no key equivalent either, so ⌘E does nothing while the archive is off.
            menuItem.isHidden = !Preferences.isOn(
                Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault)
            return !menuItem.isHidden && sheet.canArchiveInView
        default: break
        }
        return true
    }
}

// MARK: UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Shown even while Leaf is in front, which the sheet never makes it.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// A click on a reminder: the sheet shows its note, the item's line chosen.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let noteID = (info["noteID"] as? String).flatMap(UUID.init(uuidString:))
        let path = info["path"] as? String
        let line = info["line"] as? String
        await sheet.openReminder(noteID: noteID, path: path, line: line)
    }
}

// MARK: The menus' images

/// The sizes of what the menus draw themselves, in points.
private enum MenuImage {
    /// The nut's canvas, as large as a menu's symbols.
    static let nutSide: CGFloat = 16
    /// From the nut's middle to a corner.
    static let nutRadius: CGFloat = 7
    /// How far a corner of the nut is rounded.
    static let nutCorner: CGFloat = 1.8
    /// The radius of the nut's hole.
    static let nutHole: CGFloat = 2.7
    /// The nut's strokes, as thick as an SF Symbol's beside it.
    static let nutStroke: CGFloat = 1.2
    /// A symbol in the status menu.
    static let symbolSize: CGFloat = 13
    /// The box each of the status menu's symbols is centred in, so every title starts at the same place.
    static let symbolBox = NSSize(width: 20, height: 16)
    /// The box from the title's baseline.
    static let symbolDrop: CGFloat = -3
}

// MARK: Settings' icon

extension NSImage {
    /// Settings' icon: a hex nut, a regular hexagon with rounded corners round a circle, in strokes as thick as an SF
    /// Symbol's at the menu's size, a plainer mark than the gear (the owner's choice, 2026-10-14). A template, so menus
    /// tint it. Not private: `AppDelegate`, in this file, uses it.
    fileprivate static let settingsNut: NSImage = {
        let image = NSImage(size: NSSize(width: MenuImage.nutSide, height: MenuImage.nutSide), flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // A corner at the top and at the bottom, the flat sides upright.
            let corners = (0..<6).map { index in
                let angle = CGFloat(index) * .pi / 3 + .pi / 2
                return NSPoint(
                    x: center.x + MenuImage.nutRadius * cos(angle), y: center.y + MenuImage.nutRadius * sin(angle))
            }
            let nut = NSBezierPath()
            nut.move(to: NSPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2))
            for index in 1...6 {
                nut.appendArc(from: corners[index % 6], to: corners[(index + 1) % 6], radius: MenuImage.nutCorner)
            }
            nut.close()
            nut.append(
                NSBezierPath(
                    ovalIn: NSRect(origin: center, size: .zero).insetBy(dx: -MenuImage.nutHole, dy: -MenuImage.nutHole))
            )
            nut.lineWidth = MenuImage.nutStroke
            NSColor.black.setStroke()
            nut.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

// MARK: Symbols in the status menu

extension NSMenuItem {
    /// Puts the item's image before its title as text: the status menu does not draw item images. Not
    /// private: `AppDelegate`, in this file, calls it.
    fileprivate func showImageInTitle() {
        guard let image else { return }
        let symbol = image.withSymbolConfiguration(.init(pointSize: MenuImage.symbolSize, weight: .regular)) ?? image
        let box = MenuImage.symbolBox
        let boxed = NSImage(size: box, flipped: false) { _ in
            let size = symbol.size
            symbol.draw(
                in: NSRect(
                    x: (box.width - size.width) / 2, y: (box.height - size.height) / 2, width: size.width,
                    height: size.height))
            return true
        }
        boxed.isTemplate = true
        let attachment = NSTextAttachment()
        attachment.image = boxed
        attachment.bounds = NSRect(x: 0, y: MenuImage.symbolDrop, width: box.width, height: box.height)
        let text = NSMutableAttributedString(attachment: attachment)
        text.append(NSAttributedString(string: "  " + title, attributes: [.font: NSFont.menuFont(ofSize: 0)]))
        attributedTitle = text
    }
}
