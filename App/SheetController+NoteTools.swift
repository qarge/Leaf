// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// The tools over a note: the outline and its length, the More menu and find in the note.
extension SheetController {
    /// How long typing pauses before the words are counted.
    private static let statsPause = Duration.milliseconds(400)

    // MARK: Outline and length

    /// Shows the note's headings under the outline button (⇧⌘O), or closes them.
    func toggleOutline() {
        guard !noteInfo.isOutlineOpen else { return closeOutline() }
        showMode(.editor)
        noteInfo.headings = editor.headings
        noteInfo.isOutlineOpen = true
        // It hangs under the strip at the right (DS-3.5).
        let view = outline.view
        noteInfo.outlineRoom = roomUnderStrip
        let size = view.fittingSize
        view.frame = NSRect(
            x: container.bounds.width - size.width - Look.Space.m,
            y: container.bounds.height - Look.toolbarHeight - size.height - Look.Space.xs,
            width: size.width, height: size.height)
        view.autoresizingMask = [.minXMargin, .minYMargin]
        outline.show(in: container)
        // A click anywhere else closes it; the click still goes where it was aimed.
        outlineEvents.start { [weak self] event in
            guard let self, event.type == .leftMouseDown, event.windowNumber == panel.windowNumber else { return true }
            let isInOutline = view.bounds.contains(view.convert(event.locationInWindow, from: nil))
            if !isInOutline, !isOutlineButton(at: event.locationInWindow) { closeOutline() }
            return true
        }
    }

    /// Closes the outline; nothing when it is closed.
    func closeOutline() {
        guard noteInfo.isOutlineOpen else { return }
        noteInfo.isOutlineOpen = false
        outline.hide()
        outlineEvents.stop()
    }

    /// The outline button toggles by itself, so its own click must not close the panel first.
    private func isOutlineButton(at location: NSPoint) -> Bool {
        guard let button = toolbarModel.outlineAnchor.view else { return false }
        return button.bounds.contains(button.convert(location, from: nil))
    }

    /// Puts the caret at a heading, scrolled to the top, and closes the outline.
    func jump(to heading: Heading) {
        noteInfo.jumps += 1
        closeOutline()
        editor.selectAtTop(NSRange(location: heading.location, length: 0))
        panel.makeFirstResponder(editor.textView)
    }

    /// Counts words a moment after typing stops, off the main thread.
    func scheduleStats(after delay: Duration = statsPause) {
        statsTask?.cancel()
        statsTask = Task { [weak self] in
            try? await Task.sleep(for: delay)  // cancelled, it is checked below
            // The text is copied once typing pauses, not on every keystroke (audit CP-16).
            guard !Task.isCancelled, let text = self?.editor.text else { return }
            let stats = await Self.stats(of: text)
            guard !Task.isCancelled else { return }
            self?.noteInfo.stats = stats
        }
    }

    /// A note's words, characters and reading time, counted off the main thread (CV-7.2).
    @concurrent nonisolated private static func stats(of text: String) async -> TextStats { TextStats(text) }

    /// The most a menu hanging under the strip can take, in points (DS-3.5).
    private var roomUnderStrip: CGFloat {
        container.bounds.height - Look.toolbarHeight - Look.Space.xs - Look.Space.m
    }

    // MARK: The More menu

    /// The More button: the note's commands, each with its name, for whoever does not know their shortcuts.
    func toggleMoreMenu() {
        toolbarModel.isMoreOpen ? closeMoreMenu() : openMoreMenu()
    }

    private func openMoreMenu() {
        guard let button = toolbarModel.moreAnchor.view, button.window === panel else { return }
        closeOutline()
        let room = HostedMenu.shadowRoom
        let menu = HostedMenu(
            MenuPanel(maxHeight: roomUnderStrip) {
                ActionMenu(items: moreMenuItems()) { [weak self] in
                    // After the click is over: the menu's own view goes with it.
                    DispatchQueue.main.async { self?.closeMoreMenu() }
                }
            }
            .padding(room)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: { [weak self] in
                self?.fitMoreMenu(to: $0)
            })
        let view = menu.view
        // It hangs under the strip at the right, like the outline (DS-3.5); the view is larger by its shadow's room.
        let size = view.fittingSize
        let x = max(Look.Space.m - room, container.bounds.width - Look.Space.m + room - size.width)
        let top = container.bounds.height - Look.toolbarHeight - Look.Space.xs
        view.frame = NSRect(x: x, y: top + room - size.height, width: size.width, height: size.height)
        view.autoresizingMask = [.minXMargin, .minYMargin]
        moreMenu = menu
        moreMenuAnchor.view = view
        menu.show(in: container)
        toolbarModel.isMoreOpen = true
        moreMenuEvents.start(handlesEscape: true) { [weak self] event in
            guard let self else { return true }
            return MenuEvents.decide(event, inside: [moreMenuAnchor, toolbarModel.moreAnchor]) {
                self.closeMoreMenu()
            }
        }
    }

    /// Keeps the More menu's view as large as its menu as choices unfold, its top right corner where it was.
    private func fitMoreMenu(to size: CGSize) {
        guard let view = moreMenu?.view, view.frame.size != size else { return }
        view.frame = NSRect(
            x: view.frame.maxX - size.width, y: view.frame.maxY - size.height, width: size.width, height: size.height)
    }

    /// Closes the More menu; nothing when it is closed.
    func closeMoreMenu() {
        guard toolbarModel.isMoreOpen else { return }
        moreMenuEvents.stop()
        moreMenu?.hide()
        moreMenu = nil
        toolbarModel.isMoreOpen = false
    }

