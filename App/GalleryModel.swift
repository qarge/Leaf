// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import LeafCore
import SwiftUI

/// State of the notes gallery shown inside the sheet.
@Observable
final class GalleryModel {
    /// Tiles in a grid, or rows in a list.
    enum LayoutStyle: String {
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
        /// The notebook's folder in the trash.
        let stack: TrashStack
        /// Its notes.
        let notes: [NoteSummary]
        /// The folder, so a stack stays the same one as its notes change.
        var id: URL { stack.url }
    }

    /// A stack opened to choose which of its notes go back, and where.
    struct StackChoice {
        /// The stack that was opened.
        let stack: Stack
        /// The notes with a check, by file.
        var chosen: Set<URL>
        /// Back into the notebook they came from, or into All Notes.
        var returnsToNotebook = true
    }

    /// The card that moves a note into a notebook.
    struct NotebookPicker {
        /// The note to move.
        let note: NoteSummary
    }

    /// The icons a notebook can have, each with its name for VoiceOver.
    static let notebookSymbols: [(systemImage: String, label: LocalizedStringKey)] = [
        ("folder", "Folder"), ("book.closed", "Book"), ("bookmark", "Bookmark"), ("briefcase", "Work"),
        ("house", "Home"), ("person", "Person"), ("heart", "Heart"), ("star", "Star"), ("flag", "Flag"),
        ("lightbulb", "Idea"), ("graduationcap", "Study"), ("paintpalette", "Art"), ("music.note", "Music"),
        ("camera", "Photo"), ("airplane", "Travel"), ("cart", "Shopping"), ("dollarsign.circle", "Money"),
        ("calendar", "Calendar"), ("checklist", "Checklist"), ("leaf", "Plant"), ("pawprint", "Pets"),
        ("fork.knife", "Food"), ("dumbbell", "Fitness"), ("gamecontroller", "Games"), ("hammer", "Tools"),
        ("globe", "World"), ("gift", "Gift"), ("cross.case", "Health"),
    ]

    /// The notes of the place in view; in the trash, those in no stack.
    var notes: [NoteSummary] = [] {
        didSet { resort() }
    }

    /// The stacks in the trash; none anywhere else.
    var stacks: [Stack] = [] {
        didSet { resort() }
    }

    /// The stack's card, while it is open.
    var stackChoice: StackChoice?

    /// The place in view.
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

    /// Which of the place's notes stay in view.
    var filter = Filter.all {
        didSet { resort() }
    }

    /// The question asked, while its card is open.
    var confirmation: Confirmation?

    /// Choosing a notebook to move a note to, or naming a new one for it.
    var notebookPicker: NotebookPicker?

    /// ⌘F in the gallery: a query that narrows the notes to those containing every word of it.
    var isSearching = false {
        didSet { resort() }
    }

    /// What is searched for.
    var query = "" {
        didSet { resort() }
    }

    /// Bumped each time the search is asked for, so its field takes the keyboard again.
    var searchFocusRequest = 0

    /// A menu is open over the gallery, which its keys and commands wait for; the view says so.
    @ObservationIgnored var isMenuOpen = false

    /// The note or stack the arrows start from, Return opens and ⌘⌫ deletes: the note opened last, at first.
    var selection: URL?

    /// Whether the selection shows its outline: only once it was chosen with the arrows. The note merely opened last
    /// has none (the owner's request, 2026-10-06), and a right-click outlines its note only while its menu is open
    /// (`GalleryView.outline`).
    var isSelectionShown = false

    /// The order of the notes, kept in the settings.
    var sortOrder =
        NoteSortOrder(rawValue: Preferences.store.string(forKey: Preferences.gallerySortOrder) ?? "")
        ?? Preferences.defaultGallerySortOrder
    {
        didSet {
            Preferences.store.set(sortOrder.rawValue, forKey: Preferences.gallerySortOrder)
            resort()
        }
    }

    /// Tiles or rows, kept in the settings.
    var layout =
        LayoutStyle(rawValue: Preferences.store.string(forKey: Preferences.galleryLayout) ?? "")
        ?? Preferences.defaultGalleryLayout
    {
        didSet { Preferences.store.set(layout.rawValue, forKey: Preferences.galleryLayout) }
    }

