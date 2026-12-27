// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import KeyboardShortcuts
import LeafCore
import SwiftUI

/// The gallery: the notes of one place (All Notes, a notebook, the archive or the trash) as tiles or rows, under the
/// strip that sorts, filters and searches them, with their menus and the cards that ask before a large change.
struct GalleryView: View {
    /// The menus that drop from the strip's buttons.
    private enum MenuKind {
        case sort
        case source
        case filter
    }

    /// A round button of the strip that opens one of its menus: pressed in while the menu is open, and measured, so
    /// the menu drops from it.
    private struct MenuButton: View {
        let kind: MenuKind
        let systemImage: String
        let label: LocalizedStringKey
        var tint: Color?
        @Binding var openMenu: MenuKind?
        @Binding var anchors: [MenuKind: CGRect]
        /// Before the menu opens or closes: a note's menu closes.
        let onToggle: () -> Void

        var body: some View {
            SoftIconButton(systemImage: systemImage, label: label, tint: tint, staysPressed: openMenu == kind) {
                onToggle()
                openMenu = openMenu == kind ? nil : kind
            }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named(GalleryView.space))
            } action: {
                anchors[kind] = $0
            }
        }
    }

    private struct ItemMenu {
        /// The note or stack it is for, outlined while it is open.
        let target: URL
        let opening = UUID()
        let items: [ActionMenu.Item]
        /// A note's colour label, chosen above the actions.
        var colorLabel: (current: NoteColor?, onChoose: (NoteColor?) -> Void)?
        let point: CGPoint
        let room: CGSize
    }

    /// The strip at full size: its padding, six round buttons, the place capsule at its usual 222 points with its name,
    /// and the gaps. It is the sheet's narrowest, so no button in the strip changes size as the sheet narrows (the
    /// owner's request, 2026-10-13: they shrank, and the capsule lost its name). Settings left the strip on
    /// 2026-10-14, and the sheet kept its narrowest: five buttons leave 38 points to spare. The search field needs 150
    /// more to show what is typed; without that room it stands under the strip.
    nonisolated static let toolbarMinimum: CGFloat = 490

    private static let searchMinimum: CGFloat = 158

    /// Tiles keep their size, square, whatever the sheet's width: a resize only changes how many fit in a row.
    nonisolated static let tileSide: CGFloat = 160

    /// The place capsule's width, in points.
    private static let placeWidth: CGFloat = 222

    /// The gallery's coordinate space, in which the strip's buttons say where their menus drop from.
    nonisolated private static let space = "gallery"

    /// Between tiles, rows and the gallery's edges, in points.
    nonisolated private static let spacing = Look.Space.xl

    /// The strip's round buttons.
    private static let buttonSize = Look.IconButtonSize.large

    private static let sortChoices: [ChoiceMenu<NoteSortOrder>.Choice] = [
        .init(value: .modified, label: "Last Edited", systemImage: "clock.arrow.circlepath"),
        .init(value: .created, label: "Date Created", systemImage: "calendar"),
        .init(value: .title, label: "Title, A to Z", systemImage: "textformat"),
    ]

    private static let filterChoices: [ChoiceMenu<GalleryModel.Filter>.Choice] =
        [
            .init(value: .all, label: "All", systemImage: "circle.grid.2x2"),
            .init(value: .pinned, label: "Pinned", systemImage: "pin.fill"),
        ]
        + NoteColor.allCases.map {
            .init(value: .color($0), label: $0.label, systemImage: "circle.fill", tint: $0.swatch)
        }

    /// How far a new place's notes rise into view, in points.
    private static let placeRise: CGFloat = 10

    /// How long the last place fades alone before the new one comes in, in seconds: a third of its fade, so the two
    /// overlap briefly.
    private static let placeHandOver: TimeInterval = 0.05
    /// A place switch, a hand-over (DS-2.15): the last place's notes start fading out at once, ease out, and while they
    /// fade the new place's rise into view with a fade, snappy. 0.27 s in all, and never an empty frame between them.
    private static let placeSwitch = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .offset(y: placeRise))
            .animation(.snappy(duration: Look.Motion.standard).delay(placeHandOver)),
        removal: .opacity.animation(.easeOut(duration: Look.Motion.quick)))

    /// The notes moving to their new places, coming and going, as the sort or the filter changes (DS-2.15).
    private static let reorder = Animation.snappy(duration: Look.Motion.slow)
    /// How small a note gets as the filter takes it away.
    private static let leavingScale = 0.85

    /// The notes, the choices and what each action does.
    @Bindable var model: GalleryModel

    @State private var openMenu: MenuKind?

    /// The menu a right-click on a note or a stack opened: its actions, where, in the gallery's coordinates, and the
    /// gallery's size then. The size is taken at the click rather than kept up to date: state that changed with
    /// every point of a resize made the whole gallery draw itself again each time.
    @State private var itemMenu: ItemMenu?

    /// Whether deleting a notebook keeps its notes, in All Notes; the card's first choice.
    @State private var keepsNotebookNotes = true

    /// The gallery's own AppKit view, to turn a click's window position into the gallery's coordinates.
    @State private var anchor = ViewAnchor()

    @State private var menuAnchors: [MenuKind: CGRect] = [:]

    /// Clicks and scrolls while a menu is open, handled the way a Mac menu does.
    @State private var menuEvents = MenuEvents()

    /// The search field stands under the strip when the sheet is too narrow for it beside the strip's buttons.
    /// Squeezed in, it lost its text and pushed the buttons past the edge.
    @State private var isSearchBelow = false

    @FocusState private var isFocused: Bool

    @AppStorage(Preferences.archiveEnabled, store: Preferences.store)
    private var isArchiveEnabled = Preferences.isArchiveEnabledByDefault
    @AppStorage(Preferences.trashDays, store: Preferences.store) private var trashDays = Preferences.defaultTrashDays

    var body: some View {
        let needed = Self.toolbarMinimum + (model.isSearching ? Self.searchMinimum : 0)
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                toolbar
                if isSearchBelow, model.isSearching {
                    GallerySearchField(model: model, maxWidth: .infinity)
                        .padding(.horizontal, Self.spacing)
                        .padding(.top, Look.Space.m)
                }
                // A place's notes come in as one, rising a little into view as the last place's fade; the strip's name
                // and width move with them (the stack's animation on `source`, below), so a switch reads as one step,
                // and a quick one.
                ZStack {
                    places
                        // The notes glide to their new places, come and go, as the sort or the filter changes.
                        .animation(Self.reorder, value: model.sortOrder)
                        .animation(Self.reorder, value: model.filter)
                        .id(model.source)
                        .transition(Self.placeSwitch)
                }
            }
            .animation(.snappy(duration: Look.Motion.standard), value: model.source)
            // One card at a time: over the stack's own, Esc closed the stack and left the question about its notes.
            if let choice = model.stackChoice, model.confirmation == nil {
                StackCardView(model: model, choice: choice).zIndex(3)
            }
            confirmationCard.zIndex(4)
            if let picker = model.notebookPicker {
                NotebookPickerView(model: model, note: picker.note).zIndex(4)
            }
        }
        // A yes or no, not the width itself: state that changed with every point of a resize redrew the gallery.
        .onGeometryChange(for: Bool.self) {
            $0.size.width < needed
        } action: {
            isSearchBelow = $0
        }
        // Menus float over the gallery as overlays: laid out as children of the stack, a menu flipped to the left
        // of the pointer widened the whole gallery and shifted it sideways.
        // A new menu, or a note's menu opened again at another note, comes in anew rather than jumping there.
        .overlay(alignment: .topLeading) {
            dropdown
            rightClickMenu
        }
        .coordinateSpace(.named(Self.space))
        .background(AnchorView(anchor: anchor))
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        // On the next pass: asked at once, AppKit hands the keyboard to the first key view instead (CV-11.6).
        .onAppear { DispatchQueue.main.async { isFocused = true } }
        .onChange(of: model.focusRequest) { isFocused = true }
        // Every card opens from a click or a key on the gallery, which then has the keyboard; a field on the card
        // takes it, and once the card closes the gallery has it again, on the next pass, once that field is gone
        // (CV-11.6): its arrows and Return did nothing until a click. `isFocused` is not asked first: it still says
        // true as the card closes, until the field lets go.
        .onChange(of: model.isCardOpen) { _, isOpen in
            if !isOpen { DispatchQueue.main.async { isFocused = true } }
        }
        // Menus and cards close as the sheet hides, and as another screen takes the gallery's place: the gallery
        // comes back without what floated on it, which could act on notes that have changed since.
        .onReceive(NotificationCenter.default.publisher(for: .sheetDidHide)) { _ in closeOverlays() }
        .onKeyPress(keys: [.delete], phases: .down) { press in
            // Only a selection that shows: an unseen one would send the note opened last to the trash.
            guard !model.isCardOpen, !isMenuOpen, model.isSelectionShown, press.modifiers.contains(.command) else {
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
            guard !model.isCardOpen, !isMenuOpen else { return .ignored }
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
                model.onDismiss()
            }
        }
        // The search field goes, and the keyboard with it, which its Esc, its × and ⌘F give back to the notes.
        .onChange(of: model.isSearching) { _, isSearching in
            if !isSearching, !model.isCardOpen { DispatchQueue.main.async { isFocused = true } }
        }
        .onChange(of: model.filter) { model.update(model.notes) }  // keeps the selection on a note still shown
        .onChange(of: isMenuOpen) { _, isOpen in
            model.isMenuOpen = isOpen
            if isOpen { menuEvents.start(decide) } else { menuEvents.stop() }
        }
        .onDisappear {
            closeOverlays()
            model.isMenuOpen = false  // the change above never comes once the view is gone
            menuEvents.stop()
        }
    }

    // MARK: Notes

    /// The place's notes and stacks, or its empty card.
    @ViewBuilder
    private var places: some View {
        if model.sortedNotes.isEmpty, model.shownStacks.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    content
                        .padding(Self.spacing)
                        // The sheet's width, never the content's: measured from a grid that had grown wider than a
                        // narrowing sheet, the columns never came down, and the grid slid past both edges. The grid
                        // keeps to the left; what is one step behind goes right.
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                        // Measured inside, so a scroll bar that takes room leaves fewer columns.
                        .onGeometryChange(for: Int.self) {
                            max(1, Int(($0.size.width - Self.spacing) / (Self.tileSide + Self.spacing)))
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

    /// The notes and stacks, as tiles or as rows.
    @ViewBuilder
    private var content: some View {
        let notes = model.sortedNotes
        switch model.layout {
        case .grid:
            // As many fixed columns as fit, from the left: a wider sheet adds a column once there is room for it.
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(Self.tileSide), spacing: Self.spacing), count: model.columns),
                spacing: Self.spacing
            ) {
                ForEach(model.shownStacks) { stack in
                    item(stack) { StackTile(stack: stack, outline: outline(stack.id)) }
                }
                ForEach(notes) { note in
                    item(note) { NoteTile(note: note, outline: outline(note.url), deletes: goes(note), query: query) }
                        .transition(filtered)
                }
            }
            // As wide as its columns, not the gallery: a grid fills the width it is offered and centres fixed columns
            // in it, so the tiles moved with every resize, and a column count one step behind a shrinking sheet
            // pushed past both edges. Now the frame around it keeps it at the left.
            .fixedSize(horizontal: true, vertical: false)
        case .list:
            LazyVStack(spacing: Look.Space.m) {
                ForEach(model.shownStacks) { stack in
                    item(stack) { StackRow(stack: stack, outline: outline(stack.id)) }
                }
                ForEach(notes) { note in
                    item(note) { NoteRow(note: note, outline: outline(note.url), deletes: goes(note), query: query) }
                        .transition(filtered)
                }
            }
        }
    }

    /// How a note leaves or comes back as the filter changes: it fades and shrinks a little, while the others glide
    /// into their new places.
    private var filtered: AnyTransition { .opacity.combined(with: .scale(scale: Self.leavingScale)) }

    /// The outline, in the accent picked in Settings: around the note or stack whose right-click menu is open, or else
    /// around the selection once it was chosen with the arrows; nil for every other one. Read from the open menu, not
    /// kept: however the menu closes, the outline goes with it (the owner's report, 2026-10-12, when a right-click
    /// set the selection's outline and nothing took it away).
    private func outline(_ url: URL) -> LinearGradient? {
        let outlined = itemMenu.map { $0.target == url } ?? (url == model.selection && model.isSelectionShown)
        return outlined ? Look.brand : nil
    }

    /// The words to highlight in the notes, if the gallery is being searched.
    private var query: String { model.isSearching ? model.query : "" }

    /// A note's tile or row as a gallery item: its click, its menu and what VoiceOver hears.
    private func item<Tile: View>(_ note: NoteSummary, @ViewBuilder tile: () -> Tile) -> GalleryItem<Tile> {
        let actions = actions(for: note)
        let hasLabels = model.source != .trash && model.source != .archive
        let onMenu = { (windowPoint: CGPoint) in
            openItemMenu(
                at: windowPoint, for: note.url, actions: actions,
                colorLabel: hasLabels ? (note.color, { model.onSetColor(note, $0) }) : nil)
        }
        return GalleryItem(
            url: note.url, model: model, actions: actions,
            cornerRadius: model.layout == .grid ? Look.Radius.large : Look.Radius.medium,
            isSelected: outline(note.url) != nil, identifier: "noteTile", label: Text(verbatim: note.title),
            value: spokenValue(of: note), onMenu: onMenu, content: tile)
    }

    /// The pin, the colour label and the hourglass are marks VoiceOver does not see, so their meaning goes before the
    /// text (audit A11Y-2): "Pinned, Green, milk bread".
    private func spokenValue(of note: NoteSummary) -> Text {
        var value = Text(verbatim: note.preview)
        func put(_ mark: Text) {
            value = Text(
                "\(mark), \(value)",
                comment:
                    "Two things VoiceOver says in a row: a state or a mark, then what follows (Pinned, the text), or what a shortcut does, then its keys"
            )
        }
        if let deletes = goes(note) {
            put(Text("Goes to the trash on \(deletes, format: .dateTime.day().month(.wide))"))
        }
        if note.isEncrypted { put(Text("Encrypted")) }
        if let color = note.color { put(Text(color.label)) }
        if note.isPinned { put(Text("Pinned")) }
        return value
    }

    /// The day a self-deleting note goes, where it can: never when pinned, nor from the archive or the trash.
    private func goes(_ note: NoteSummary) -> Date? {
        note.isPinned || model.source == .archive || model.source == .trash ? nil : note.deletes
    }

    /// A stack's tile or row as a gallery item.
    private func item<Tile: View>(_ stack: GalleryModel.Stack, @ViewBuilder tile: () -> Tile) -> GalleryItem<Tile> {
        let actions = actions(for: stack)
        let onMenu = { (windowPoint: CGPoint) in openItemMenu(at: windowPoint, for: stack.id, actions: actions) }
        return GalleryItem(
            url: stack.id, model: model, actions: actions,
            cornerRadius: model.layout == .grid ? Look.Radius.large : Look.Radius.medium,
            isSelected: outline(stack.id) != nil, identifier: "stackTile", label: Text(verbatim: stack.stack.name),
            value: Text("\(stack.notes.count) notes"), onMenu: onMenu, content: tile)
    }

    private var emptyState: some View {
        // Notes the search or the filter hides are not missing ones: "The trash is empty" said they were gone.
        let hasNotes = !model.notes.isEmpty || !model.stacks.isEmpty
        // The shortcut as set; without one, the line that names it goes.
        let newNote = KeyboardShortcuts.getShortcut(for: .sheetNewNote)?.description
        let archive = KeyboardShortcuts.getShortcut(for: .sheetArchive)?.description
        let (systemImage, colors, title, detail): (String, [Color], LocalizedStringKey, LocalizedStringKey?) =
            switch model.source {
            case .notes: ("note.text", Look.Tile.notes, "No notes yet", newNote.map { "Press \($0) to write one." })
            case .notebook:
                (
                    "folder.fill", Look.Tile.notebook, "This notebook is empty",
                    newNote.map { "Press \($0) to write a note in it." }
                )
            case .archive:
                (
                    "archivebox.fill", Look.Tile.archive, "The archive is empty",
                    archive.map { "Press \($0) in a note to archive it." }
                )
            case .trash:
                // Red like the cards that delete, whatever the accent (the owner's request, 2026-10-06).
                (
                    "trash.fill", Look.Tile.trash, "The trash is empty",
                    trashDays > 0
                        ? "Deleted notes wait here for \(trashDays) days."
                        : "Deleted notes wait here until you delete them."
                )
            }
        return EmptyState(
            systemImage: systemImage, colors: colors, title: Text(hasNotes ? "No matching notes" : title),
            detail: hasNotes ? nil : detail.map { Text($0) })
    }

    private func move(_ gridStep: Int, inList listStep: Int) -> KeyPress.Result {
        guard !model.isCardOpen, !isMenuOpen else { return .ignored }  // the arrows move the caret in a notebook's name
        let step = model.layout == .grid ? gridStep : listStep
        guard step != 0 else { return .ignored }
        model.moveSelection(by: step)
        return .handled
    }

    // MARK: Toolbar

    private var toolbar: some View {
        SheetToolbar(onBackgroundTap: closeMenu) {
            // One button: its icon shows the current layout, a click switches to the other one.
            SoftIconButton(
                systemImage: model.layout == .grid ? "square.grid.2x2" : "list.bullet",
                label: model.layout == .grid ? "Grid" : "List", size: Self.buttonSize
            ) {
                closeMenu()
                model.layout = model.layout == .grid ? .list : .grid
            }
            // Named for what it does, the layout in view as its value: VoiceOver said "Grid", and a press gave a list.
            .accessibilityLabel(Text("Layout"))
            .accessibilityValue(Text(model.layout == .grid ? "Grid" : "List"))
            .accessibilityIdentifier("layoutButton")
            // The sort order's own icon, redrawn in ink as another is chosen.
            MenuButton(
                kind: .sort,
                systemImage: Self.sortChoices.first { $0.value == model.sortOrder }?.systemImage ?? "calendar",
                label: "Sort by", openMenu: $openMenu, anchors: $menuAnchors
            ) { itemMenu = nil }
            .accessibilityValue(
                Self.sortChoices.first { $0.value == model.sortOrder }.map { Text($0.label) } ?? Text(verbatim: "")
            )
            .accessibilityIdentifier("sortButton")
            filterButton
            sourceButton
            if model.isSearching, !isSearchBelow {
                GallerySearchField(model: model)
            }
            Spacer()
            // Search in plain sight, not only behind ⌘F (the owner's request, 2026-10-06).
            SoftIconButton(
                systemImage: "magnifyingglass", label: "Search", size: Self.buttonSize, staysPressed: model.isSearching
            ) {
                closeMenu()
                model.toggleSearch()
            }
            .accessibilityIdentifier("gallerySearchButton")
            // A new note in the notebook in view, as ⌘N makes one; at the far right, where Settings were until the
            // menu bar alone kept them (the owner's request, 2026-10-14).
            SoftIconButton(systemImage: "square.and.pencil", label: "New Note", size: Self.buttonSize) {
                closeMenu()
                model.onNewNote()
            }
            .accessibilityIdentifier("galleryNewNoteButton")
        }
    }

    /// The place in view, as a long capsule: its icon and its name. Its menu drops straight down from it, the
    /// same rows of icon and name.
    private var sourceButton: some View {
        Button {
            itemMenu = nil
            openMenu = openMenu == .source ? nil : .source
        } label: {
            DropdownLabel(
                systemImage: model.systemImage(for: model.source), title: model.source.name,
                isOpen: openMenu == .source, width: Self.placeWidth)
        }
        .buttonStyle(SoftButtonStyle(shape: Capsule(), staysPressed: openMenu == .source))
        .pointerStyle(.default)
        .layoutPriority(1)  // it keeps its width while the space beside it shrinks; in a narrow sheet it gives way too
        .help(Text("Show"))
        .accessibilityLabel(Text("Show"))
        .accessibilityValue(model.source.name)
        .accessibilityIdentifier("sourceButton")
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.space))
        } action: {
            menuAnchors[.source] = $0
        }
    }

    /// The filter in view by its icon alone, round like the buttons beside it, in the colour of its label (the owner's
    /// request, 2026-10-13). Another icon is redrawn in ink; from one label to another, only the colour changes, and it
    /// blends into the next.
    private var filterButton: some View {
        let current = Self.filterChoices.first { $0.value == model.filter } ?? Self.filterChoices[0]
        return MenuButton(
            kind: .filter, systemImage: current.systemImage, label: "Show only", tint: current.tint ?? Look.accent,
            openMenu: $openMenu, anchors: $menuAnchors
        ) { itemMenu = nil }
        .accessibilityValue(Text(current.label))
        .accessibilityIdentifier("filterButton")
    }

    // MARK: Menus

    private var isMenuOpen: Bool { openMenu != nil || itemMenu != nil }

    /// What a click or a scroll does while a menu is open, like a Mac menu: the menu's own rows get their clicks; a
    /// right-click or Control-click elsewhere closes it and goes on, so a note under it opens its own menu; a scroll
    /// closes it and scrolls; a click on the notes only closes it. The toolbar closes the menu itself, or its button
    /// toggles it. Answers whether the event goes on.
    private func decide(_ event: MenuEvents.Event) -> Bool {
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
            let x = point.x + size.width + Look.Space.m > itemMenu.room.width ? point.x - size.width : point.x
            let y = point.y - Self.lift(at: point.y, height: size.height, room: itemMenu.room.height)
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
        if let openMenu, let anchor = menuAnchors[openMenu] {
            return CGRect(
                origin: CGPoint(
                    x: DropdownMenus.x(under: anchor, width: size.width, room: galleryWidth),
                    y: anchor.maxY + Look.Space.s),
                size: size)
        }
        return .zero
    }

    /// The gallery's width, as AppKit last laid it out.
    private var galleryWidth: CGFloat { anchor.view?.bounds.width ?? .infinity }

    /// The gallery's height, likewise.
    private var galleryHeight: CGFloat { anchor.view?.bounds.height ?? .infinity }

    private func closeOverlays() {
        closeMenu()
        model.closeCards()
    }

    /// Clicking the strip next to the buttons closes an open menu, like clicking the notes below it does.
    private func closeMenu() {
        openMenu = nil
        itemMenu = nil
    }

    /// The open menu of the strip: a plain panel under its button, drawn inside the sheet, closed by a click anywhere
    /// else. A new menu comes in anew rather than jumping there.
    @ViewBuilder
    private var dropdown: some View {
        if let kind = openMenu {
            let anchor = menuAnchors[kind] ?? .zero
            let room = galleryWidth
            let height = galleryHeight - anchor.maxY - Look.Space.s - Look.Space.m
            ZStack(alignment: .topLeading) {
                Group {
                    switch kind {
                    case .sort:
                        MenuPanel(title: Text("Sort notes by"), maxHeight: height) {
                            ChoiceMenu(choices: Self.sortChoices, selection: $model.sortOrder) { openMenu = nil }
                        }
                    case .source:
                        PlacesMenu(model: model, minWidth: anchor.width, maxHeight: height) {
                            openMenu = nil
                        } onDone: {
                            isFocused = true
                        } onDelete: { notebook in
                            openMenu = nil
                            keepsNotebookNotes = true
                            model.confirmation = .deleteNotebook(notebook)
                        }
                    case .filter:
                        MenuPanel(title: Text("Show only"), maxHeight: height) {
                            ChoiceMenu(choices: Self.filterChoices, selection: $model.filter) { openMenu = nil }
                        }
                    }
                }
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: {
                    menuEvents.menuSize = $0
                }
                .alignmentGuide(.leading) {
                    anchor.minX - DropdownMenus.x(under: anchor, width: $0.width, room: room)
                }
                .offset(x: anchor.minX, y: anchor.maxY + Look.Space.s)
                // A frame the gallery's size places the menu by the guide above: moved left to stay inside.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .id(kind)
            .transition(Look.Motion.menu)
        }
    }

    /// A note's or a stack's right-click menu: opens at the pointer, and to its left or above it where the gallery has
    /// no room, like a Mac menu. The alignment guides know the menu's size in its first frame, so it never jumps into
    /// place. Opened again at another note, it comes in anew.
    @ViewBuilder
    private var rightClickMenu: some View {
        if let menu = itemMenu {
            let (point, room) = (menu.point, menu.room)
            MenuPanel(maxHeight: room.height - 2 * Look.Space.m) {
                ActionMenu(items: menu.items, colorLabel: menu.colorLabel, onDismiss: closeMenu)
            }
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                menuEvents.menuSize = $0
            }
            .alignmentGuide(.leading) { point.x + $0.width + Look.Space.m > room.width ? $0.width : 0 }
            .alignmentGuide(.top) { Self.lift(at: point.y, height: $0.height, room: room.height) }
            .offset(x: point.x, y: point.y)
            // A frame the gallery's size places the menu by the guides above: left of the pointer, or moved up.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .id(menu.opening)
            .transition(Look.Motion.menu)
        }
    }

    /// How far a menu opened at `y` moves up: too low to fit, just enough to end at the bottom edge, as a Mac menu
    /// does, rather than opening above the pointer; never past the top.
    nonisolated private static func lift(at y: CGFloat, height: CGFloat, room: CGFloat) -> CGFloat {
        max(0, min(y + height + Look.Space.m - room, y - Look.Space.m))
    }

    /// The selection stays as it was: the menu acts on its own note, and the arrows go on from where they were.
    private func openItemMenu(
        at windowPoint: CGPoint, for url: URL, actions: [ActionMenu.Item],
        colorLabel: (current: NoteColor?, onChoose: (NoteColor?) -> Void)? = nil
    ) {
        guard let view = anchor.view else { return }
        openMenu = nil
        itemMenu = ItemMenu(
            target: url, items: actions, colorLabel: colorLabel, point: view.convert(windowPoint, from: nil),
            room: view.bounds.size)
    }

    // A note's and a stack's menus say each action in a word or two (the owner's request, 2026-10-06): what they
    // do is the same as the File menu's longer names.
    /// What can be done with a stack in the trash: the same list in its menu and for VoiceOver.
    private func actions(for stack: GalleryModel.Stack) -> [ActionMenu.Item] {
        [
            .init(title: "trash.restore", systemImage: "arrow.uturn.backward") { model.onRestoreStack(stack.stack) },
            .init(title: "Restore Some…", systemImage: "checklist") { model.openStack(stack) },
            .init(title: "Delete Forever…", systemImage: "xmark.bin", isDestructive: true, startsGroup: true) {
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
        let finder = ActionMenu.Item(title: "Show in Finder", systemImage: Look.Symbol.finder) {
            model.onShowInFinder(note)
        }
        let trash = ActionMenu.Item(title: "Delete", systemImage: "trash", isDestructive: true, startsGroup: true) {
            model.onTrash(note)
        }
        switch model.source {
        case .notes, .notebook:
            let archive: [ActionMenu.Item] =
                isArchiveEnabled
                ? [.init(title: "note-menu.archive", systemImage: "archivebox") { model.onArchive(note) }] : []
            // An encrypted note never goes to its own window: only the sheet, which locks it as it hides.
            let sticky: [ActionMenu.Item] =
                note.isEncrypted
                ? [] : [.init(title: "Sticky Note", systemImage: "note.text") { model.onOpenInWindow(note) }]
            return [open] + sticky + [
                note.isPinned
                    ? .init(title: "Unpin", systemImage: "pin.slash") { model.onTogglePin(note) }
                    : .init(title: "Pin", systemImage: "pin") { model.onTogglePin(note) },
                .init(title: "Move to…", systemImage: Look.Symbol.moveToNotebook) {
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
                .init(title: "trash.restore", systemImage: "arrow.uturn.backward") {
                    model.onRestoreNotes([note], true)
                },
                .init(title: "Delete Forever…", systemImage: "xmark.bin", isDestructive: true, startsGroup: true) {
                    model.confirmation = .deleteForever([note])
                },
            ]
        }
    }

    // MARK: Cards

    /// Asks before anything is deleted, or everything in the trash put back. A notebook's card also asks what becomes
    /// of its notes.
    @ViewBuilder
    private var confirmationCard: some View {
        if let confirmation = model.confirmation {
            let asked = question(confirmation)
            let restores = asked.restores
            OverlayCard(
                kind: .question, systemImage: restores ? "arrow.uturn.backward" : "trash.fill",
                colors: restores ? Look.Tile.accent : Look.Tile.trash, title: asked.title, detail: asked.detail,
                onCancel: dismissConfirmation
            ) {
                if case .deleteNotebook = confirmation {
                    VStack(alignment: .leading, spacing: Look.Space.xxs) {
                        NotebookChoice(
                            keeps: true, title: "Only the notebook", detail: "Its notes move to All Notes.",
                            keepsNotes: $keepsNotebookNotes)
                        NotebookChoice(
                            keeps: false, title: "The notebook and its notes",
                            detail: "They go to the trash together, and can be restored.",
                            keepsNotes: $keepsNotebookNotes)
                    }
                }
            } actions: {
                SoftTextButton(
                    title: restores ? "Restore All" : "Delete", isProminent: restores,
                    role: restores ? nil : .destructive
                ) {
                    model.confirmation = nil
                    asked.action()
                }
                // Return only for what can be undone: Restore All, never a deletion (DS-3.7).
                .keyboardShortcut(restores ? .defaultAction : nil)
                .accessibilityIdentifier(restores ? "confirmRestoreButton" : "confirmDeleteButton")
            }
        }
    }

    /// The question card's words, what its action does, and whether it puts notes back rather than deleting.
    private func question(
        _ confirmation: GalleryModel.Confirmation
    ) -> (title: Text, detail: Text?, action: () -> Void, restores: Bool) {
        let (title, detail, action): (Text, Text?, () -> Void) =
            switch confirmation {
            case .deleteForever(let notes):
                (
                    notes.count == 1 ? Text("Delete this note forever?") : Text("Delete \(notes.count) notes forever?"),
                    Text("This cannot be undone."),
                    {
                        model.stackChoice = nil
                        model.onDeleteForever(notes)
                    }
                )
            case .deleteStack(let stack):
                (
                    Text("Delete “\(stack.name)” and its notes forever?"), Text("This cannot be undone."),
                    { model.onDeleteStack(stack) }
                )
            case .emptyTrash:
                (Text("Delete everything in the trash forever?"), Text("This cannot be undone."), model.onEmptyTrash)
            case .restoreAll:
                (
                    Text("Restore everything in the trash?"),
                    Text("Each note goes back to All Notes, and a notebook’s notes into their notebook."),
                    model.onRestoreAll
                )
            case .deleteNotebook(let notebook):
                (
                    Text("Delete the notebook “\(notebook.lastPathComponent)”?"), nil,
                    { model.onDeleteNotebook(notebook, keepsNotebookNotes) }
                )
            }
        let restores = if case .restoreAll = confirmation { true } else { false }
        return (title, detail, action, restores)
    }

    private func dismissConfirmation() { model.confirmation = nil }
}

/// One of the two answers when a notebook is deleted, with a round check: whether its notes stay, in All Notes.
private struct NotebookChoice: View {
    /// Whether this answer keeps the notes.
    let keeps: Bool
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    /// The card's choice: whether the notes stay.
    @Binding var keepsNotes: Bool

    var body: some View {
        RoundCheck(title: Text(title), detail: Text(detail), state: keepsNotes == keeps ? .all : .none) {
            keepsNotes = keeps
        }
        .accessibilityIdentifier(keeps ? "keepNotesChoice" : "trashNotesChoice")
    }
}

/// A tile or a row of the gallery, a note's or a stack's: it opens on a click, shows its menu on a right-click, and is
/// one element for VoiceOver.
private struct GalleryItem<Content: View>: View {
    let url: URL
    let model: GalleryModel
    let actions: [ActionMenu.Item]
    /// The tile's or the row's corners, for the press.
    let cornerRadius: CGFloat
    /// Outlined: VoiceOver hears it as selected.
    let isSelected: Bool
    let identifier: String
    let label: Text
    let value: Text
    /// A right-click or Control-click, at this window position.
    let onMenu: (CGPoint) -> Void
    @ViewBuilder let content: Content
    /// The view that catches the right-click, whose centre is where VoiceOver's Show Menu opens the menu.
    @State private var catcher = ViewAnchor()

    var body: some View {
        Button(action: open) {
            content.contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(PressInStyle(cornerRadius: cornerRadius))
        .id(url)
        .overlay { AnchorView(anchor: catcher, onSecondaryClick: onMenu) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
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
                ? [(item.title, item.action)]
                : item.unfolds.map {
                    let name = Text(
                        "\(item.title): \($0.title)",
                        comment:
                            "A VoiceOver action: an item and one of its choices (Delete When Unused: After a Week)"
                    )
                    return (name, $0.action)
                }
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
        VStack(alignment: .leading, spacing: Look.Space.s) {
            // The label and the pin together in the top left corner, on the title's first line.
            HStack(alignment: .firstTextBaseline, spacing: Look.Space.s) {
                LabelDot(color: note.color)
                if note.isPinned { TileMark(systemImage: "pin.fill", tint: Look.pin) }
                if deletes != nil { TileMark(systemImage: "hourglass") }  // while the note deletes itself
                if note.isEncrypted { TileMark(systemImage: "lock.fill") }
                Text(highlighted(note.title, query)).font(.leafHeadline).lineLimit(2)
            }
            if let preview = note.preview(matching: query) {
                Text(highlighted(preview, query)).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(4)
            }
            Spacer(minLength: 0)
            RelativeDateText(date: note.modified, alignment: .leading)
        }
        .padding(Look.Space.xl)
        .frame(width: GalleryView.tileSide, height: GalleryView.tileSide, alignment: .topLeading)
        .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.large))
        .overlay {
            if let outline {
                RoundedRectangle(cornerRadius: Look.Radius.large).strokeBorder(outline, lineWidth: Look.Stroke.ring)
            }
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
        HStack(spacing: Look.Space.m) {
            // The label and the pin together at the left, centred on the row's height; no gap when neither shows.
            if note.color != nil || note.isPinned || deletes != nil || note.isEncrypted {
                HStack(spacing: Look.Space.s) {
                    LabelDot(color: note.color)
                    if note.isPinned { TileMark(systemImage: "pin.fill", tint: Look.pin) }
                    if deletes != nil { TileMark(systemImage: "hourglass") }  // while the note deletes itself
                    if note.isEncrypted { TileMark(systemImage: "lock.fill") }
                }
            }
            VStack(alignment: .leading, spacing: Look.Space.xxs) {
                Text(highlighted(note.title, query)).font(.leafHeadline).lineLimit(1)
                // A note with nothing under its title keeps the line, empty: every row is as tall as the others
                // (the owner's request, 2026-10-06).
                Text(highlighted(note.preview(matching: query) ?? " ", query))
                    .font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
            }
            Spacer(minLength: Look.Space.m)
            RelativeDateText(date: note.modified)
        }
        .padding(.horizontal, Look.Space.xl)
        .padding(.vertical, Look.Space.l)
        .glassSurface(in: RoundedRectangle(cornerRadius: Look.Radius.medium))
        .overlay {
            if let outline {
                RoundedRectangle(cornerRadius: Look.Radius.medium).strokeBorder(outline, lineWidth: Look.Stroke.ring)
            }
        }
    }
}

/// A note's colour label, as a small dot before its title; nothing when it has none.
private struct LabelDot: View {
    /// The dot's side, in points.
    private static let side: CGFloat = 9

    let color: NoteColor?

    var body: some View {
        if let color {
            Circle()
                .fill(color.swatch)
                .frame(width: Self.side, height: Self.side)
                .accessibilityLabel(Text(color.label))
        }
    }
}

/// Moves a note into a notebook or out of it, or into a new notebook, in a card over the gallery.
private struct NotebookPickerView: View {
    /// A place to move the note to, as a menu row on the card (DS-3.4); the one it is in is checked and does nothing.
    private struct Destination: View {
        let title: Text
        let systemImage: String
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            MenuRow(title: title, systemImage: systemImage, isSelected: isSelected, action: action)
                .disabled(isSelected)
                .accessibilityIdentifier("notebookDestination")
        }
    }

    /// The places' list at its tallest, in points: a longer one scrolls.
    private static let listHeight: CGFloat = 240

    let model: GalleryModel
    let note: NoteSummary
    @State private var name = ""

    var body: some View {
        let here = note.url.deletingLastPathComponent()
        OverlayCard(
            panel: Text("Move to Notebook"), systemImage: "folder.fill", colors: Look.Tile.notebook, onCancel: dismiss
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: Look.Space.xxs) {
                    Destination(
                        title: Text("No Notebook"), systemImage: "tray.full",
                        isSelected: !model.notebooks.contains { $0.isSameFile(as: here) }
                    ) { move(into: nil) }
                    ForEach(model.notebooks, id: \.self) { notebook in
                        Destination(
                            title: Text(verbatim: notebook.lastPathComponent),
                            systemImage: model.systemImage(for: .notebook(notebook)),
                            isSelected: notebook.isSameFile(as: here)
                        ) { move(into: notebook) }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: Self.listHeight)
            .fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack(spacing: Look.Space.m) {
                SoftField(title: "New notebook") {
                    TextField("New notebook", text: $name)
                        .onSubmit(create)
                        .accessibilityIdentifier("notebookNameField")
                }
                SoftTextButton(title: "Create and Move", isProminent: true, action: create)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("createNotebookButton")
            }
        }
        .onExitCommand(perform: dismiss)
    }

    /// Moves the note into `notebook`, or out of any (nil), as the card closes.
    private func move(into notebook: URL?) {
        dismiss()
        model.onMoveToNotebook(note, notebook)
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        dismiss()
        model.createNotebook(named: trimmed, moving: note)
    }

    private func dismiss() { model.notebookPicker = nil }
}

/// The places the gallery shows, dropping from its button: All Notes, the notebooks, the archive and the trash, then
/// New Notebook…. A notebook's pencil turns its row into a field for a new name, with a small button that deletes it.
/// New Notebook… turns into such a field, empty; once named, the field flies up to the notebook's place in the list
/// and New Notebook… shows again under it (the owner's request, 2026-10-02).
private struct PlacesMenu: View {
    private static let flying: AnyHashable = "new"

    /// How long what unfolds waits for the rows under it to slide away, in seconds.
    private static let unfoldWait: TimeInterval = 0.08

    /// What unfolds under a row (a notebook's icons, the trash's buttons) comes in once the rows under it have mostly
    /// slid out of the way, and goes at once, so the rows slide back over nothing.
    private static let unfolding = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: Look.Motion.quick).delay(unfoldWait)), removal: .identity)

    /// New Notebook… turning into its field and back.
    private static let fade = Animation.easeOut(duration: Look.Motion.quick)

    /// The new notebook's field coming in.
    private static let fieldFade = AnyTransition.opacity.animation(fade)

    let model: GalleryModel

    /// At least as wide as the button it drops from.
    let minWidth: CGFloat

    /// The room under the button.
    let maxHeight: CGFloat

    let onDismiss: () -> Void

    /// A rename ended: the keyboard goes back to the gallery.
    let onDone: () -> Void

    /// Asks whether to delete the notebook.
    let onDelete: (URL) -> Void

    @State private var renaming: URL?

    /// The notebook whose icons are under its rename field: they unfold once the field is there.
    @State private var iconsOf: URL?

    @State private var name = ""

    /// The menu's width before a rename began, kept while the field is shown, so the menu does not narrow.
    @State private var width: CGFloat = 0

    /// The place whose button (a notebook's pencil, the trash's) is under the pointer: its row stays lit around it.
    @State private var accessoryHovered: GalleryModel.Source?

    /// Restore and Empty unfolded under the trash's row by its button.
    @State private var showsTrashActions = false

    /// While New Notebook… is a field, and what is typed there.
    @State private var isNamingNew = false

    @State private var newName = ""

    /// The notebooks there were as a new one was named, while it is being made: one that appears meanwhile stays out
    /// of the list until the field can fly to it, so it never shows twice.
    @State private var listedBefore: Set<URL>?

    /// The notebook just made, which takes the field's place in the flight.
    @State private var made: URL?

    @Namespace private var rows

    @FocusState private var isNaming: Bool

    @AppStorage(Preferences.archiveEnabled, store: Preferences.store)
    private var isArchiveEnabled = Preferences.isArchiveEnabledByDefault

    var body: some View {
        MenuPanel(minWidth: isEditing ? max(minWidth, width) : minWidth, maxHeight: maxHeight) {
            placeRow(.notes)
            ForEach(model.notebooks.filter { listedBefore?.contains($0) ?? true }, id: \.self) { notebook in
                // A notebook's row, or while it is renamed a field in its place: Return renames, Esc leaves the name
                // as it was; the red bin asks whether to delete the notebook. The icons under the field change the
                // notebook's icon at once.
                VStack(alignment: .leading, spacing: Look.Space.xs) {
                    if notebook == renaming {
                        HStack(spacing: Look.Space.s) {
                            NameField(
                                text: $name, systemImage: model.systemImage(for: .notebook(notebook)),
                                isSelected: model.source == .notebook(notebook), identifier: "notebookRenameField",
                                isFocused: $isNaming, onSubmit: { rename(notebook) },
                                onCancel: {
                                    endRename()
                                    onDone()
                                })
                            // The pencil's size; red, since it deletes.
                            SoftIconButton(
                                systemImage: "trash", label: "Delete Notebook", size: Look.IconButtonSize.small,
                                isBordered: false, role: .destructive
                            ) {
                                onDelete(notebook)
                            }
                            .accessibilityIdentifier("deleteNotebookButton")
                            .padding(.trailing, Look.Space.xs)  // where the pencil was, centre on centre
                        }
                    } else {
                        placeRow(.notebook(notebook))
                    }
                    if notebook == iconsOf {
                        // At their place throughout, faded or not, they showed through the moving rows.
                        NotebookIconGrid(model: model, notebook: notebook, rowWidth: rowWidth)
                            .transition(Self.unfolding)
                    }
                }
                // As wide as the rows were before the rename began: the field and the icons never widen the menu, so
                // it neither grows nor moves left as they come (the owner's report, 2026-10-12).
                .frame(width: notebook == renaming || notebook == iconsOf ? rowWidth : nil)
                .matchedGeometryEffect(id: notebook == made ? Self.flying : AnyHashable(notebook), in: rows)
                .zIndex(notebook == made ? 1 : 0)  // over the rows it passes
                .transition(notebook == made ? .identity : .opacity)  // whole from the start of its flight
            }
            if isArchiveEnabled { placeRow(.archive) }
            VStack(spacing: Look.Space.xs) {
                placeRow(.trash)
                if showsTrashActions { trashActions.transition(Self.unfolding) }
            }
            // In the same stack as the rows, so the line is as wide as the widest of them.
            MenuSeparator()
            // The button stays under the field, unseen, so it is back in its place the moment the field flies off.
            ZStack {
                MenuRow(title: Text("New Notebook…"), systemImage: "folder.badge.plus") {
                    renaming = nil
                    iconsOf = nil
                    made = nil
                    newName = ""
                    withAnimation(Self.fade) { isNamingNew = true }
                    DispatchQueue.main.async { isNaming = true }  // once the field is there
                }
                .opacity(isNamingNew ? 0 : 1)
                .allowsHitTesting(!isNamingNew)
                .accessibilityHidden(isNamingNew)
                .accessibilityIdentifier("noteMenuItem")
                if isNamingNew {
                    newRow
                        .matchedGeometryEffect(id: Self.flying, in: rows)
                        .transition(Self.fieldFade)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            if !isEditing { width = $0 }
        }
    }

    // MARK: Places

    /// A place's row, lit, flying or with its actions unfolded as the menu's state says.
    private func placeRow(_ source: GalleryModel.Source) -> PlaceRow {
        let notebook: URL? = if case .notebook(let url) = source { url } else { nil }
        return PlaceRow(
            model: model, source: source, isLit: accessoryHovered == source,
            isFlying: notebook != nil && notebook == made, showsTrashActions: showsTrashActions,
            onChoose: {
                onDismiss()
                model.onSourceChange(source)
            },
            onHoverButton: { accessoryHovered = $0 ? source : nil }, onEdit: startRename,
            onToggleTrashActions: { withAnimation(Look.Motion.unfold) { showsTrashActions.toggle() } })
    }

    /// Restore All and Empty Trash, under the trash's row (the owner's request, 2026-10-14: they stood in the
    /// strip). Each asks first, on the card over the gallery, wherever the gallery is.
    private var trashActions: some View {
        HStack(spacing: Look.Space.m) {
            SoftTextButton(title: "trash-menu.restore") {
                onDismiss()
                model.confirmation = .restoreAll
            }
            .accessibilityIdentifier("restoreAllButton")
            SoftTextButton(title: "Empty…") {
                onDismiss()
                model.confirmation = .emptyTrash
            }
            .accessibilityIdentifier("emptyTrashButton")
        }
        .fixedSize()
        .frame(maxWidth: .infinity)  // centred under the row
        .padding(.bottom, Look.Space.xs)
    }

    // MARK: Renaming

    private var isEditing: Bool { renaming != nil || isNamingNew }

    /// The rows' width inside the menu's padding, as measured before a rename began; nil until measured.
    private var rowWidth: CGFloat? { width > 2 * Look.Inset.menu ? width - 2 * Look.Inset.menu : nil }

    /// A notebook's pencil: the field takes the row's place at once, exactly as tall (see `NameField`); only the icons
    /// unfold under it. Faded into each other, the row and the field left a blank for a moment.
    private func startRename(_ notebook: URL) {
        name = notebook.lastPathComponent
        isNamingNew = false
        renaming = notebook
        if iconsOf != nil { iconsOf = notebook }  // from another notebook's field: the icons come along
        accessoryHovered = nil  // the field takes the row's place, so the pointer never leaves the pencil
        DispatchQueue.main.async {  // once the field is there
            isNaming = true
            withAnimation(Look.Motion.unfold) { iconsOf = notebook }
        }
    }

    /// The field is the notebook's row again at once, and the icons fold away under it: the field no longer waits for
    /// them (the owner's request, 2026-10-13).
    private func endRename() {
        renaming = nil
        withAnimation(Look.Motion.unfold) { iconsOf = nil }
    }

    private func rename(_ notebook: URL) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        endRename()
        onDone()
        if !trimmed.isEmpty, trimmed != notebook.lastPathComponent { model.onRenameNotebook(notebook, trimmed) }
    }

    // MARK: New notebook

    /// New Notebook… as a field: Return makes the notebook; Esc or an empty name turns the field back into the
    /// button.
    private var newRow: some View {
        NameField(
            text: $newName, systemImage: "folder.badge.plus", isSelected: false, identifier: "newNotebookField",
            isFocused: $isNaming, onSubmit: makeNotebook, onCancel: endNewNotebook
        )
        .padding(.trailing, Look.Space.l)
    }

    /// Makes the notebook named in the field; an empty name turns the field back into the button.
    private func makeNotebook() {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return endNewNotebook() }
        guard listedBefore == nil else { return }  // already being made
        listedBefore = Set(model.notebooks)
        // The list's own spelling of the new notebook; none when the name was taken (the field just fades).
        model.createNotebook(named: trimmed) { notebook in
            // Only while the field still waits for this notebook.
            if listedBefore != nil {
                withAnimation(.snappy(duration: Look.Motion.slow)) {  // the flight (DS-2.15)
                    listedBefore = nil
                    isNamingNew = false
                    made = notebook
                } completion: {
                    withAnimation(.easeOut(duration: Look.Motion.standard)) { made = nil }
                }
            }
            onDone()
        }
    }

    private func endNewNotebook() {
        withAnimation(Self.fade) { isNamingNew = false }
        onDone()
    }
}

