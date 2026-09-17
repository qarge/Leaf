// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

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

    public override func insertNewline(_ sender: Any?) {
        if editor?.handleNewline() != true { super.insertNewline(sender) }
    }

    public override func insertTab(_ sender: Any?) {
        if editor?.handleTab(outdent: false) != true { super.insertTab(sender) }
    }

    public override func insertBacktab(_ sender: Any?) {
        if editor?.handleTab(outdent: true) != true { super.insertBacktab(sender) }
    }

    public override func cancelOperation(_ sender: Any?) {
        if let onCancel { onCancel() } else { super.cancelOperation(sender) }
    }

    // MARK: Menu actions

    @objc public func toggleBold(_ sender: Any?) { editor?.toggleWrap("**") }
    @objc public func toggleItalic(_ sender: Any?) { editor?.toggleWrap("*") }
    @objc public func toggleStrikethrough(_ sender: Any?) { editor?.toggleWrap("~~") }
    @objc public func toggleHighlight(_ sender: Any?) { editor?.toggleWrap("==") }
    @objc public func insertMarkdownLink(_ sender: Any?) { editor?.insertLink() }

    @objc public func toggleMarkdownSource(_ sender: Any?) {
        editor?.showsMarkdownSource.toggle()
    }

    public override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(toggleBold(_:)), #selector(toggleItalic(_:)), #selector(toggleStrikethrough(_:)),
            #selector(toggleHighlight(_:)), #selector(insertMarkdownLink(_:)):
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
