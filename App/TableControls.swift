// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import MarkdownEngine
import SwiftUI

/// The round button at the top right corner of the table the caret is in, and the menu it opens (the owner's choice,
/// 2026-10-06): rows and columns added and removed, a column lined up, the table deleted. The editor lays the button at
/// the table; the menu is drawn over the editor, in the window's content, and closes like the sheet's other menus: on a
/// choice, a click elsewhere, a scroll, Esc or a move of the caret. Format → Table and the right-click menu inside a
/// table hold the same commands.
final class TableControls {
    /// Every command with its name and symbol, in the order of the menus: the order of `TableAction.all`.
    static let commands: [(action: TableAction, title: LocalizedStringResource, systemImage: String)] = [
        (.rowAbove, "Add Row Above", "rectangle.tophalf.inset.filled"),
        (.rowBelow, "Add Row Below", "rectangle.bottomhalf.inset.filled"),
        (.columnBefore, "Add Column Before", "rectangle.lefthalf.inset.filled"),
        (.columnAfter, "Add Column After", "rectangle.righthalf.inset.filled"),
        (.align(.none), "Align Left", "text.alignleft"),
        (.align(.center), "Center", "text.aligncenter"),
        (.align(.right), "Align Right", "text.alignright"),
        (.deleteRow, "Delete Row", "minus.rectangle"),
        (.deleteColumn, "Delete Column", "minus.rectangle.portrait"),
        (.deleteTable, "Delete Table", "trash"),
    ]

    private let editor: MarkdownEditor
    private weak var container: NSView?
    private let model = TableControlsModel()
    private lazy var button = ArrowCursorHostingView(rootView: AnyView(TableButton(model: model)))
    private var menu: HostedMenu?
    private let events = MenuEvents()
    private let buttonAnchor = ViewAnchor()
    private let menuAnchor = ViewAnchor()
    private var selectionObserver: Any?

