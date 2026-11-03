// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// State of the notes gallery shown inside the sheet.
@Observable
final class GalleryModel {
    enum Layout: String {
        case grid
        case list
    }

    /// Which notes the gallery shows: all of them (the notes folder and its notebooks), one notebook, the archive or
    /// the trash.
    enum Source: Hashable {
        case notes
        case notebook(URL)
        case archive
        case trash
    }

    /// Which of the shown notes stay in view: all, the pinned ones, or those with one colour label.
    enum Filter: Hashable {
        case all
        case pinned
        case color(NoteColor)
    }

    /// Something about to be deleted or put back in bulk, waiting for the owner's yes.
    enum Confirmation {
        case deleteForever([NoteSummary])
        case deleteStack(TrashStack)
        case emptyTrash
        case restoreAll
        /// The card asks whether the notes stay (in All Notes) or go to the trash with it.
        case deleteNotebook(URL)
    }

    /// A notebook's notes in the trash, shown as one stack (ADR-0014).
    struct Stack: Identifiable {
        let stack: TrashStack
        let notes: [NoteSummary]
        var id: URL { stack.url }
    }

    /// A stack opened to choose which of its notes go back, and where.
    struct StackChoice {
        let stack: Stack
        var chosen: Set<URL>
        /// Back into the notebook they came from, or into All Notes.
        var intoNotebook = true
    }

    var notes: [NoteSummary] = [] {
        didSet { resort() }
    }
    /// The stacks in the trash; none anywhere else.
    var stacks: [Stack] = [] {
        didSet { resort() }
    }
    var stackChoice: StackChoice?
    var source = Source.notes {
        didSet { if source != .trash { stacks = [] } }
    }
    /// The notebooks, for the Show menu and for moving a note.
    var notebooks: [URL] = []
    /// The symbol a notebook shows instead of a folder, by its name; kept in Leaf's settings, so nothing is written
    /// into the notes folder for it.
    var notebookIcons = Preferences.store.dictionary(forKey: Preferences.notebookIcons) as? [String: String] ?? [:] {
        didSet { Preferences.store.set(notebookIcons, forKey: Preferences.notebookIcons) }
    }

    /// The place's symbol: a notebook's own, when one was chosen.
    func systemImage(for source: Source) -> String {
        if case .notebook(let url) = source, let icon = notebookIcons[url.lastPathComponent] { return icon }
        return source.systemImage
    }

    /// The icons a notebook can have, each with its name for VoiceOver.
    static let notebookSymbols: [(symbol: String, label: LocalizedStringKey)] = [
        ("folder", "Folder"), ("book.closed", "Book"), ("bookmark", "Bookmark"), ("briefcase", "Work"),
        ("house", "Home"), ("person", "Person"), ("heart", "Heart"), ("star", "Star"), ("flag", "Flag"),
        ("lightbulb", "Idea"), ("graduationcap", "Study"), ("paintpalette", "Art"), ("music.note", "Music"),
        ("camera", "Photo"), ("airplane", "Travel"), ("cart", "Shopping"), ("dollarsign.circle", "Money"),
        ("calendar", "Calendar"), ("checklist", "Checklist"), ("leaf", "Plant"), ("pawprint", "Pets"),
        ("fork.knife", "Food"), ("dumbbell", "Fitness"), ("gamecontroller", "Games"), ("hammer", "Tools"),
        ("globe", "World"), ("gift", "Gift"), ("cross.case", "Health"),
    ]
    var filter = Filter.all {
        didSet { resort() }
    }
    var confirmation: Confirmation?
    /// Choosing a notebook to move a note to, or naming a new one for it.
    var notebookPicker: NotebookPicker?

    struct NotebookPicker {
        let note: NoteSummary
    }

    /// The notebook in view, where a new note goes.
    var currentNotebook: URL? {
        if case .notebook(let url) = source { url } else { nil }
    }
    /// ⌘F in the gallery: a query that narrows the notes to those containing every word of it.
    var isSearching = false {
        didSet { resort() }
    }
    var query = "" {
        didSet { resort() }
    }
    var searchFocusRequest = 0
    /// The note or stack the arrows start from, Return opens and ⌘⌫ deletes: the note opened last, at first.
    var selection: URL?
    /// Whether the selection shows its outline: only once it was chosen with the arrows. The note merely opened last
    /// has none (the owner's request of 2026-10-06), and a right-click outlines its note only while its menu is open
    /// (`GalleryView.outline`).
    var selectionShown = false
    var sortOrder =
        NoteSortOrder(rawValue: Preferences.store.string(forKey: Preferences.gallerySortOrder) ?? "") ?? .modified
    {
        didSet {
            Preferences.store.set(sortOrder.rawValue, forKey: Preferences.gallerySortOrder)
            resort()
        }
    }
    var layout = Layout(rawValue: Preferences.store.string(forKey: Preferences.galleryLayout) ?? "") ?? .grid {
        didSet { Preferences.store.set(layout.rawValue, forKey: Preferences.galleryLayout) }
    }
    /// Tiles per grid row, measured by the view, so ↑ and ↓ move a whole row.
    var columns = 1
    /// Bumped each time the gallery is shown, so the view takes keyboard focus again; the outline waits for a new
    /// choice.
    var focusRequest = 0 {
        didSet { selectionShown = false }
    }

    @ObservationIgnored var onOpen: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onTogglePin: (NoteSummary) -> Void = { _ in }
    /// Pins the note into its own small window beside the sheet.
    @ObservationIgnored var onOpenInWindow: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onHide: () -> Void = {}
    @ObservationIgnored var onNewNote: () -> Void = {}
    @ObservationIgnored var onShowInFinder: (NoteSummary) -> Void = { _ in }
    /// Asks for another place's notes; `source` changes once they are read.
    @ObservationIgnored var onSourceChange: (Source) -> Void = { _ in }
    @ObservationIgnored var onArchive: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onUnarchive: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onTrash: (NoteSummary) -> Void = { _ in }
    /// Puts notes back from the trash: a stack's into their notebook (true) or into All Notes.
    @ObservationIgnored var onRestoreNotes: ([NoteSummary], Bool) -> Void = { _, _ in }
    @ObservationIgnored var onRestoreStack: (TrashStack) -> Void = { _ in }
    @ObservationIgnored var onRestoreAll: () -> Void = {}
    @ObservationIgnored var onDeleteForever: ([NoteSummary]) -> Void = { _ in }
    @ObservationIgnored var onDeleteStack: (TrashStack) -> Void = { _ in }
    @ObservationIgnored var onEmptyTrash: () -> Void = {}
    @ObservationIgnored var onSetColor: (NoteSummary, NoteColor?) -> Void = { _, _ in }
    @ObservationIgnored var onSetSelfDelete: (NoteSummary, Int?) -> Void = { _, _ in }
    /// Moves a note into a notebook, or out of one (nil).
    @ObservationIgnored var onMoveToNotebook: (NoteSummary, URL?) -> Void = { _, _ in }
    /// Makes a notebook with this name and moves the note into it, if there is one; returns once the list of
    /// notebooks has it.
    @ObservationIgnored var onCreateNotebook: (String, NoteSummary?) async -> Void = { _, _ in }
    @ObservationIgnored var onRenameNotebook: (URL, String) -> Void = { _, _ in }
    /// Deletes a notebook, keeping its notes in All Notes (true) or sending them to the trash.
    @ObservationIgnored var onDeleteNotebook: (URL, Bool) -> Void = { _, _ in }

    /// The notes as shown: filtered by the search and sorted. Kept rather than computed, because the view, the
    /// arrow keys and the selection read it several times per key press, and filtering reads every note's whole
    /// text (audit CP-5).
    private(set) var sortedNotes: [NoteSummary] = []
    /// The stacks as shown: those holding a note the search and the filter let through.
    private(set) var shownStacks: [Stack] = []

    private func resort() {
        sortedNotes = sortOrder.sorted(notes.filter(isShown))
        shownStacks = stacks.filter { $0.notes.contains(where: isShown) }
    }

    private func isShown(_ note: NoteSummary) -> Bool {
        if isSearching, !query.isEmpty, !note.matches(query) { return false }
        return switch filter {
        case .all: true
        case .pinned: note.pinned
        case .color(let color): note.color == color
        }
    }