    /// What the note's menus hold, in words: into the archive or out of it (while it is on), its own window, a
    /// formatted copy, export, encryption and its password, Delete When Unused, the ways of showing it, and the trash.
    private func moreMenuItems() -> [ActionMenu.Item] {
        var items: [ActionMenu.Item] = []
        if Preferences.isOn(Preferences.archiveEnabled, byDefault: Preferences.isArchiveEnabledByDefault) {
            items.append(
                isNoteArchived
                    ? .init(title: "Unarchive", systemImage: "arrow.uturn.backward") { [weak self] in
                        guard let url = self?.note?.url else { return }
                        Task { await self?.unarchive(url) }
                    }
                    : .init(title: "note-menu.archive", systemImage: "archivebox") { [weak self] in
                        Task { await self?.archiveNote() }
                    })
        }
        let isFocusOn = Preferences.isOn(Preferences.focusMode, byDefault: Preferences.isFocusModeOnByDefault)
        let isTypewriterOn = Preferences.isOn(
            Preferences.typewriterMode, byDefault: Preferences.isTypewriterModeOnByDefault)
        // An encrypted note never goes to its own window; a locked one has no text to copy, export or decrypt.
        let isEncrypted = note?.isEncrypted == true
        if !isEncrypted {
            items.append(
                .init(title: "Sticky Note", systemImage: "note.text") { [weak self] in
                    Task { await self?.openCurrentNoteInWindow() }
                })
        }
        if note?.isLocked != true {
            items += [
                .init(title: "Copy with Formatting", systemImage: "doc.richtext") { [weak self] in
                    self?.copyAsRichText()
                },
                .init(title: "Export…", systemImage: "square.and.arrow.up") { [weak self] in
                    DispatchQueue.main.async { self?.exportNote(as: nil) }  // the save panel once the menu is gone
                },
                isEncrypted
                    ? .init(title: "Remove Encryption", systemImage: "lock.open") { [weak self] in
                        Task { await self?.removeEncryption() }
                    }
                    : .init(title: "Encrypt…", systemImage: "lock") { [weak self] in
                        Task { await self?.encryptNote() }
                    },
            ]
            if note?.lock?.hasPassword == true {
                items.append(
                    .init(title: "Change Password…", systemImage: "key") { [weak self] in
                        DispatchQueue.main.async { self?.openChangePasswordCard() }  // the card once the menu is gone
                    })
            }
        }
        items += [
            .deleteWhenUnused(
                days: note.flatMap { SelfDelete.period(of: $0.text) },
                deletes: note.flatMap { SelfDelete.date(of: $0.text) }
            ) { [weak self] days in
                guard let url = self?.note?.url else { return }
                Task { await self?.setSelfDelete(of: url, after: days) }
            },
            .init(
                title: "Markdown Source", systemImage: "chevron.left.forwardslash.chevron.right", startsGroup: true,
                isChecked: editor.showsMarkdownSource
            ) { [weak self] in self?.editor.showsMarkdownSource.toggle() },
            // Settings, like View → Focus Mode: Settings show them too, and they last.
            .init(title: "Focus Mode", systemImage: "scope", isChecked: isFocusOn) {
                Preferences.store.set(!isFocusOn, forKey: Preferences.focusMode)
            },
            .init(
                title: "Typewriter Mode", systemImage: "text.line.first.and.arrowtriangle.forward",
                isChecked: isTypewriterOn
            ) {
                Preferences.store.set(!isTypewriterOn, forKey: Preferences.typewriterMode)
            },
            .init(title: "Delete", systemImage: "trash", isDestructive: true, startsGroup: true) { [weak self] in
                Task { await self?.trashNote() }
            },
        ]
        return items
    }

    // MARK: Find in the note

    /// Shows the find field above the note (⌘F), or closes it if it is already showing.
    func toggleFind() {
        if mode == .gallery, isSheetShown {
            gallery.toggleSearch()
            if gallery.isSearching { focusGallerySearch() }
            return
        }
        guard !find.isVisible else { return closeFind() }
        showMode(.editor)
        find.isVisible = true
        showFindBar()
        runFind(find.query)
        // The fields exist once SwiftUI has built the bar, so it takes the keyboard on the next pass.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            panel.makeFirstResponder(findBar)
            find.focusRequest += 1
        }
    }

    /// Puts the find bar under the toolbar, on the right. Constraints let it grow with the replace row.
    private func showFindBar() {
        guard findBar.superview == nil else { return }
        findBar.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(findBar)
        NSLayoutConstraint.activate([
            findBar.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Look.Space.m),
            findBar.topAnchor.constraint(equalTo: container.topAnchor, constant: Look.toolbarHeight + Look.Space.xs),
        ])
    }

    /// Moves to the next (`1`) or previous (`-1`) match.
    func stepFind(_ step: Int) {
        guard find.isVisible else { return toggleFind() }
        editor.goToMatch(step: step)
        find.showProgress(editor.findProgress)
    }

    /// Finds `query` in the note, and shows the count.
    func runFind(_ query: String) {
        editor.find(query, isRegularExpression: find.isRegularExpression)
        find.showPattern(isBroken: editor.isFindPatternBroken)
        find.showProgress(editor.findProgress)
    }

    /// Closes the find bar; `returnsFocus` false leaves the keyboard alone.
    func closeFind(returnsFocus: Bool = true) {
        guard find.isVisible else { return }
        find.isVisible = false
        findBar.removeFromSuperview()
        editor.clearFind()
        if returnsFocus { panel.makeFirstResponder(editor.textView) }
    }
}