    /// `container` is the view the menu is drawn in: the window's content, over the editor.
    init(editor: MarkdownEditor, container: NSView) {
        self.editor = editor
        self.container = container
        model.onToggle = { [weak self] in self?.toggle() }
        buttonAnchor.view = button
        editor.tableButton = button
        editor.textView.tableMenu = Self.menuItem()
        selectionObserver = NotificationCenter.default.addObserver(
            forName: NSTextView.didChangeSelectionNotification, object: editor.textView, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.dismiss() } }
    }

    isolated deinit {
        if let selectionObserver { NotificationCenter.default.removeObserver(selectionObserver) }
        events.stop()
    }

    /// Format → Table, and the same commands at the top of the right-click menu inside a table. The text view answers
    /// them through the responder chain; each item's tag is its action's place in `TableAction.all`.
    static func menuItem() -> NSMenuItem {
        let menu = NSMenu(title: String(localized: "Table"))
        for command in commands {
            if case .align(.none) = command.action { menu.addItem(.separator()) }
            if case .deleteRow = command.action { menu.addItem(.separator()) }
            let item = menu.addItem(
                withTitle: String(localized: command.title),
                action: #selector(MarkdownTextView.performTableAction(_:)), keyEquivalent: "")
            item.tag = TableAction.all.firstIndex(of: command.action) ?? -1
            item.image = NSImage(systemSymbolName: command.systemImage, accessibilityDescription: nil)
        }
        let item = NSMenuItem(title: String(localized: "Table"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "tablecells", accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    /// Closes the menu; nothing when it is closed.
    func dismiss() {
        guard model.isOpen else { return }
        events.stop()
        menu?.hide()
        menu = nil
        model.isOpen = false
    }

    private func toggle() {
        model.isOpen ? dismiss() : open()
    }

    private func open() {
        guard let container, let table = editor.tableAtCaret, button.superview != nil else { return }
        let menu = HostedMenu(
            TableMenu(table: table, maxHeight: container.bounds.height - 2 * Look.Space.m) { [weak self] action in
                // After the click is over: the menu's own view goes with it.
                DispatchQueue.main.async {
                    self?.dismiss()
                    self?.editor.perform(action)
                }
            }
            .padding(HostedMenu.shadowRoom))
        menu.view.frame = frame(
            for: menu.view.fittingSize, under: button.convert(button.bounds, to: container), in: container)
        menu.show(in: container)
        self.menu = menu
        menuAnchor.view = menu.view
        model.isOpen = true
        events.start(handlesEscape: true) { [weak self] event in
            guard let self else { return true }
            return MenuEvents.decide(event, inside: [menuAnchor, buttonAnchor]) { self.dismiss() }
        }
    }

    /// Under the button, from its nearer edge (DS-3.5); above it when there is no room below; beside it, on its left,
    /// when there is room neither below nor above. Always inside the container.
    private func frame(for size: CGSize, under button: CGRect, in container: NSView) -> CGRect {
        let room = HostedMenu.shadowRoom
        let gap = Look.Space.s
        let edge = Look.Space.m
        let bounds = container.bounds
        let menu = CGSize(width: size.width - 2 * room, height: size.height - 2 * room)
        // From the top, whichever way the container counts.
        let buttonTop = container.isFlipped ? button.minY : bounds.height - button.maxY
        let buttonBottom = buttonTop + button.height
        var top = buttonBottom + gap
        var left = DropdownMenus.x(under: button, width: menu.width, room: bounds.width)
        if top + menu.height > bounds.height - edge {
            if buttonTop - gap - menu.height >= edge {
                top = buttonTop - gap - menu.height
            } else {
                top = min(max(edge, buttonTop), bounds.height - edge - menu.height)
                left = min(max(edge, button.minX - gap - menu.width), bounds.width - edge - menu.width)
            }
        }
        let y = container.isFlipped ? top - room : bounds.height - top - menu.height - room
        return CGRect(x: left - room, y: y, width: size.width, height: size.height)
    }
}

/// The table's round button, pressed in while its menu is open.
private struct TableButton: View {
    let model: TableControlsModel

    var body: some View {
        SoftIconButton(
            systemImage: "ellipsis", label: "Table", size: Look.IconButtonSize.small, staysPressed: model.isOpen,
            action: model.onToggle
        )
        .padding(Look.Space.xs)
        .accessibilityIdentifier("tableButton")
    }
}

/// The table's commands: how the caret's column is lined up, then rows and columns to add, then what to delete.
/// Commands that cannot apply where the caret is are dimmed.
private struct TableMenu: View {
    let table: MarkdownEditor.TableAtCaret
    /// The most the menu can take in the sheet, in points.
    let maxHeight: CGFloat
    let onChoose: (TableAction) -> Void
    /// The caret's column's alignment; a choice lines the column up. Left is the delimiter row's plain `---`: lined up
    /// left, as a column with no colon already is.
    @State private var alignment: TableAlignment

    init(table: MarkdownEditor.TableAtCaret, maxHeight: CGFloat, onChoose: @escaping (TableAction) -> Void) {
        self.table = table
        self.maxHeight = maxHeight
        self.onChoose = onChoose
        _alignment = State(initialValue: table.alignment == .left ? .none : table.alignment)
    }

    var body: some View {
        // Its header says which row and column the commands act on: the caret's cell.
        MenuPanel(
            title: Text(
                table.row == 0
                    ? "Header · Column \(table.column + 1)" : "Row \(table.row) · Column \(table.column + 1)"),
            maxHeight: maxHeight
        ) {
            HStack(spacing: Look.Space.m) {
                Text("Align").font(.leafBody).foregroundStyle(Look.muted)
                Spacer(minLength: Look.Space.xl)
                SoftSegments(selection: $alignment, segments: alignments)
            }
            .padding(.horizontal, Look.Space.l)
            .padding(.vertical, Look.Space.xs)
            ActionMenu(items: items, onDismiss: {})
        }
        .accessibilityIdentifier("tableMenu")
        .onChange(of: alignment) { _, chosen in onChoose(.align(chosen)) }
    }

    private var alignments: [SoftSegments<TableAlignment>.Segment] {
        TableControls.commands.compactMap { command in
            guard case .align(let alignment) = command.action else { return nil }
            return .init(value: alignment, systemImage: command.systemImage, label: Text(command.title))
        }
    }

    private var items: [ActionMenu.Item] {
        TableControls.commands.compactMap { command in
            if case .align = command.action { return nil }
            return ActionMenu.Item(
                title: Text(command.title), systemImage: command.systemImage,
                isDestructive: command.action == .deleteTable, startsGroup: command.action == .deleteRow,
                isDisabled: !table.available.contains(command.action)
            ) { onChoose(command.action) }
        }
    }
}