    /// What the arrow keys go through: the stacks, then the notes.
    private var selectable: [URL] { shownStacks.map(\.id) + sortedNotes.map(\.url) }

    /// Shows the search field, or closes it and shows every note again.
    func toggleSearch() {
        if isSearching {
            isSearching = false
            query = ""
        } else {
            isSearching = true
            searchFocusRequest += 1
        }
    }

    /// Replaces the notes and keeps the selection on `preferred` (or the previous selection) if it still exists.
    func update(_ notes: [NoteSummary], selecting preferred: URL? = nil) {
        self.notes = notes
        let items = selectable
        let previous = selection
        let wanted = preferred ?? selection
        selection = items.contains { $0 == wanted } ? wanted : items.first
        if selection != previous { selectionShown = false }
    }

    /// The first press only shows where the selection is; the next ones move it.
    func moveSelection(by step: Int) {
        let items = selectable
        guard !items.isEmpty else { return }
        guard selectionShown else {
            selectionShown = true
            return
        }
        let index = items.firstIndex { $0 == selection } ?? 0
        selection = items[min(max(index + step, 0), items.count - 1)]
    }

    var selectedNote: NoteSummary? { sortedNotes.first { $0.url == selection } }
    var selectedStack: Stack? { shownStacks.first { $0.id == selection } }

    /// Opens the selected note, or the selected stack's card. Notes in the trash are only looked at; Restore makes
    /// them notes again.
    func openSelection() {
        if let stack = selectedStack {
            openStack(stack)
        } else if source != .trash, let note = selectedNote {
            onOpen(note)
        }
    }

    /// Opens a stack's card with all of its notes chosen.
    func openStack(_ stack: Stack) {
        selection = stack.id
        stackChoice = StackChoice(stack: stack, chosen: Set(stack.notes.map(\.url)))
    }
}

extension GalleryModel.Source {
    var systemImage: String {
        switch self {
        case .notes: "tray.full"
        case .notebook: "folder"
        case .archive: "archivebox"
        case .trash: "trash"
        }
    }

    /// A notebook's own name, never translated; the others' in the reader's language.
    var name: Text {
        switch self {
        case .notes: Text("All Notes")
        case .notebook(let url): Text(verbatim: url.lastPathComponent)
        case .archive: Text("Archive")
        case .trash: Text("Trash")
        }
    }
}

struct GalleryView: View {
    @Bindable var model: GalleryModel
    @FocusState private var focused: Bool
    private enum Menu {
        case sort
        case source
        case filter
    }

    @State private var openMenu: Menu?
    @AppStorage(Preferences.archiveEnabled, store: Preferences.store) private var archiveEnabled = true
    /// The menu a right-click on a note or a stack opened: its actions, where, in the gallery's coordinates, and the
    /// gallery's size then. The size is taken at the click rather than kept up to date: state that changed with
    /// every point of a resize made the whole gallery draw itself again each time.
    @State private var itemMenu: ItemMenu?
    /// Whether deleting a notebook keeps its notes, in All Notes; the card's first choice.
    @State private var keepNotebookNotes = true

    private struct ItemMenu {
        /// The note or stack it is for, outlined while it is open.
        let target: URL
        let opening = UUID()
        let items: [ActionMenu.Item]
        /// A note's colour label, chosen above the actions.
        var colorLabel: (current: NoteColor?, choose: (NoteColor?) -> Void)?
        let point: CGPoint
        let room: CGSize
    }
    /// The gallery's own AppKit view, to turn a click's window position into the gallery's coordinates.
    @State private var anchor = ViewAnchor()
    @State private var menuAnchors: [Menu: CGRect] = [:]
    /// Clicks and scrolls while a menu is open, handled the way a Mac menu does.
    @State private var menuEvents = MenuEvents()
    /// The search field stands under the strip when the sheet is too narrow for it beside the strip's buttons.
    /// Squeezed in, it lost its text and pushed the buttons past the edge. The trash's Restore All and Empty Trash
    /// went from the strip into the places menu (the owner's request of 2026-10-14): measured only once they were in
    /// the strip, they crowded it for a frame as the trash opened, and the place capsule swelled and shrank back.
    @State private var extrasBelow = false

    /// The strip at full size: its padding, six round buttons, the place capsule at its usual 222 points with its name,
    /// and the gaps. It is the sheet's narrowest, so no button in the strip changes size as the sheet narrows (the
    /// owner's request of 2026-10-13: they shrank, and the capsule lost its name). Settings left the strip on
    /// 2026-10-14, and the sheet kept its narrowest: five buttons leave 38 points to spare. The search field needs 150
    /// more to show what is typed; without that room it stands under the strip.
    nonisolated static let toolbarMinimum: CGFloat = 490
    private static let searchMinimum: CGFloat = 158
    /// The place capsule's width, in points.
    private static let placeWidth: CGFloat = 222

    /// Tiles keep their size, square, whatever the sheet's width: a resize only changes how many fit in a row.
    nonisolated static let tileSide: CGFloat = 160
    private let spacing: CGFloat = 12