/// `text` with every word of `query` in the accent.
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

/// A place in the places menu, with no check: the chosen one's icon lights up (DS-3.4). A notebook's pencil sits at
/// the right end of its row, inside the row's highlight (the owner's choice, 2026-10-01), and the trash's button in
/// the same place.
private struct PlaceRow: View {
    /// The room the row keeps at its end for its button, in points.
    private static let buttonRoom: CGFloat = 14

    let model: GalleryModel
    let source: GalleryModel.Source
    /// The pointer is on the row's button: the row stays lit around it.
    let isLit: Bool
    /// The new notebook in flight: a raised tile over the rows it passes, settling into the menu as it lands.
    let isFlying: Bool
    /// Restore and Empty show under the trash's row: its button stays pressed in.
    let showsTrashActions: Bool
    let onChoose: () -> Void
    /// The pointer came onto the row's button (true) or left it.
    let onHoverButton: (Bool) -> Void
    /// A notebook's pencil was pressed.
    let onEdit: (URL) -> Void
    let onToggleTrashActions: () -> Void

    var body: some View {
        MenuRow(
            title: source.name, systemImage: model.systemImage(for: source), isSelected: source == model.source,
            accessory: .room(hasButton ? Self.buttonRoom : 0), isLit: hasButton && isLit, action: onChoose
        )
        .background {
            if isFlying { RaisedFill(shape: RoundedRectangle(cornerRadius: Look.Radius.small), isLifted: true) }
        }
        .overlay(alignment: .trailing) {
            if let notebook {
                SoftIconButton(
                    systemImage: "square.and.pencil", label: "Edit Notebook", size: Look.IconButtonSize.small,
                    isBordered: false
                ) {
                    onEdit(notebook)
                }
                .padding(.trailing, Look.Space.xs)
                .onHover(perform: onHoverButton)
                .accessibilityIdentifier("renameNotebookButton")
            } else if source == .trash {
                // Pressed in while Restore and Empty show under the row. Named for what it unfolds, with whether they
                // show as its value (DS-3.26).
                SoftIconButton(
                    systemImage: "ellipsis", label: "Trash Actions", size: Look.IconButtonSize.small, isBordered: false,
                    staysPressed: showsTrashActions, action: onToggleTrashActions
                )
                .accessibilityValue(Text(showsTrashActions ? "Expanded" : "Collapsed"))
                .padding(.trailing, Look.Space.xs)
                .onHover(perform: onHoverButton)
                .accessibilityIdentifier("trashActionsButton")
            }
        }
    }

