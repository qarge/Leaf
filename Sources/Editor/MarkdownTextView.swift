// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The text view of `MarkdownEditor`. Key commands, clicks and menu actions are forwarded to the editor.
///
/// Menu actions reach it through the responder chain, so an app only needs menu items with these selectors:
/// `toggleBold(_:)`, `toggleItalic(_:)`, `toggleStrikethrough(_:)`, `toggleHighlight(_:)`, `insertMarkdownLink(_:)`,
/// `performTableAction(_:)` and `toggleMarkdownSource(_:)`.
public final class MarkdownTextView: NSTextView {
    /// The app's Format menu, in its language, offered at the top of every note's right-click menu so formatting
    /// never needs its shortcuts.
    public static var formatMenu: NSMenuItem?

    /// The editor this view belongs to, which carries out its keys and commands.
    weak var editor: MarkdownEditor?
    /// What Esc does (`MarkdownEditor.onCancel`).
    var onCancel: (() -> Void)?
    /// The table commands, offered at the top of the right-click menu inside a table: items calling
    /// `performTableAction(_:)`, each tagged with its place in `TableAction.all`. The app sets it, in its language.
    public var tableMenu: NSMenuItem?
    /// Remind Me, offered at the top of the right-click menu on an unticked checklist item: items calling
    /// `performReminder(_:)`, tagged with a `ReminderPreset`'s raw value, or -1 to take the reminder away. The app sets
    /// it, in its language.
    public var reminderMenu: NSMenuItem?
    /// Where a drag that began in a table selects from, while the button is down; nil once another text is loaded.
    var dragAnchor: Int?

    /// How often such a drag scrolls on while the pointer is held past the edge.
    private static let autoscrollPeriod: TimeInterval = 0.05

    // MARK: Scrolling

    /// Every scroll to the caret comes through here, AppKit's own after each key too. Laid out first: until the edited
    /// line is, TextKit measures the text without it, the view shrinks and jumps up, and a new last line stays under
    /// the edge.
    public override func scrollRangeToVisible(_ range: NSRange) {
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        super.scrollRangeToVisible(range)
    }

    // MARK: Keys

    public override func doCommand(by selector: Selector) {
        // While emoji suggestions are shown, arrows, Return, Tab and Esc belong to them.
        if editor?.handleCompletionCommand(selector) == true { return }
        super.doCommand(by: selector)
    }

    public override func insertText(_ string: Any, replacementRange: NSRange) {
        super.insertText(string, replacementRange: replacementRange)
        let typed = (string as? String) ?? (string as? NSAttributedString)?.string
        if typed == ":" { editor?.replaceCompletedShortcode() }
        editor?.suggestCompletion()
    }

    public override func deleteBackward(_ sender: Any?) {
        super.deleteBackward(sender)
        editor?.suggestCompletion()
    }

    public override func insertNewline(_ sender: Any?) {
        // ⇧Return has no binding of its own, so it comes here too: the key press tells them apart.
        let event = NSApp.currentEvent
        let isShiftDown = event?.type == .keyDown && event?.modifierFlags.contains(.shift) == true
        if editor?.handleNewline(splitsTable: isShiftDown) != true { super.insertNewline(sender) }
    }

    public override func insertTab(_ sender: Any?) {
        if editor?.handleTab(outdents: false) != true { super.insertTab(sender) }
    }

    public override func insertBacktab(_ sender: Any?) {
        if editor?.handleTab(outdents: true) != true { super.insertBacktab(sender) }
    }

    /// ⌘⌫ clears the line up to the caret, or takes the line break before it (`EditCommands.deleteToLineStart`).
    public override func deleteToBeginningOfLine(_ sender: Any?) {
        if editor?.handleDeleteToLineStart() != true { super.deleteToBeginningOfLine(sender) }
    }

    public override func cancelOperation(_ sender: Any?) {
        if let onCancel { onCancel() } else { super.cancelOperation(sender) }
    }

    // MARK: Copying