    var body: some View {
        let notes = model.sortedNotes
        let needed = Self.toolbarMinimum + (model.isSearching ? Self.searchMinimum : 0)
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                toolbar
                if extrasBelow, model.isSearching {
                    GallerySearchField(model: model, maxWidth: .infinity)
                        .padding(.horizontal, spacing)
                        .padding(.top, 8)
                }
                // A place's notes come in as one, rising a little into view as the last place's fade; the strip's name
                // and width move with them (the animation below), so a switch reads as one step, and a quick one.
                ZStack {
                    places(notes)
                        .id(model.source)
                        // The last place's go first and fast, so the two never show through each other.
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: 10))
                                    .animation(.snappy(duration: 0.3).delay(0.05)),
                                removal: .opacity.animation(.easeOut(duration: 0.1))))
                }
            }
            .animation(.snappy(duration: 0.3), value: model.source)
            // Each card is modal for VoiceOver too: it reaches only the card, as the keyboard does.
            if let choice = model.stackChoice {
                StackCard(model: model, choice: choice).accessibilityAddTraits(.isModal).zIndex(3)
            }
            if let confirmation = model.confirmation { confirmationCard(confirmation).zIndex(4) }
            if let picker = model.notebookPicker {
                NotebookPickerCard(model: model, note: picker.note).accessibilityAddTraits(.isModal).zIndex(4)
            }
        }
        // A yes or no, not the width itself: state that changed with every point of a resize redrew the gallery.
        .onGeometryChange(for: Bool.self) {
            $0.size.width < needed
        } action: {
            extrasBelow = $0
        }
        // Menus float over the gallery as overlays: laid out as children of the stack, a menu flipped to the left
        // of the pointer widened the whole gallery and shifted it sideways.
        // A new menu, or a note's menu opened again at another note, comes in anew rather than jumping there.
        .overlay(alignment: .topLeading) {
            if let openMenu { menu(openMenu).id(openMenu).transition(Look.Motion.menu) }
            if let itemMenu { contextMenu(itemMenu).id(itemMenu.opening).transition(Look.Motion.menu) }
        }
        .coordinateSpace(.named("gallery"))
        .background(AnchorView(anchor: anchor))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) {
            focused = true
            closeMenu()  // a menu left open before the sheet moved on does not come back with it
            model.confirmation = nil
            model.stackChoice = nil
        }
        .onKeyPress(keys: [.delete], phases: .down) { press in
            // Only a selection that shows: an unseen one would send the note opened last to the trash.
            guard !isCardOpen, !isMenuOpen, model.selectionShown, press.modifiers.contains(.command) else {
                return .ignored
            }
            if let stack = model.selectedStack {
                model.confirmation = .deleteStack(stack.stack)
                return .handled
            }
            guard let note = model.selectedNote else { return .ignored }
            if model.source == .trash {
                model.confirmation = .deleteForever([note])
            } else {
                model.onTrash(note)
            }
            return .handled
        }
        .onKeyPress(.leftArrow) { move(-1, inList: 0) }
        .onKeyPress(.rightArrow) { move(1, inList: 0) }
        .onKeyPress(.upArrow) { move(-model.columns, inList: -1) }
        .onKeyPress(.downArrow) { move(model.columns, inList: 1) }
        .onKeyPress(.return) {
            // Return belongs to the card's or the menu's field and buttons.
            guard !isCardOpen, !isMenuOpen else { return .ignored }
            model.openSelection()
            return .handled
        }
        .onExitCommand {
            if model.notebookPicker != nil {
                model.notebookPicker = nil
            } else if model.confirmation != nil {
                model.confirmation = nil
            } else if model.stackChoice != nil {
                model.stackChoice = nil
            } else if isMenuOpen {
                closeMenu()
            } else {
                model.onHide()
            }
        }
        .onChange(of: isMenuOpen) { _, open in
            if open { menuEvents.start(menuEvent) } else { menuEvents.stop() }
        }
        .onDisappear { menuEvents.stop() }
    }

    /// The place's notes and stacks, or its empty card.
    @ViewBuilder
    private func places(_ notes: [NoteSummary]) -> some View {
        if notes.isEmpty, model.shownStacks.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    content(notes)
                        .padding(spacing)
                        // The sheet's width, never the content's: measured from a grid that had grown wider than a
                        // narrowing sheet, the columns never came down, and the grid slid past both edges. The grid
                        // keeps to the left; what is one step behind goes right.
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        // Measured inside, so a scroll bar that takes room leaves fewer columns.
                        .onGeometryChange(for: Int.self) { [spacing] in
                            max(1, Int(($0.size.width - spacing) / (Self.tileSide + spacing)))
                        } action: {
                            model.columns = $0
                        }
                }
                .onChange(of: model.selection) { _, selection in
                    if let selection { proxy.scrollTo(selection) }
                }
            }
        }
    }

    private var isMenuOpen: Bool { openMenu != nil || itemMenu != nil }

    /// What a click or a scroll does while a menu is open, like a Mac menu: the menu's own rows get their clicks; a
    /// right-click or Control-click elsewhere closes it and goes on, so a note under it opens its own menu; a scroll
    /// closes it and scrolls; a click on the notes only closes it. The toolbar closes the menu itself, or its button
    /// toggles it. Answers whether the event goes on.
    private func menuEvent(_ event: MenuEvents.Event) -> Bool {
        guard let view = anchor.view, let window = view.window, event.windowNumber == window.windowNumber else {
            return true
        }
        let point = view.convert(event.locationInWindow, from: nil)
        if menuFrame.contains(point) { return true }
        if event.type == .scrollWheel || event.isSecondary {
            closeMenu()
            return true
        }
        if point.y < Look.toolbarHeight {
            itemMenu = nil
            return true
        }
        closeMenu()
        return false
    }

    /// Where the open menu is, in the gallery's coordinates: placed by the same rules that draw it.
    private var menuFrame: CGRect {
        let size = menuEvents.menuSize
        if let itemMenu {
            let point = itemMenu.point
            let x = point.x + size.width + 8 > itemMenu.room.width ? point.x - size.width : point.x
            let y = point.y - Self.lift(at: point.y, height: size.height, room: itemMenu.room.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
        if let openMenu, let anchor = menuAnchors[openMenu] {
            return CGRect(
                origin: CGPoint(
                    x: Self.dropdownX(under: anchor, width: size.width, room: galleryWidth), y: anchor.maxY + 6),
                size: size)
        }
        return .zero
    }

    /// Where a menu dropping from a button starts: at the button's left edge, moved left as far as it must to stay
    /// inside the gallery. In a narrow sheet the places menu ran past the right edge, its pencils with it.
    nonisolated private static func dropdownX(under button: CGRect, width: CGFloat, room: CGFloat) -> CGFloat {
        max(8, min(button.minX, room - width - 8))
    }

    /// The gallery's width, as AppKit last laid it out.
    private var galleryWidth: CGFloat { anchor.view?.bounds.width ?? .infinity }

    /// Clicking the strip next to the buttons closes an open menu, like clicking the notes below it does.
    private func closeMenu() {
        openMenu = nil
        itemMenu = nil
    }

    private var toolbar: some View {
        SheetToolbar(onBackgroundTap: closeMenu) {
            // One button: its icon shows the current layout, a click switches to the other one.
            SoftIconButton(
                systemImage: model.layout == .grid ? "square.grid.2x2" : "list.bullet",
                label: model.layout == .grid ? "Grid" : "List", size: buttonSize
            ) {
                closeMenu()
                model.layout = model.layout == .grid ? .list : .grid
            }
            // Named for what it does, the layout in view as its value: VoiceOver said "Grid", and a press gave a list.
            .accessibilityLabel(Text("Layout"))
            .accessibilityValue(Text(model.layout == .grid ? "Grid" : "List"))
            .accessibilityIdentifier("layoutButton")
            // The sort order's own icon, redrawn in ink as another is chosen.
            menuButton(
                .sort, systemImage: Self.sortChoices.first { $0.value == model.sortOrder }?.systemImage ?? "calendar",
                label: "Sort by"
            )
            .accessibilityValue(
                Self.sortChoices.first { $0.value == model.sortOrder }.map { Text($0.label) } ?? Text(verbatim: "")
            )
            .accessibilityIdentifier("sortButton")
            filterButton
            sourceButton
            if model.isSearching, !extrasBelow {
                GallerySearchField(model: model)
            }
            Spacer()
            // Search in plain sight, not only behind ⌘F (the owner's request of 2026-10-06).
            SoftIconButton(
                systemImage: "magnifyingglass", label: "Search", size: buttonSize, staysPressed: model.isSearching
            ) {
                closeMenu()
                model.toggleSearch()
            }
            .accessibilityIdentifier("gallerySearchButton")
            // A new note in the notebook in view, as ⌘N makes one; at the far right, where Settings were until the
            // menu bar alone kept them (the owner's request of 2026-10-14).
            SoftIconButton(systemImage: "square.and.pencil", label: "New Note", size: buttonSize) {
                closeMenu()
                model.onNewNote()
            }
            .accessibilityIdentifier("galleryNewNoteButton")
        }
    }

    private let buttonSize = Look.IconButtonSize.large

    /// The place in view, as a long capsule: its icon and its name. Its menu drops straight down from it, the
    /// same rows of icon and name.
    private var sourceButton: some View {
        Button {
            itemMenu = nil
            openMenu = openMenu == .source ? nil : .source
        } label: {
            DropdownLabel(
                systemImage: model.systemImage(for: model.source), title: model.source.name,
                isOpen: openMenu == .source, width: 222)
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), staysPressed: openMenu == .source))
        .pointerStyle(.default)
        .layoutPriority(1)  // it keeps its width while the space beside it shrinks; in a narrow sheet it gives way too
        .help(Text("Show"))
        .accessibilityLabel(Text("Show"))
        .accessibilityValue(model.source.name)
        .accessibilityIdentifier("sourceButton")
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named("gallery"))
        } action: {
            menuAnchors[.source] = $0
        }
    }

    private func menuButton(_ menu: Menu, systemImage: String, label: LocalizedStringKey) -> some View {
        // Stays pressed in while its menu is open.
        SoftIconButton(systemImage: systemImage, label: label, size: buttonSize, staysPressed: openMenu == menu) {
            itemMenu = nil
            openMenu = openMenu == menu ? nil : menu
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named("gallery"))
        } action: {
            menuAnchors[menu] = $0
        }
    }

    /// The filter in view by its icon alone, round like the buttons beside it, in the colour of its label (the owner's
    /// request of 2026-10-13). Another icon is redrawn in ink; from one label to another, only the colour changes, and
    /// it blends into the next.
    private var filterButton: some View {
        let current = Self.filterChoices.first { $0.value == model.filter } ?? Self.filterChoices[0]
        return Button {
            itemMenu = nil
            openMenu = openMenu == .filter ? nil : .filter
        } label: {
            InkSymbol(current.systemImage)
                .font(.system(size: buttonSize * 0.45, weight: .semibold))
                .foregroundStyle(current.tint ?? Look.accent)
                .animation(.easeInOut(duration: 0.3), value: model.filter)
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(Circle())
        }
        .buttonStyle(SoftButtonStyle(shape: Circle(), staysPressed: openMenu == .filter))
        .pointerStyle(.default)
        .help(Text("Show only"))
        .accessibilityLabel(Text("Show only"))
        .accessibilityValue(Text(current.label))
        .accessibilityIdentifier("filterButton")
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named("gallery"))
        } action: {
            menuAnchors[.filter] = $0
        }
    }

    private static let sortChoices: [ChoiceMenu<NoteSortOrder>.Choice] = [
        .init(value: .modified, label: "Last Edited", systemImage: "clock.arrow.circlepath"),
        .init(value: .created, label: "Date Created", systemImage: "calendar"),
        .init(value: .title, label: "Title, A to Z", systemImage: "textformat"),
    ]

    private static let filterChoices: [ChoiceMenu<GalleryModel.Filter>.Choice] =
        [
            .init(value: .all, label: "Every Note", systemImage: "circle.grid.2x2"),
            .init(value: .pinned, label: "Pinned", systemImage: "pin.fill"),
        ]
        + NoteColor.allCases.map {
            .init(value: .color($0), label: $0.label, systemImage: "circle.fill", tint: $0.swatch)
        }

    /// A menu: a plain panel under its button, drawn inside the sheet, closed by a click anywhere else.
    private func menu(_ menu: Menu) -> some View {
        let anchor = menuAnchors[menu] ?? .zero
        let room = galleryWidth
        return ZStack(alignment: .topLeading) {
            Group {
                switch menu {
                case .sort:
                    ChoiceMenu(
                        title: "Sort notes by", choices: Self.sortChoices,
                        // The notes glide to their new places, as when the filter changes.
                        selection: $model.sortOrder.animation(.spring(duration: 0.4, bounce: 0.15))
                    ) { openMenu = nil }
                case .source:
                    PlacesMenu(model: model, minWidth: anchor.width) {
                        openMenu = nil
                    } onDone: {
                        focused = true
                    } onDelete: { notebook in
                        openMenu = nil
                        keepNotebookNotes = true
                        model.confirmation = .deleteNotebook(notebook)
                    }
                case .filter:
                    ChoiceMenu(
                        title: "Show only", choices: Self.filterChoices,
                        selection: Binding(
                            get: { model.filter },
                            set: { filter in
                                withAnimation(.spring(duration: 0.4, bounce: 0.15)) { model.filter = filter }
                            }
                        )
                    ) { openMenu = nil }
                }
            }
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                menuEvents.menuSize = $0
            }
            .alignmentGuide(.leading) { anchor.minX - Self.dropdownX(under: anchor, width: $0.width, room: room) }
            .offset(x: anchor.minX, y: anchor.maxY + 6)
            // A frame the gallery's size places the menu by the guide above: moved left to stay inside.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Asks before anything is deleted, or everything in the trash put back. A notebook's card also asks what becomes
    /// of its notes.
    private func confirmationCard(_ confirmation: GalleryModel.Confirmation) -> some View {
        let restoring = if case .restoreAll = confirmation { true } else { false }
        let (title, detail, action): (Text, Text?, () -> Void) =
            switch confirmation {
            case .deleteForever(let notes):
                (
                    notes.count == 1 ? Text("Delete this note forever?") : Text("Delete \(notes.count) notes forever?"),
                    Text("This can't be undone."),
                    {
                        model.stackChoice = nil
                        model.onDeleteForever(notes)
                    }
                )
            case .deleteStack(let stack):
                (
                    Text("Delete “\(stack.name)” and its notes forever?"), Text("This can't be undone."),
                    { model.onDeleteStack(stack) }
                )
            case .emptyTrash:
                (Text("Delete everything in the trash forever?"), Text("This can't be undone."), model.onEmptyTrash)
            case .restoreAll:
                (
                    Text("Put everything in the trash back?"),
                    Text("Each note goes back to All Notes, and a notebook's notes into their notebook."),
                    model.onRestoreAll
                )
            case .deleteNotebook(let notebook):
                (
                    Text("Delete the notebook “\(notebook.lastPathComponent)”?"), nil,
                    { model.onDeleteNotebook(notebook, keepNotebookNotes) }
                )
            }
        return ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture { model.confirmation = nil }
            VStack(spacing: 12) {
                if restoring {
                    IconTile(systemImage: "arrow.uturn.backward", colors: Look.Tile.accent, size: 40)
                } else {
                    IconTile(systemImage: "trash.fill", colors: Look.Tile.trash, size: 40)
                }
                title.font(.leafTitle).multilineTextAlignment(.center)
                if let detail {
                    detail.font(.leafBody).foregroundStyle(Look.muted).multilineTextAlignment(.center)
                }
                if case .deleteNotebook = confirmation {
                    VStack(alignment: .leading, spacing: 2) {
                        notebookChoice(keep: true, title: "Only the notebook", detail: "Its notes move to All Notes.")
                        notebookChoice(
                            keep: false, title: "The notebook and its notes",
                            detail: "They go to the trash together, and can be put back.")
                    }
                }
                HStack(spacing: 10) {
                    SoftTextButton(title: "Cancel") { model.confirmation = nil }
                        .keyboardShortcut(.cancelAction)
                    SoftTextButton(
                        title: restoring ? "Restore All" : "Delete", prominent: restoring,
                        role: restoring ? nil : .destructive
                    ) {
                        model.confirmation = nil
                        action()
                    }
                    .accessibilityIdentifier(restoring ? "confirmRestoreButton" : "confirmDeleteButton")
                }
                .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: 340)
            .glassSurface(in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
            .accessibilityAddTraits(.isModal)
        }
    }

    /// One of the two answers when a notebook is deleted, with a round check.
    private func notebookChoice(keep: Bool, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        RoundCheck(title: Text(title), detail: Text(detail), state: keepNotebookNotes == keep ? .all : .none) {
            keepNotebookNotes = keep
        }
        .accessibilityIdentifier(keep ? "keepNotesChoice" : "trashNotesChoice")
    }

    @ViewBuilder
    private func content(_ notes: [NoteSummary]) -> some View {
        switch model.layout {
        case .grid:
            // As many fixed columns as fit, from the left: a wider sheet adds a column once there is room for it.
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(Self.tileSide), spacing: spacing), count: model.columns),
                spacing: spacing
            ) {
                ForEach(model.shownStacks) { stack in
                    StackTile(stack: stack, outline: outline(stack.id)).modifier(item(stack))
                }
                ForEach(notes) { note in
                    NoteTile(note: note, outline: outline(note.url), deletes: goes(note), query: query)
                        .modifier(item(note))
                        .transition(filtered)
                }
            }
            // As wide as its columns, not the gallery: a grid fills the width it is offered and centres fixed columns
            // in it, so the tiles moved with every resize, and a column count one step behind a shrinking sheet
            // pushed past both edges. Now the frame around it keeps it at the left.
            .fixedSize(horizontal: true, vertical: false)
        case .list:
            LazyVStack(spacing: 8) {
                ForEach(model.shownStacks) { stack in
                    StackRow(stack: stack, outline: outline(stack.id)).modifier(item(stack))
                }
                ForEach(notes) { note in
                    NoteRow(note: note, outline: outline(note.url), deletes: goes(note), query: query)
                        .modifier(item(note))
                        .transition(filtered)
                }
            }
        }
    }

    /// How a note leaves or comes back as the filter changes: it fades and shrinks a little, while the others glide
    /// into their new places.
    private var filtered: AnyTransition { .opacity.combined(with: .scale(scale: 0.85)) }

    /// The outline, in the accent picked in Settings: around the note or stack whose right-click menu is open, or else
    /// around the selection once it was chosen with the arrows; nil for every other one. Read from the open menu, not
    /// kept: however the menu closes, the outline goes with it (the owner's report of 2026-10-12, when a right-click
    /// set the selection's outline and nothing took it away).
    private func outline(_ url: URL) -> LinearGradient? {
        let outlined = itemMenu.map { $0.target == url } ?? (url == model.selection && model.selectionShown)
        return outlined ? Look.brand : nil
    }

    /// The words to highlight in the notes, if the gallery is being searched.
    private var query: String { model.isSearching ? model.query : "" }

    private func item(_ note: NoteSummary) -> GalleryItem {
        let actions = actions(for: note)
        let labels = model.source != .trash && model.source != .archive
        return GalleryItem(
            url: note.url, model: model, actions: actions, cornerRadius: model.layout == .grid ? 16 : 12,
            selected: outline(note.url) != nil, identifier: "noteTile", label: Text(verbatim: note.title),
            value: spokenValue(of: note)
        ) { windowPoint in
            openItemMenu(
                at: windowPoint, for: note.url, actions: actions,
                colorLabel: labels ? (note.color, { model.onSetColor(note, $0) }) : nil)
        }
    }

    /// The pin, the colour label and the hourglass are marks VoiceOver does not see, so their meaning goes before the
    /// text (audit A11Y-2): "Pinned, Green, milk bread".
    private func spokenValue(of note: NoteSummary) -> Text {
        var value = Text(verbatim: note.preview)
        if let deletes = goes(note) {
            value =
                Text("Goes to the trash on \(deletes, format: .dateTime.day().month(.wide))") + Text(verbatim: ", ")
                + value
        }
        if note.encrypted { value = Text("Encrypted") + Text(verbatim: ", ") + value }
        if let color = note.color { value = Text(color.label) + Text(verbatim: ", ") + value }
        if note.pinned { value = Text("Pinned") + Text(verbatim: ", ") + value }
        return value
    }

    /// The day a self-deleting note goes, where it can: never when pinned, nor from the archive or the trash.
    private func goes(_ note: NoteSummary) -> Date? {
        note.pinned || model.source == .archive || model.source == .trash ? nil : note.deletes
    }

    private func item(_ stack: GalleryModel.Stack) -> GalleryItem {
        let actions = actions(for: stack)
        return GalleryItem(
            url: stack.id, model: model, actions: actions, cornerRadius: model.layout == .grid ? 16 : 12,
            selected: outline(stack.id) != nil, identifier: "stackTile", label: Text(verbatim: stack.stack.name),
            value: Text("\(stack.notes.count) notes")
        ) { windowPoint in
            openItemMenu(at: windowPoint, for: stack.id, actions: actions)
        }
    }

    /// The selection stays as it was: the menu acts on its own note, and the arrows go on from where they were.
    private func openItemMenu(
        at windowPoint: CGPoint, for url: URL, actions: [ActionMenu.Item],
        colorLabel: (current: NoteColor?, choose: (NoteColor?) -> Void)? = nil
    ) {
        guard let view = anchor.view else { return }
        openMenu = nil
        itemMenu = ItemMenu(
            target: url, items: actions, colorLabel: colorLabel, point: view.convert(windowPoint, from: nil),
            room: view.bounds.size)
    }

    // A note's and a stack's menus say each action in a word or two (the owner's request of 2026-10-06): what they
    // do is the same as the File menu's longer names.

    /// What can be done with a stack in the trash: the same list in its menu and for VoiceOver.
    private func actions(for stack: GalleryModel.Stack) -> [ActionMenu.Item] {
        [
            .init(title: "Restore", systemImage: "arrow.uturn.backward") { model.onRestoreStack(stack.stack) },
            .init(title: "Restore Some…", systemImage: "checklist") { model.openStack(stack) },
            .init(title: "Delete Forever…", systemImage: "xmark.bin", destructive: true, separated: true) {
                model.confirmation = .deleteStack(stack.stack)
            },
        ]
    }

    /// What can be done with a note where it is: the same list in its menu and for VoiceOver.
    private func actions(for note: NoteSummary) -> [ActionMenu.Item] {
        let open = ActionMenu.Item(title: "Open", systemImage: "doc.text") {
            model.selection = note.url
            model.openSelection()
        }
        let finder = ActionMenu.Item(title: "Show in Finder", systemImage: "finder") { model.onShowInFinder(note) }
        let trash = ActionMenu.Item(title: "Delete", systemImage: "trash", destructive: true, separated: true) {
            model.onTrash(note)
        }
        switch model.source {
        case .notes, .notebook:
            let archive: [ActionMenu.Item] =
                archiveEnabled
                ? [.init(title: "note-menu.archive", systemImage: "archivebox") { model.onArchive(note) }] : []
            // An encrypted note never goes to its own window: only the sheet, which locks it as it hides.
            let sticky: [ActionMenu.Item] =
                note.encrypted
                ? [] : [.init(title: "Sticky Note", systemImage: "note.text") { model.onOpenInWindow(note) }]
            return [open] + sticky + [
                note.pinned
                    ? .init(title: "Unpin", systemImage: "pin.slash") { model.onTogglePin(note) }
                    : .init(title: "Pin", systemImage: "pin") { model.onTogglePin(note) },
                .init(title: "Move to…", systemImage: "arrow.forward.folder") {
                    model.notebookPicker = .init(note: note)
                },
                .deleteWhenUnused(days: note.deleteAfter, deletes: note.deletes) { model.onSetSelfDelete(note, $0) },
            ] + archive + [finder, trash]
        case .archive:
            return [
                open,
                .init(title: "Unarchive", systemImage: "arrow.uturn.backward") { model.onUnarchive(note) },
                finder, trash,
            ]
        case .trash:
            return [
                .init(title: "Restore", systemImage: "arrow.uturn.backward") {
                    model.onRestoreNotes([note], true)
                },
                .init(title: "Delete Forever…", systemImage: "xmark.bin", destructive: true, separated: true) {
                    model.confirmation = .deleteForever([note])
                },
            ]
        }
    }

    /// A right-click menu: opens at the pointer, and to its left or above it where the gallery has no room, like
    /// a Mac menu. The alignment guides know the menu's size in its first frame, so it never jumps into place.
    private func contextMenu(_ menu: ItemMenu) -> some View {
        let (point, room) = (menu.point, menu.room)
        return ActionMenu(items: menu.items, colorLabel: menu.colorLabel, dismiss: closeMenu)
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                menuEvents.menuSize = $0
            }
            .alignmentGuide(.leading) { point.x + $0.width + 8 > room.width ? $0.width : 0 }
            .alignmentGuide(.top) { Self.lift(at: point.y, height: $0.height, room: room.height) }
            .offset(x: point.x, y: point.y)
            // A frame the gallery's size places the menu by the guides above: left of the pointer, or moved up.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// How far a menu opened at `y` moves up: too low to fit, just enough to end at the bottom edge, as a Mac menu
    /// does, rather than opening above the pointer; never past the top.
    nonisolated private static func lift(at y: CGFloat, height: CGFloat, room: CGFloat) -> CGFloat {
        max(0, min(y + height + 8 - room, y - 8))
    }

    private var emptyState: some View {
        // Notes the search or the filter hides are not missing ones: "The trash is empty" said they were gone.
        let hidden = !model.notes.isEmpty || !model.stacks.isEmpty
        let (icon, colors, title, hint): (String, [Color], LocalizedStringKey, LocalizedStringKey) =
            switch model.source {
            case .notes: ("note.text", Look.Tile.notes, "No notes yet", "Press ⌘N to write one.")
            case .notebook:
                ("folder.fill", Look.Tile.notebook, "This notebook is empty", "Press ⌘N to write a note in it.")
            case .archive:
                ("archivebox.fill", Look.Tile.archive, "The archive is empty", "Press ⌘E in a note to archive it.")
            case .trash:
                // Red like the cards that delete, whatever the accent (the owner's request of 2026-10-06).
                ("trash.fill", Look.Tile.trash, "The trash is empty", "Deleted notes wait here for 30 days.")
            }
        return VStack(spacing: 8) {
            IconTile(systemImage: icon, colors: colors, size: 44)
            Text(hidden ? "No matching notes" : title).font(.leafTitle)
            if !hidden { Text(hint).font(.leafBody).foregroundStyle(Look.muted) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// A card over the gallery (a confirmation, the notebook picker, a stack) has the keyboard: the gallery's own keys
    /// wait.
    private var isCardOpen: Bool {
        model.notebookPicker != nil || model.confirmation != nil || model.stackChoice != nil
    }

    private func move(_ gridStep: Int, inList listStep: Int) -> KeyPress.Result {
        guard !isCardOpen, !isMenuOpen else { return .ignored }  // the arrows move the caret in a notebook's name
        let step = model.layout == .grid ? gridStep : listStep
        guard step != 0 else { return .ignored }
        model.moveSelection(by: step)
        return .handled
    }
}

/// Click, context menu and accessibility shared by tiles and rows, of notes and of stacks.
private struct GalleryItem: ViewModifier {
    let url: URL
    let model: GalleryModel
    let actions: [ActionMenu.Item]
    /// The tile's or the row's corners, for the press.
    let cornerRadius: CGFloat
    /// Outlined: VoiceOver hears it as selected.
    let selected: Bool
    let identifier: String
    let label: Text
    let value: Text
    /// A right-click or Control-click, at this window position.
    let onMenu: (CGPoint) -> Void
    /// The view that catches the right-click, whose centre is where VoiceOver's Show Menu opens the menu.
    @State private var catcher = ViewAnchor()

    func body(content: Content) -> some View {
        Button(action: open) {
            content.contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(PressInStyle(cornerRadius: cornerRadius))
        .id(url)
        .overlay { SecondaryClick(anchor: catcher, action: onMenu) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAction { open() }  // VoiceOver's press, which a tap gesture alone does not answer
        // VoiceOver's Show Menu opens the right-click menu, the only place with the colour labels.
        .accessibilityAction(.showMenu) {
            guard let view = catcher.view else { return }
            onMenu(view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
        }
        .accessibilityActions {
            ForEach(spokenActions.indices, id: \.self) { index in
                Button(action: spokenActions[index].action) { spokenActions[index].name }
            }
        }
    }

    /// The menu's actions, an item with choices giving one per choice ("Delete When Unused: After a Week"): the item
    /// itself only unfolds them, which means nothing to VoiceOver.
    private var spokenActions: [(name: Text, action: () -> Void)] {
        actions.flatMap { item in
            item.unfolds.isEmpty
                ? [(Text(item.title), item.action)]
                : item.unfolds.map { (Text(item.title) + Text(verbatim: ": ") + Text($0.title), $0.action) }
        }
    }

    private func open() {
        model.selection = url
        model.openSelection()
    }
}

private struct NoteTile: View {
    let note: NoteSummary
    let outline: LinearGradient?
    /// The day it goes, when it deletes itself from where it is shown.
    let deletes: Date?
    var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // The label and the pin together in the top left corner, on the title's first line.
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                LabelDot(color: note.color)
                PinMark(pinned: note.pinned)
                HourglassMark(deletes: deletes)
                LockMark(encrypted: note.encrypted)
                Text(highlighted(note.title, query)).font(.leafHeadline).lineLimit(2)
            }
            if let preview = note.preview(matching: query) {
                Text(highlighted(preview, query)).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(4)
            }
            Spacer(minLength: 0)
            RelativeDateText(date: note.modified, alignment: .leading)
        }
        .padding(14)
        .frame(width: GalleryView.tileSide, height: GalleryView.tileSide, alignment: .topLeading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            if let outline { RoundedRectangle(cornerRadius: 16).strokeBorder(outline, lineWidth: 2.5) }
        }
    }
}

private struct NoteRow: View {
    let note: NoteSummary
    /// Drawn around the row like around a tile, so both layouts mark the chosen note the same way.
    let outline: LinearGradient?
    /// The day it goes, when it deletes itself from where it is shown.
    let deletes: Date?
    var query = ""

    var body: some View {
        HStack(spacing: 8) {
            // The label and the pin together at the left, centred on the row's height; no gap when neither shows.
            if note.color != nil || note.pinned || deletes != nil || note.encrypted {
                HStack(spacing: 5) {
                    LabelDot(color: note.color)
                    PinMark(pinned: note.pinned)
                    HourglassMark(deletes: deletes)
                    LockMark(encrypted: note.encrypted)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(highlighted(note.title, query)).font(.leafHeadline).lineLimit(1)
                // A note with nothing under its title keeps the line, empty: every row is as tall as the others
                // (the owner's request of 2026-10-06).
                Text(highlighted(note.preview(matching: query) ?? " ", query))
                    .font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            RelativeDateText(date: note.modified)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassSurface(in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            if let outline { RoundedRectangle(cornerRadius: 12).strokeBorder(outline, lineWidth: 2.5) }
        }
    }
}

/// A note's colour label, as a small dot before its title; nothing when it has none.
private struct LabelDot: View {
    let color: NoteColor?

    var body: some View {
        if let color {
            Circle()
                .fill(color.swatch)
                .frame(width: 9, height: 9)
                .accessibilityLabel(Text(color.label))
        }
    }
}

/// Moves a note into a notebook or out of it, or into a new notebook, in a card over the gallery.
private struct NotebookPickerCard: View {
    let model: GalleryModel
    let note: NoteSummary
    @State private var name = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.18)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    IconTile(systemImage: "folder.fill", colors: Look.Tile.notebook)
                    Text("Move to Notebook").font(.leafHeadline)
                    Spacer()
                    SoftIconButton(
                        systemImage: "xmark", label: "Close", size: Look.IconButtonSize.medium, action: close)
                }
                let here = note.url.deletingLastPathComponent().resolvingSymlinksInPath().path
                VStack(alignment: .leading, spacing: 2) {
                    destination(
                        Text("No Notebook"), icon: "tray.full",
                        isHere: !model.notebooks.contains { $0.resolvingSymlinksInPath().path == here }
                    ) { model.onMoveToNotebook(note, nil) }
                    ForEach(model.notebooks, id: \.self) { notebook in
                        destination(
                            Text(verbatim: notebook.lastPathComponent),
                            icon: model.systemImage(for: .notebook(notebook)),
                            isHere: notebook.resolvingSymlinksInPath().path == here
                        ) { model.onMoveToNotebook(note, notebook) }
                    }
                }
                Divider()
                HStack(spacing: 8) {
                    TextField("New notebook", text: $name)
                        .textFieldStyle(.plain)
                        .onSubmit(create)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 30)
                        .softInset(in: Capsule())
                        .accessibilityLabel(Text("New notebook"))
                        .accessibilityIdentifier("notebookNameField")
                    SoftTextButton(title: "Create and Move", prominent: true, action: create)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("createNotebookButton")
                }
            }
            .font(.leafBody)
            .padding(16)
            .frame(maxWidth: 360)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
            .padding(24)
        }
        .onExitCommand(perform: close)
    }

    private func destination(_ title: Text, icon: String, isHere: Bool, action: @escaping () -> Void) -> some View {
        Button {
            close()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(Look.muted).frame(width: 18, height: 16)  // as in `ChoiceRow`
                title.lineLimit(1)
                Spacer(minLength: 8)
                if isHere {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Look.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftButtonStyle(shape: RoundedRectangle(cornerRadius: 8), raised: false))
        .disabled(isHere)
        .accessibilityIdentifier("notebookDestination")
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        close()
        Task { await model.onCreateNotebook(trimmed, note) }
    }

    private func close() { model.notebookPicker = nil }
}