    private var notebook: URL? { if case .notebook(let url) = source { url } else { nil } }
    private var hasButton: Bool { notebook != nil || source == .trash }
}

/// The icons a notebook can show; the chosen one is pressed in. Folder, the first, is the plain one. They spread over
/// the row's whole width from its left edge, seven to a row (four even rows) or fewer where the menu is narrower.
private struct NotebookIconGrid: View {
    /// The most icons in a row: seven, so the 28 icons make four even rows.
    private static let columns = 7

    let model: GalleryModel
    let notebook: URL
    /// The menu's rows' width; nil until measured.
    let rowWidth: CGFloat?

    var body: some View {
        let current = model.systemImage(for: .notebook(notebook))
        let button = Look.IconButtonSize.medium
        let room = rowWidth ?? Look.menuMinWidth
        let columns = min(Self.columns, max(1, Int((room + Look.Space.xxs) / (button + Look.Space.xxs))))
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(minimum: button), spacing: Look.Space.xxs), count: columns),
            spacing: Look.Space.xs
        ) {
            ForEach(GalleryModel.notebookSymbols, id: \.systemImage) { choice in
                // Picked, the icon takes the accent as the one before gives it up, in place; pressed in, it is
                // selected for VoiceOver.
                SoftIconButton(
                    systemImage: choice.systemImage, label: choice.label, size: Look.IconButtonSize.medium,
                    isBordered: false, tint: choice.systemImage == current ? Look.accent : Look.muted,
                    staysPressed: choice.systemImage == current
                ) {
                    model.notebookIcons[notebook.lastPathComponent] =
                        choice.systemImage == "folder" ? nil : choice.systemImage
                }
                .accessibilityIdentifier("notebookIconButton")
            }
        }
        .padding(.bottom, Look.Space.xs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Notebook icon"))
    }
}

