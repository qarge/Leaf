// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The text view of `MarkdownEditor`. Key commands, clicks and menu actions are forwarded to the editor.
///
/// Menu actions reach it through the responder chain, so an app only needs menu items with these selectors:
/// `toggleBold(_:)`, `toggleItalic(_:)`, `toggleStrikethrough(_:)`, `toggleHighlight(_:)`, `insertMarkdownLink(_:)`
/// and `toggleMarkdownSource(_:)`.
public final class MarkdownTextView: NSTextView {
    weak var editor: MarkdownEditor?
    var onCancel: (() -> Void)?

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
    }

    public override func insertNewline(_ sender: Any?) {
        if editor?.handleNewline() != true { super.insertNewline(sender) }
    }

    public override func insertTab(_ sender: Any?) {
        if editor?.handleTab(outdent: false) != true { super.insertTab(sender) }
    }

    public override func insertBacktab(_ sender: Any?) {
        if editor?.handleTab(outdent: true) != true { super.insertBacktab(sender) }
    }

    /// ⌘⌫ clears the line; pressing it again on an already empty line removes the line break itself, so holding the
    /// shortcut keeps deleting upwards.
    public override func deleteToBeginningOfLine(_ sender: Any?) {
        let selection = selectedRange()
        // Reads one character of the storage; `string` would copy the whole text.
        if selection.length == 0, selection.location > 0,
            "\n\r\u{2029}".utf16.contains(textStorage!.mutableString.character(at: selection.location - 1))
        {
            return deleteBackward(sender)
        }
        super.deleteToBeginningOfLine(sender)
    }

    public override func cancelOperation(_ sender: Any?) {
        if let onCancel { onCancel() } else { super.cancelOperation(sender) }
    }

    // MARK: Pasting and dropping images

    /// Both ⌘V and a drop come through here. An image is saved next to the notes and written as Markdown;
    /// anything else is pasted as usual.
    public override func readSelection(from pasteboard: NSPasteboard) -> Bool {
        if editor?.insertImage(from: pasteboard) == true { return true }
        return super.readSelection(from: pasteboard)
    }

    /// Plain text views do not take images or files on their own.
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
        super.cursorUpdate(with: event)
    }

    public override func mouseMoved(with event: NSEvent) {
        guard pointerIsOnText(event) else { return }
        super.mouseMoved(with: event)
    }

    private func pointerIsOnText(_ event: NSEvent) -> Bool {
        guard let root = window?.contentView else { return true }
        guard let hit = root.hitTest(root.convert(event.locationInWindow, from: nil)) else { return true }
        return hit === self || hit.isDescendant(of: self)
    }

    // MARK: Menu actions

    @objc public func toggleBold(_ sender: Any?) { editor?.toggleWrap("**") }
    @objc public func toggleItalic(_ sender: Any?) { editor?.toggleWrap("*") }
    @objc public func toggleStrikethrough(_ sender: Any?) { editor?.toggleWrap("~~") }
    @objc public func toggleHighlight(_ sender: Any?) { editor?.toggleWrap("==") }
    @objc public func insertMarkdownLink(_ sender: Any?) { editor?.insertLink() }
    @objc public func insertMarkdownTable(_ sender: Any?) { editor?.insertTable() }

    @objc public func toggleMarkdownSource(_ sender: Any?) {
        editor?.showsMarkdownSource.toggle()
    }

    /// Opens the system Emoji & Symbols viewer for this text view. The viewer inserts into the active app, so the
    /// app is activated for the moment; the sheet hides the app again when it closes.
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
        if editor?.handleClick(at: point, modifiers: event.modifierFlags) == true { return }
        super.mouseDown(with: event)
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        editor?.appearanceDidChange()
    }
}