/// The places the gallery shows, dropping from its button: All Notes, the notebooks, the archive and the trash, then
/// New Notebook…. A notebook's pencil turns its row into a field for a new name, with a small button that deletes it.
/// New Notebook… turns into such a field, empty; once named, the field flies up to the notebook's place in the list
/// and New Notebook… shows again under it (the owner's request of 2026-10-02).
private struct PlacesMenu: View {
    let model: GalleryModel
    /// At least as wide as the button it drops from.
    let minWidth: CGFloat
    let dismiss: () -> Void
    /// A rename ended: the keyboard goes back to the gallery.
    let onDone: () -> Void
    /// Asks whether to delete the notebook.
    let onDelete: (URL) -> Void
    @State private var renaming: URL?
    /// The notebook whose icons are under its rename field: they unfold once the field is there.
    @State private var iconsOf: URL?
    @State private var name = ""
    @FocusState private var naming: Bool
    /// The menu's width before a rename began, kept while the field is shown, so the menu does not narrow.
    @State private var width: CGFloat = 0
    /// The place whose button (a notebook's pencil, the trash's) is under the pointer: its row stays lit around it.
    @State private var accessoryHovered: GalleryModel.Source?
    /// Restore and Empty unfolded under the trash's row by its button.
    @State private var trashActionsShown = false
    /// While New Notebook… is a field, and what is typed there.
    @State private var namingNew = false
    @State private var newName = ""
    /// The notebooks there were as a new one was named, while it is being made: one that appears meanwhile stays out
    /// of the list until the field can fly to it, so it never shows twice.
    @State private var listedBefore: Set<URL>?
    /// The notebook just made, which takes the field's place in the flight.
    @State private var made: URL?
    @Namespace private var rows
    @AppStorage(Preferences.archiveEnabled, store: Preferences.store) private var archiveEnabled = true