    /// Tiles per grid row, measured by the view, so ↑ and ↓ move a whole row.
    var columns = 1

    /// Bumped each time the gallery is shown, so the view takes keyboard focus again; the outline waits for a new
    /// choice.
    var focusRequest = 0 {
        didSet { isSelectionShown = false }
    }

    /// The notes as shown: filtered by the search and sorted. Kept rather than computed, because the view, the
    /// arrow keys and the selection read it several times per key press, and filtering reads every note's whole
    /// text (audit CP-5).
    private(set) var sortedNotes: [NoteSummary] = []

    /// The stacks as shown: those holding a note the search and the filter let through.
    private(set) var shownStacks: [Stack] = []

    /// Shows a note in the sheet.
    @ObservationIgnored var onOpen: (NoteSummary) -> Void = { _ in }

    /// Pins a note, or takes its pin away.
    @ObservationIgnored var onTogglePin: (NoteSummary) -> Void = { _ in }

    /// Pins the note into its own small window beside the sheet.
    @ObservationIgnored var onOpenInWindow: (NoteSummary) -> Void = { _ in }

    /// Hides the sheet.
    @ObservationIgnored var onDismiss: () -> Void = {}

    /// Starts a new note.
    @ObservationIgnored var onNewNote: () -> Void = {}

    /// Shows a note's file in Finder.
    @ObservationIgnored var onShowInFinder: (NoteSummary) -> Void = { _ in }

    /// Asks for another place's notes; `source` changes once they are read.
    @ObservationIgnored var onSourceChange: (Source) -> Void = { _ in }

    /// Moves a note into the archive.
    @ObservationIgnored var onArchive: (NoteSummary) -> Void = { _ in }

    /// Moves a note from the archive back to the notes.
    @ObservationIgnored var onUnarchive: (NoteSummary) -> Void = { _ in }

    /// Moves a note to the trash.
    @ObservationIgnored var onTrash: (NoteSummary) -> Void = { _ in }

    /// Puts notes back from the trash: a stack's into their notebook (true) or into All Notes.
    @ObservationIgnored var onRestoreNotes: ([NoteSummary], Bool) -> Void = { _, _ in }

    /// Puts a whole stack back as its notebook.
    @ObservationIgnored var onRestoreStack: (TrashStack) -> Void = { _ in }

    /// Puts everything in the trash back.
    @ObservationIgnored var onRestoreAll: () -> Void = {}

    /// Deletes notes in the trash for good.
    @ObservationIgnored var onDeleteForever: ([NoteSummary]) -> Void = { _ in }

    /// Deletes a stack and its notes for good.
    @ObservationIgnored var onDeleteStack: (TrashStack) -> Void = { _ in }

    /// Deletes everything in the trash for good.
    @ObservationIgnored var onEmptyTrash: () -> Void = {}

    /// Gives a note a colour label, or (nil) takes it away.
    @ObservationIgnored var onSetColor: (NoteSummary, NoteColor?) -> Void = { _, _ in }

    /// Sets after how many days without an edit a note goes to the trash; nil, never.
    @ObservationIgnored var onSetSelfDelete: (NoteSummary, Int?) -> Void = { _, _ in }

    /// Moves a note into a notebook, or out of one (nil).
    @ObservationIgnored var onMoveToNotebook: (NoteSummary, URL?) -> Void = { _, _ in }

    /// Makes a notebook with this name and moves the note into it, if there is one; returns once the list of
    /// notebooks has it.
    @ObservationIgnored var onCreateNotebook: (String, NoteSummary?) async -> Void = { _, _ in }

    /// Gives a notebook another name.
    @ObservationIgnored var onRenameNotebook: (URL, String) -> Void = { _, _ in }

    /// Deletes a notebook, keeping its notes in All Notes (true) or sending them to the trash.
    @ObservationIgnored var onDeleteNotebook: (URL, Bool) -> Void = { _, _ in }

    // MARK: Places

    /// The place's symbol: a notebook's own, when one was chosen.
    func systemImage(for source: Source) -> String {
        if case .notebook(let url) = source, let icon = notebookIcons[url.lastPathComponent] { return icon }
        return source.systemImage
    }

