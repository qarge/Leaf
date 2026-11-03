// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import MarkdownEngine
import SwiftUI

/// The round button at the top right corner of the table the caret is in, and the menu it opens (the owner's choice
/// of 2026-10-06): rows and columns added and removed, a column lined up, the table deleted. The editor lays the
/// button at the table; the menu is drawn over the editor, in the window's content, and closes like the sheet's other
/// menus: on a choice, a click elsewhere, a scroll, Esc or a move of the caret. Format → Table and the right-click
/// menu inside a table hold the same commands.
@MainActor
final class TableControls {
    @Observable final class Model {
        var isOpen = false
        var toggle: () -> Void = {}
    }

    /// Every command with its name and symbol, in the order of the menus: the order of `TableAction.all`.
    static let commands: [(action: TableAction, title: LocalizedStringResource, symbol: String)] = [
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
    private let model = Model()
    private lazy var button = ArrowCursorHostingView(rootView: AnyView(TableButton(model: model)))
    private var menu: ArrowCursorHostingView?
    private let events = MenuEvents()
    private let buttonAnchor = ViewAnchor()
    private let menuAnchor = ViewAnchor()
    private var selectionObserver: Any?

    /// `container` is the view the menu is drawn in: the window's content, over the editor.
    init(editor: MarkdownEditor, container: NSView) {
        self.editor = editor
        self.container = container
        model.toggle = { [weak self] in self?.toggle() }
        buttonAnchor.view = button
        editor.tableButton = button
        editor.textView.tableMenu = Self.menuItem()
        selectionObserver = NotificationCenter.default.addObserver(
            forName: NSTextView.didChangeSelectionNotification, object: editor.textView, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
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
            item.image = NSImage(systemSymbolName: command.symbol, accessibilityDescription: nil)
        }
        let item = NSMenuItem(title: String(localized: "Table"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "tablecells", accessibilityDescription: nil)
        item.submenu = menu
        return item
    }

    private func toggle() {
        model.isOpen ? close() : open()
    }

    private func open() {
        guard let container, let table = editor.tableAtCaret, button.superview != nil else { return }
        let view = ArrowCursorHostingView(
            rootView: AnyView(
                TableMenu(table: table) { [weak self] action in
                    // After the click is over: the menu's own view goes with it.
                    DispatchQueue.main.async {
                        self?.close()
                        self?.editor.perform(action)
                    }
                }
                .glassSurface(in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                .padding(Self.shadowRoom)))
        view.frame = frame(for: view.fittingSize, under: button.convert(button.bounds, to: container), in: container)
        container.addSubview(view)
        menu = view
        menuAnchor.view = view
        model.isOpen = true
        events.start(escape: true) { [weak self] event in
            guard let self else { return true }
            return MenuEvents.decide(event, inside: [menuAnchor, buttonAnchor]) { self.close() }
        }
    }

    func close() {
        guard model.isOpen else { return }
        events.stop()
        menu?.removeFromSuperview()
        menu = nil
        model.isOpen = false
    }

    /// Room around the menu for its shadow.
    private static let shadowRoom: CGFloat = 16

    /// Under the button, its right edge under the button's, as the table's right edge is; above it when there is no
    /// room below; beside it, on its left, when there is room neither below nor above. Always inside the container.
    private func frame(for size: CGSize, under button: CGRect, in container: NSView) -> CGRect {
        let room = Self.shadowRoom
        let bounds = container.bounds
        let menu = CGSize(width: size.width - 2 * room, height: size.height - 2 * room)
        // From the top, whichever way the container counts.
        let buttonTop = container.isFlipped ? button.minY : bounds.height - button.maxY
        let buttonBottom = buttonTop + button.height
        var top = buttonBottom + 4
        var right = button.maxX
        if top + menu.height > bounds.height - 4 {
            if buttonTop - 4 - menu.height >= 4 {
                top = buttonTop - 4 - menu.height
            } else {
                top = min(max(4, buttonTop), bounds.height - 4 - menu.height)
                right = button.minX - 4
            }
        }
        let left = min(max(4, right - menu.width), bounds.width - 4 - menu.width)
        let y = container.isFlipped ? top - room : bounds.height - top - menu.height - room
        return CGRect(x: left - room, y: y, width: size.width, height: size.height)
    }
}

/// The table's round button, pressed in while its menu is open.
private struct TableButton: View {
    let model: TableControls.Model

    var body: some View {
        SoftIconButton(
            systemImage: "ellipsis", label: "Table", size: Look.IconButtonSize.small, staysPressed: model.isOpen,
            action: model.toggle
        )
        .padding(4)
        .accessibilityIdentifier("tableButton")
    }
}

/// The table's commands: how the caret's column is lined up, then rows and columns to add, then what to delete.
/// Commands that cannot apply where the caret is are dimmed.
private struct TableMenu: View {
    let table: MarkdownEditor.TableAtCaret
    let perform: (TableAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Which row and column the commands act on: the caret's cell.
            Text(
                table.row == 0
                    ? "Header · Column \(table.column + 1)" : "Row \(table.row) · Column \(table.column + 1)"
            )
            .font(.leafCaption)
            .foregroundStyle(Look.faint)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .accessibilityIdentifier("tableMenuPlace")
            HStack {
                Text("Align").font(.leafBody).foregroundStyle(Look.muted)
                Spacer(minLength: 12)
                SoftSegments(selection: alignment, segments: alignments)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            ActionMenu(items: items, dismiss: {})
        }
        .fixedSize()
        .accessibilityIdentifier("tableMenu")
    }

    /// Left is the delimiter row's plain `---`: lined up left, as a column with no colon already is.
    private var alignment: Binding<TableAlignment> {
        Binding(get: { table.alignment == .left ? .none : table.alignment }, set: { perform(.align($0)) })
    }

    private var alignments: [SoftSegments<TableAlignment>.Segment] {
        TableControls.commands.compactMap { command in
            guard case .align(let alignment) = command.action else { return nil }
            return .init(
                value: alignment, systemImage: command.symbol,
                label: LocalizedStringKey(String(localized: command.title)))
        }
    }

    private var items: [ActionMenu.Item] {
        TableControls.commands.compactMap { command in
            if case .align = command.action { return nil }
            return ActionMenu.Item(
                title: LocalizedStringKey(String(localized: command.title)), systemImage: command.symbol,
                destructive: command.action == .deleteTable, separated: command.action == .deleteRow,
                disabled: !table.available.contains(command.action)
            ) { perform(command.action) }
        }
    }
}