    private var editing: Bool { renaming != nil || namingNew }
    private static let flying: AnyHashable = "new"
    /// The icons unfolding under a notebook's name field and folding away again: the rows under them slide along.
    private static let unfold = Animation.snappy(duration: 0.22)
    /// What unfolds under a row (a notebook's icons, the trash's buttons) comes in once the rows under it have mostly
    /// slid out of the way, and goes at once, so the rows slide back over nothing.
    private static let unfolding = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.14).delay(0.08)), removal: .identity)

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            place(.notes)
            ForEach(model.notebooks.filter { listedBefore?.contains($0) ?? true }, id: \.self) { notebook in
                notebookRow(notebook)
                    .matchedGeometryEffect(id: notebook == made ? Self.flying : AnyHashable(notebook), in: rows)
                    .zIndex(notebook == made ? 1 : 0)  // over the rows it passes
                    .transition(notebook == made ? .identity : .opacity)  // whole from the start of its flight
            }
            if archiveEnabled { place(.archive) }
            VStack(spacing: 4) {
                place(.trash)
                if trashActionsShown { trashActions.transition(Self.unfolding) }
            }
            // In the same stack as the rows, so the line is as wide as the widest of them.
            Divider().padding(.horizontal, 8).padding(.vertical, 3)
            // The button stays under the field, unseen, so it is back in its place the moment the field flies off.
            ZStack {
                ChoiceRow(title: Text("New Notebook…"), systemImage: "folder.badge.plus", chosen: false) {
                    renaming = nil
                    iconsOf = nil
                    made = nil
                    newName = ""
                    withAnimation(.easeOut(duration: 0.15)) { namingNew = true }
                    DispatchQueue.main.async { naming = true }  // once the field is there
                }
                .opacity(namingNew ? 0 : 1)
                .allowsHitTesting(!namingNew)
                .accessibilityHidden(namingNew)
                .accessibilityIdentifier("noteMenuItem")
                if namingNew {
                    newRow
                        .matchedGeometryEffect(id: Self.flying, in: rows)
                        .transition(.opacity.animation(.easeOut(duration: 0.12)))
                }
            }
        }
        .padding(6)
        .frame(minWidth: editing ? max(minWidth, width) : minWidth)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            if !editing { width = $0 }
        }
        .pointerStyle(.default)
    }

    /// A place to show, with no check: the chosen one's icon lights up. A notebook's pencil sits at the right end of
    /// its row, inside the row's highlight (the owner's choice of 2026-10-01), and the trash's button in the same place.
    private func place(_ source: GalleryModel.Source) -> some View {
        let notebook: URL? = if case .notebook(let url) = source { url } else { nil }
        let accessory = notebook != nil || source == .trash
        return ChoiceRow(
            title: source.name, systemImage: model.systemImage(for: source), chosen: source == model.source,
            accessoryWidth: accessory ? 14 : 0, lit: accessory && accessoryHovered == source
        ) {
            dismiss()
            model.onSourceChange(source)
        }
        .background {
            // In flight it is a raised tile over the rows it passes, and settles into the menu as it lands.
            if notebook != nil, notebook == made {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Look.softFill)
                    .shadow(color: Look.softShade, radius: 5, x: 1.5, y: 3)
            }
        }
        .overlay(alignment: .trailing) {
            if let notebook {
                SoftIconButton(
                    systemImage: "square.and.pencil", label: "Edit Notebook", size: Look.IconButtonSize.small,
                    bordered: false
                ) {
                    name = notebook.lastPathComponent
                    namingNew = false
                    // The field takes the row's place at once, exactly as tall (see `nameField`); only the icons
                    // unfold under it. Faded into each other, the row and the field left a blank for a moment.
                    renaming = notebook
                    if iconsOf != nil { iconsOf = notebook }  // from another notebook's field: the icons come along
                    accessoryHovered = nil  // the field takes the row's place, so the pointer never leaves the pencil
                    DispatchQueue.main.async {  // once the field is there
                        naming = true
                        withAnimation(Self.unfold) { iconsOf = notebook }
                    }
                }
                .padding(.trailing, 4)
                .onHover { accessoryHovered = $0 ? source : nil }
                .accessibilityIdentifier("renameNotebookButton")
            } else if source == .trash {
                // Pressed in while Restore and Empty show under the row.
                SoftIconButton(
                    systemImage: "ellipsis", label: "Restore or Empty the Trash", size: Look.IconButtonSize.small,
                    bordered: false,
                    staysPressed: trashActionsShown
                ) {
                    withAnimation(Self.unfold) { trashActionsShown.toggle() }
                }
                .padding(.trailing, 4)
                .onHover { accessoryHovered = $0 ? source : nil }
                .accessibilityIdentifier("trashActionsButton")
            }
        }
    }

    /// Restore All and Empty Trash, under the trash's row (the owner's request of 2026-10-14: they stood in the
    /// strip). Each asks first, on the card over the gallery, wherever the gallery is. In Russian Restore is Finder's
    /// "Вернуть": "Восстановить" made the pair wider than the menu.
    private var trashActions: some View {
        HStack(spacing: 8) {
            SoftTextButton(title: "trash-menu.restore") {
                dismiss()
                model.confirmation = .restoreAll
            }
            .accessibilityIdentifier("restoreAllButton")
            SoftTextButton(title: "Empty") {
                dismiss()
                model.confirmation = .emptyTrash
            }
            .accessibilityIdentifier("emptyTrashButton")
        }
        .fixedSize()
        .frame(maxWidth: .infinity)  // centred under the row
        .padding(.bottom, 4)
    }

    /// A notebook's row, or while it is renamed a field in its place: Return renames, Esc leaves the name as it was;
    /// the red bin asks whether to delete the notebook. The icons under the field change the notebook's icon at once.
    private func notebookRow(_ notebook: URL) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if notebook == renaming { nameRow(notebook) } else { place(.notebook(notebook)) }
            if notebook == iconsOf {
                // At their place throughout, faded or not, they showed through the moving rows.
                iconGrid(notebook).transition(Self.unfolding)
            }
        }
        // As wide as the rows were before the rename began: the field and the icons never widen the menu, so it
        // neither grows nor moves left as they come (the owner's report of 2026-10-12).
        .frame(width: notebook == renaming || notebook == iconsOf ? rowWidth : nil)
    }

    /// The rows' width inside the menu's padding, as measured before a rename began; nil until measured.
    private var rowWidth: CGFloat? { width > 12 ? width - 12 : nil }

    private func nameRow(_ notebook: URL) -> some View {
        HStack(spacing: 6) {
            nameField(
                text: $name, systemImage: model.systemImage(for: .notebook(notebook)),
                chosen: model.source == .notebook(notebook), identifier: "notebookRenameField"
            ) {
                rename(notebook)
            } cancel: {
                endRename()
                onDone()
            }
            Button {
                onDelete(notebook)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(width: Look.IconButtonSize.small, height: Look.IconButtonSize.small)  // the pencil's size
                    .contentShape(Circle())
            }
            .buttonStyle(SoftButtonStyle(shape: Circle(), raised: false))
            .pointerStyle(.default)
            .help(Text("Delete Notebook…"))
            .accessibilityLabel(Text("Delete Notebook…"))
            .accessibilityIdentifier("deleteNotebookButton")
            .padding(.trailing, 4)  // where the pencil was, centre on centre
        }
    }

    /// The icons a notebook can show; the chosen one is pressed in. Folder, the first, is the plain one. They spread
    /// over the row's whole width from its left edge, seven to a row (four even rows) or fewer where the menu is
    /// narrower.
    private func iconGrid(_ notebook: URL) -> some View {
        let current = model.systemImage(for: .notebook(notebook))
        let columns = min(7, max(1, Int(((rowWidth ?? 210) + 2) / 28)))  // a 26-point button and a 2-point gap each
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(minimum: 26), spacing: 2), count: columns), spacing: 4
        ) {
            ForEach(GalleryModel.notebookSymbols, id: \.symbol) { choice in
                Button {
                    model.notebookIcons[notebook.lastPathComponent] = choice.symbol == "folder" ? nil : choice.symbol
                } label: {
                    Image(systemName: choice.symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(
                            choice.symbol == current ? AnyShapeStyle(Look.accent) : AnyShapeStyle(Look.muted)
                        )
                        // Picked, the icon takes the accent as the one before gives it up, in place.
                        .animation(.easeInOut(duration: 0.2), value: current)
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(SoftButtonStyle(shape: Circle(), raised: false, staysPressed: choice.symbol == current))
                .pointerStyle(.default)
                .help(Text(choice.label))
                .accessibilityLabel(Text(choice.label))
                .accessibilityAddTraits(choice.symbol == current ? .isSelected : [])
                .accessibilityIdentifier("notebookIconButton")
            }
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Notebook icon"))
    }

    /// New Notebook… as a field: Return makes the notebook, Esc or an empty name turns the field back into the button.
    private var newRow: some View {
        nameField(text: $newName, systemImage: "folder.badge.plus", chosen: false, identifier: "newNotebookField") {
            let trimmed = newName.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return endNewNotebook() }
            guard listedBefore == nil else { return }  // already being made
            listedBefore = Set(model.notebooks)
            Task {
                await model.onCreateNotebook(trimmed, nil)
                // The list's own spelling of the new notebook; none when the name was taken (the field just fades).
                let notebook = model.notebooks.first { !(listedBefore?.contains($0) ?? true) }
                withAnimation(.spring(duration: 0.5, bounce: 0.15)) {
                    listedBefore = nil
                    namingNew = false
                    made = notebook
                } completion: {
                    withAnimation(.easeOut(duration: 0.25)) { made = nil }
                }
                onDone()
            }
        } cancel: {
            endNewNotebook()
        }
        .padding(.trailing, 10)
    }

    private func endNewNotebook() {
        withAnimation(.easeOut(duration: 0.15)) { namingNew = false }
        onDone()
    }

    /// The row's icon and a field for the name where its title is. It stands on the row it replaces, unseen, so it is
    /// exactly as tall and the icon stays where it was: the menu does not move as the field comes and goes.
    private func nameField(
        text: Binding<String>, systemImage: String, chosen: Bool, identifier: String,
        submit: @escaping () -> Void, cancel: @escaping () -> Void
    ) -> some View {
        ZStack(alignment: .leading) {
            // A space, so the unseen title is a line tall.
            ChoiceRow(title: Text(verbatim: " "), systemImage: systemImage, chosen: chosen, accessoryWidth: 0) {}
                .hidden()
            HStack(spacing: 6) {
                InkSymbol(systemImage)  // an icon picked under the field is redrawn in ink
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(chosen ? AnyShapeStyle(Look.accent) : AnyShapeStyle(Look.muted))
                    .frame(width: 18, height: 16)  // as in `ChoiceRow`
                TextField("Notebook name", text: text)
                    .textFieldStyle(.plain)
                    .font(.leafBody)
                    .focused($naming)
                    .onSubmit(submit)
                    .onExitCommand(perform: cancel)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 100, minHeight: 26)  // the rename row fits the narrowest menu
                    .softInset(in: Capsule())
                    .accessibilityLabel(Text("Notebook name"))
                    .accessibilityIdentifier(identifier)
            }
            .padding(.leading, 10)
        }
    }

    /// The field is the notebook's row again at once, and the icons fold away under it: the field no longer waits for
    /// them (the owner's request of 2026-10-13).
    private func endRename() {
        renaming = nil
        withAnimation(Self.unfold) { iconsOf = nil }
    }

    private func rename(_ notebook: URL) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        endRename()
        onDone()
        if !trimmed.isEmpty, trimmed != notebook.lastPathComponent { model.onRenameNotebook(notebook, trimmed) }
    }
}