    /// The notebook in view, where a new note goes.
    var currentNotebook: URL? {
        if case .notebook(let url) = source { url } else { nil }
    }

    /// Makes a notebook named `name` and moves `note` into it, if there is one. Once the list of notebooks has it,
    /// `then` gets the new notebook as the list spells it, or nil when none came (the name was taken, or the notebook
    /// could not be made, which `onCreateNotebook` reports). The work writes, so nothing cancels it (CV-7.6).
    func createNotebook(
        named name: String, moving note: NoteSummary? = nil, then: @escaping (URL?) -> Void = { _ in }
    ) {
        let listed = Set(notebooks)
        Task { [weak self] in
            guard let self else { return }
            await onCreateNotebook(name, note)
            then(notebooks.first { !listed.contains($0) })
        }
    }

    // MARK: Search, sort and filter

    private func resort() {
        sortedNotes = sortOrder.sorted(notes.filter(isShown))
        shownStacks = stacks.filter { $0.notes.contains(where: isShown) }
    }

    private func isShown(_ note: NoteSummary) -> Bool {
        if isSearching, !query.isEmpty, !note.matches(query) { return false }
        return switch filter {
        case .all: true
        case .pinned: note.isPinned
        case .color(let color): note.color == color
        }
    }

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
        // A note just moved is named through the folder's link, the notes listed by where the link leads.
        selection =
            items.first { $0 == wanted }
            ?? preferred.flatMap { moved in items.first { $0.isSameFile(as: moved) } } ?? items.first
        if selection != previous { isSelectionShown = false }
    }

    // MARK: Selection

    /// What the arrow keys go through: the stacks, then the notes.
    private var selectable: [URL] { shownStacks.map(\.id) + sortedNotes.map(\.url) }

    /// The first press only shows where the selection is; the next ones move it.
    func moveSelection(by step: Int) {
        let items = selectable
        guard !items.isEmpty else { return }
        guard isSelectionShown else {
            isSelectionShown = true
            return
        }
        let index = items.firstIndex { $0 == selection } ?? 0
        selection = items[min(max(index + step, 0), items.count - 1)]
    }

    /// The note at `selection`, if it is a note and in view.
    var selectedNote: NoteSummary? { sortedNotes.first { $0.url == selection } }

    /// The stack at `selection`, if it is a stack and in view.
    var selectedStack: Stack? { shownStacks.first { $0.id == selection } }

    /// The note with the outline, which File's Archive and Delete act on: none under a menu or a card, nor in the
    /// trash, whose notes are only looked at.
    var outlinedNote: NoteSummary? {
        isSelectionShown && !isMenuOpen && !isCardOpen && source != .trash ? selectedNote : nil
    }

    /// Opens the selected note, or the selected stack's card. Notes in the trash are only looked at; Restore makes
    /// them notes again.
    func openSelection() {
        if let stack = selectedStack {
            openStack(stack)
        } else if source != .trash, let note = selectedNote {
            onOpen(note)
        }
    }

    // MARK: Cards

    /// A card over the gallery (a confirmation, the notebook picker, a stack) has the keyboard: the gallery's own keys
    /// wait.
    var isCardOpen: Bool { notebookPicker != nil || confirmation != nil || stackChoice != nil }

    /// Whether the open stack's notes go back into their notebook or into All Notes, for the stack card's choice.
    var returnsStackToNotebook: Bool {
        get { stackChoice?.returnsToNotebook ?? true }
        set { stackChoice?.returnsToNotebook = newValue }
    }

    /// Opens a stack's card with all of its notes chosen.
    func openStack(_ stack: Stack) {
        selection = stack.id
        stackChoice = StackChoice(stack: stack, chosen: Set(stack.notes.map(\.url)))
    }

    /// Closes every card over the gallery: a question, a stack's, the notebook picker.
    func closeCards() {
        confirmation = nil
        stackChoice = nil
        notebookPicker = nil
    }
}

extension GalleryModel.Source {
    /// The place's symbol; a notebook can have one of its own (`notebookIcons`).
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