    /// ⌘C, ⌘X and a drag of text all write through here; the copy says it came from Leaf. AppKit declares every type
    /// it is given at once, Leaf's marks first, then writes each through `writeSelection(to:type:)`.
    public override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        super.writeSelection(to: pboard, types: copyMarks.map(\.type) + types)
    }

    /// A mark gets its value; the selection's own types are AppKit's.
    public override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if let mark = copyMarks.first(where: { $0.type == type }) { return pboard.setString(mark.value, forType: type) }
        return super.writeSelection(to: pboard, type: type)
    }

    private var copyMarks: [(type: NSPasteboard.PasteboardType, value: String)] {
        NSPasteboard.copyMarks(isConcealed: editor?.holdsEncryptedNote == true)
    }

    // MARK: Pasting and dropping pictures

    /// Both ⌘V and a drop come through here. A picture is saved next to the notes and written as Markdown;
    /// anything else is pasted as usual.
    public override func readSelection(from pasteboard: NSPasteboard) -> Bool {
        if editor?.insertPicture(from: pasteboard) == true { return true }
        return super.readSelection(from: pasteboard)
    }

    /// Plain text views do not take pictures or files on their own.
    public override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        super.acceptableDragTypes + [.png, .tiff, .fileURL]
    }

    public override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [.png, .tiff, .fileURL] + super.readablePasteboardTypes
    }

    // MARK: Pointer

    /// Panels float over the text: the outline, the find bar, suggestions. AppKit keeps sending the text view
    /// mouse-moved events and cursor updates for the area they cover, and the I-beam it sets there fights the
    /// arrow the panel sets, so the pointer flickers between the two. Outside its own area the text view leaves
    /// the pointer to whatever is on top.
    public override func cursorUpdate(with event: NSEvent) {
        guard pointerIsOnText(event) else { return }
        if showsResizeCursor(event) { return }
        super.cursorUpdate(with: event)
    }

    public override func mouseMoved(with event: NSEvent) {
        let isOnText = pointerIsOnText(event)
        editor?.pointerMoved(to: isOnText ? convert(event.locationInWindow, from: nil) : nil)
        guard isOnText else { return }
        if showsResizeCursor(event) { return }
        super.mouseMoved(with: event)
    }

    public override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        editor?.pointerMoved(to: nil)
    }

    /// Over the corner that resizes a picture, the pointer says it resizes.
    private func showsResizeCursor(_ event: NSEvent) -> Bool {
        guard isEditable, editor?.isOnPictureCorner(convert(event.locationInWindow, from: nil)) == true else {
            return false
        }
        NSCursor.frameResize(position: .bottomRight, directions: .all).set()
        return true
    }

    private func pointerIsOnText(_ event: NSEvent) -> Bool {
        guard let root = window?.contentView else { return true }
        guard let hit = root.hitTest(root.convert(event.locationInWindow, from: nil)) else { return true }
        // The table's button lies inside the text view but is not text: over it, the I-beam the text view set fought
        // the button's arrow, and the pointer flickered between them (the owner's report, 2026-10-06).
        if let button = editor?.tableButton, hit === button || hit.isDescendant(of: button) { return false }
        return hit === self || hit.isDescendant(of: self)
    }

    // MARK: Menu actions

    /// Format → Bold.
    @objc public func toggleBold(_ sender: Any?) { editor?.toggleWrap("**") }
    /// Format → Italic.
    @objc public func toggleItalic(_ sender: Any?) { editor?.toggleWrap("*") }
    /// Format → Strikethrough.
    @objc public func toggleStrikethrough(_ sender: Any?) { editor?.toggleWrap("~~") }
    /// Format → Highlight.
    @objc public func toggleHighlight(_ sender: Any?) { editor?.toggleWrap("==") }
    /// Format → Add Link.
    @objc public func insertMarkdownLink(_ sender: Any?) { editor?.insertLink() }
    /// An empty table at the caret.
    @objc public func insertMarkdownTable(_ sender: Any?) { editor?.insertTable() }

    /// A table command from a menu: the item's tag is the action's place in `TableAction.all`.
    @objc public func performTableAction(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag, TableAction.all.indices.contains(tag) else { return }
        editor?.perform(TableAction.all[tag])
    }

    /// Remind Me from a menu: the item's tag is a `ReminderPreset`'s raw value, or -1 to take the reminder away.
    @objc public func performReminder(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag else { return }
        editor?.remind(tag < 0 ? nil : ReminderPreset(rawValue: tag))
    }

    /// Shows the plain Markdown, or the live preview again.
    @objc public func toggleMarkdownSource(_ sender: Any?) {
        editor?.showsMarkdownSource.toggle()
    }

    /// Opens the system Emoji & Symbols viewer for this text view. The viewer inserts into the active app, so the
    /// app is activated first.
    @objc public func showEmojiPicker(_ sender: Any?) {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
        NSApp.orderFrontCharacterPalette(sender)
    }

    /// Edit → Copy Code Block: the code block the caret is in, as its drawn button copies it (audit A11Y-5).
    @objc public func copyCodeBlock(_ sender: Any?) {
        if editor?.copyCodeBlockAtCaret() != true { NSSound.beep() }
    }

    /// VoiceOver offers "Copy Code Block" among the text's actions while the caret is in one: the drawn button is
    /// not an element it can reach (audit A11Y-5).
    public override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        var actions = super.accessibilityCustomActions() ?? []
        if let editor, editor.codeBlockAtCaret != nil {
            actions.append(
                NSAccessibilityCustomAction(name: editor.copyCodeBlockLabel) { [weak self] in
                    self?.editor?.copyCodeBlockAtCaret() ?? false
                })
        }
        return actions
    }

    public override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(copyCodeBlock(_:)):
            return editor?.codeBlockAtCaret != nil
        case #selector(toggleBold(_:)), #selector(toggleItalic(_:)), #selector(toggleStrikethrough(_:)),
            #selector(toggleHighlight(_:)), #selector(insertMarkdownLink(_:)), #selector(insertMarkdownTable(_:)),
            #selector(showEmojiPicker(_:)):
            return isEditable
        case #selector(performTableAction(_:)):
            guard isEditable, let tag = (item as? NSMenuItem)?.tag, TableAction.all.indices.contains(tag),
                let table = editor?.tableAtCaret
            else { return false }
            let action = TableAction.all[tag]
            if case .align(let alignment) = action {
                let current = table.alignment == .left ? .none : table.alignment
                (item as? NSMenuItem)?.state = current == alignment ? .on : .off
            }
            return table.available.contains(action)
        case #selector(performReminder(_:)):
            guard isEditable, let menuItem = item as? NSMenuItem, let hasReminder = editor?.hasReminderAtCaret else {
                return false
            }
            guard menuItem.tag >= 0 else { return hasReminder }
            let applies = ReminderPreset(rawValue: menuItem.tag)?.time(from: Date()) != nil
            menuItem.isHidden = !applies  // This Evening, from 18:00 on
            return applies
        case #selector(toggleMarkdownSource(_:)):
            (item as? NSMenuItem)?.state = editor?.showsMarkdownSource == true ? .on : .off
            return true
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    // MARK: Mouse and appearance

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let editor, editor.beginPictureResize(at: point) {
            // The drag is followed here until the button comes up, as AppKit's own controls do.
            while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                if next.type == .leftMouseUp { break }
                editor.resizePicture(to: convert(next.locationInWindow, from: nil))
            }
            editor.endPictureResize()
            return
        }
        if editor?.handleClick(at: point, modifiers: event.modifierFlags) == true { return }
        // A table row drawn in its grid: the caret goes into the cell under the pointer (`tableCaret(at:)`), the
        // table's sideways offset allowed for, and a drag selects from there. AppKit would pick the nearest character,
        // often across a hidden pipe in the next cell, and on a moved table select from there towards the pointer.
        if event.clickCount == 1, event.modifierFlags.intersection([.shift, .command, .option]).isEmpty,
            let caret = editor?.tableCaret(at: point)
        {
            window?.makeFirstResponder(self)
            dragAnchor = caret
            setSelectedRange(NSRange(location: caret, length: 0), affinity: .downstream, stillSelecting: true)
            // Held still past the edge, the pointer sends nothing, and the text goes on scrolling under it.
            NSEvent.startPeriodicEvents(afterDelay: Self.autoscrollPeriod, withPeriod: Self.autoscrollPeriod)
            var drag: NSEvent?
            while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .periodic]),
                next.type != .leftMouseUp
            {
                if next.type == .leftMouseDragged { drag = next }
                // Once another text is loaded, the drag is over: that text does not scroll under it.
                guard dragAnchor != nil, let drag, autoscroll(with: drag) || next === drag else { continue }
                dragSelection(to: convert(drag.locationInWindow, from: nil))
            }
            NSEvent.stopPeriodicEvents()
            dragAnchor = nil
            setSelectedRange(selectedRange())  // the button is up
            return
        }
        super.mouseDown(with: event)
    }

    /// Selects from `dragAnchor` to the text drawn at `point` while the button is down. As in AppKit's own drag, the
    /// lines selected show their Markdown only once it is up, so the text stays put under the pointer.
    func dragSelection(to point: NSPoint) {
        guard let anchor = dragAnchor else { return }
        let end = editor?.tableCaret(at: point) ?? characterIndexForInsertion(at: point)
        setSelectedRange(
            NSRange(location: min(anchor, end), length: abs(end - anchor)), affinity: .downstream, stillSelecting: true)
    }

    /// The right-click menu starts with Format, with the table's commands before it inside a table, and Remind Me on a
    /// checklist item.
    public override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = super.menu(for: event) else { return nil }
        guard isEditable else { return menu }
        var top: [NSMenuItem] = []
        if let tableMenu, editor?.tableAtCaret != nil, let item = tableMenu.copy() as? NSMenuItem { top.append(item) }
        if let reminderMenu, editor?.hasReminderAtCaret != nil, let item = reminderMenu.copy() as? NSMenuItem {
            top.append(item)
        }
        if let item = Self.formatMenu?.copy() as? NSMenuItem { top.append(item) }
        guard !top.isEmpty else { return menu }
        top.append(.separator())
        for (index, item) in top.enumerated() { menu.insertItem(item, at: index) }
        return menu
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        editor?.appearanceDidChange()
    }
}