/// An hourglass beside the pin while the note deletes itself; nothing otherwise.
private struct HourglassMark: View {
    let deletes: Date?

    var body: some View {
        if deletes != nil {
            Image(systemName: "hourglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Look.muted)
                .frame(width: 12)
                .accessibilityHidden(true)
        }
    }
}

/// A lock beside the other marks while the note is encrypted; nothing otherwise.
private struct LockMark: View {
    let encrypted: Bool

    var body: some View {
        if encrypted {
            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Look.muted)
                .frame(width: 12)
                .accessibilityHidden(true)
        }
    }
}

/// The pin beside the colour label; nothing when the note is not pinned.
private struct PinMark: View {
    let pinned: Bool

    var body: some View {
        if pinned {
            Image(systemName: "pin.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 12)
                .accessibilityHidden(true)
        }
    }
}

/// "5 minutes ago" for the last week, then the date. Kept current while it is on screen. A row lines its dates up
/// at the right; a tile starts its date at the left, under the text above it.
struct RelativeDateText: View {
    let date: Date
    var alignment = Alignment.trailing

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            Text(Self.label(for: date, now: timeline.date))
                .font(.leafCaption)
                .foregroundStyle(Look.faint)
                .lineLimit(1)
                .frame(width: 92, alignment: alignment)
        }
    }

    static func label(for date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= 7 * 86_400 else {
            return date.formatted(.relative(presentation: .named))
        }
        let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        return sameYear
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}