/// A row's icon and a field for the name where its title is. It stands on the row it replaces, unseen, so it is
/// exactly as tall and the icon stays where it was: the menu does not move as the field comes and goes.
private struct NameField: View {
    /// Between the icon and the field, in points.
    private static let gap = Look.Space.s
    /// The field at its narrowest, in points: what the narrowest menu leaves it.
    private static let minWidth: CGFloat = 100

    @Binding var text: String
    let systemImage: String
    let isSelected: Bool
    let identifier: String
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            // A space, so the unseen title is a line tall.
            MenuRow(title: Text(verbatim: " "), systemImage: systemImage, isSelected: isSelected, accessory: .room(0)) {
            }
            .hidden()
            .accessibilityHidden(true)
            HStack(spacing: Self.gap) {
                InkSymbol(systemImage)  // an icon picked under the field is redrawn in ink
                    .font(.leafIcon)
                    .foregroundStyle(isSelected ? AnyShapeStyle(Look.accent) : AnyShapeStyle(Look.muted))
                    .frame(width: Look.rowIcon.width, height: Look.rowIcon.height)  // as in `MenuRow`
                    .accessibilityHidden(true)
                // The field's room, laid over below: 100 points at least, which the narrowest menu has.
                Color.clear.frame(minWidth: Self.minWidth, maxHeight: 0)
            }
            .padding(.leading, Look.Inset.menuRow.leading)
        }
        .overlay(alignment: .leading) {
            // As tall as the unseen row under it, so the menu never moves as the field comes and goes.
            SoftField(title: "Notebook name", kind: .inRow) {
                TextField("Notebook name", text: $text)
                    .focused(isFocused)
                    .onSubmit(onSubmit)
                    .onExitCommand(perform: onCancel)
                    .accessibilityIdentifier(identifier)
            }
            .padding(.leading, Look.Inset.menuRow.leading + Look.rowIcon.width + Self.gap)
        }
    }
}

/// The gallery's search field (⌘F): narrows the notes as you type. ↑ ↓ choose, Return opens, Esc closes it.
private struct GallerySearchField: View {
    /// The field's width in the strip, in points.
    private static let stripWidth: CGFloat = 240

    @Bindable var model: GalleryModel
    /// `stripWidth` in the strip; the whole width in the row under it.
    var maxWidth = Self.stripWidth
    @FocusState private var isFocused: Bool

    var body: some View {
        SoftField(title: "Search the gallery", systemImage: "magnifyingglass") {
            TextField("Search the gallery", text: $model.query)
                .focused($isFocused)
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
                .accessibilityIdentifier("gallerySearchField")
        } trailing: {
            SoftIconButton(systemImage: "xmark", label: "Close", size: Look.IconButtonSize.small, isBordered: false) {
                model.toggleSearch()
            }
        }
        .frame(maxWidth: maxWidth)
        .onAppear { DispatchQueue.main.async { isFocused = true } }  // once the field is there (CV-11.6)
        .onChange(of: model.searchFocusRequest) { isFocused = true }
        .onChange(of: model.query) { model.update(model.notes) }  // keeps the selection on a note still shown
    }
}