/// `text` with every word of `query` in the brand colour.
private func highlighted(_ text: String, _ query: String) -> AttributedString {
    var attributed = AttributedString(text)
    guard !query.isEmpty else { return attributed }
    for word in query.split(whereSeparator: \.isWhitespace).map(String.init) {
        var searched = text.startIndex..<text.endIndex
        while let found = text.range(of: word, options: NoteSummary.matchOptions, range: searched) {
            if let range = Range(found, in: attributed) {
                attributed[range].foregroundColor = Look.accent
                attributed[range].inlinePresentationIntent = .stronglyEmphasized
            }
            searched = found.upperBound..<text.endIndex
            if found.upperBound >= text.endIndex { break }
        }
    }
    return attributed
}

/// The gallery's search field (⌘F): narrows the notes as you type. ↑ ↓ choose, Return opens, Esc closes it.
private struct GallerySearchField: View {
    @Bindable var model: GalleryModel
    /// 240 in the strip; the whole width in the row under it.
    var maxWidth: CGFloat = 240
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Look.muted).accessibilityHidden(true)
            TextField("Search the gallery", text: $model.query)
                .textFieldStyle(.plain)
                .font(.leafBody)
                .focused($focused)
                .onSubmit { model.openSelection() }
                .onKeyPress(.upArrow) {
                    model.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    model.moveSelection(by: 1)
                    return .handled
                }
                .onExitCommand { model.toggleSearch() }
                .accessibilityLabel(Text("Search the gallery"))
                .accessibilityIdentifier("gallerySearchField")
            SoftIconButton(systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, bordered: false) {
                model.toggleSearch()
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(maxWidth: maxWidth, minHeight: 30)
        .softInset(in: Capsule())
        .onAppear { focused = true }
        .onChange(of: model.searchFocusRequest) { focused = true }
        .onChange(of: model.query) { model.update(model.notes) }  // keeps the selection on a note still shown
    }
}

/// Answers a right-click or a Control-click and lets every other event through, so taps, hover and scrolling reach
/// the note under it.
private struct SecondaryClick: NSViewRepresentable {
    let anchor: ViewAnchor
    let action: (CGPoint) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) {
        view.action = action
        anchor.view = view
    }

    final class Catcher: NSView {
        var action: (CGPoint) -> Void = { _ in }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let secondary =
                event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action(event.locationInWindow) }
        override func mouseDown(with event: NSEvent) { action(event.locationInWindow) }
    }
}
