// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import LeafCore
import SwiftUI

/// State of the notes gallery shown inside the sheet.
@Observable
final class GalleryModel {
    enum Layout: String {
        case grid
        case list
    }

    var notes: [NoteSummary] = []
    /// Shows the notes in the Archive folder instead of the others.
    var showsArchive = false
    var selection: URL?
    var sortOrder =
        NoteSortOrder(rawValue: Preferences.store.string(forKey: "gallerySortOrder") ?? "") ?? .modified
    {
        didSet { Preferences.store.set(sortOrder.rawValue, forKey: "gallerySortOrder") }
    }
    var layout = Layout(rawValue: Preferences.store.string(forKey: "galleryLayout") ?? "") ?? .grid {
        didSet { Preferences.store.set(layout.rawValue, forKey: "galleryLayout") }
    }
    /// Tiles per grid row, measured by the view, so ↑ and ↓ move a whole row.
    var columns = 1
    /// Bumped each time the gallery is shown, so the view takes keyboard focus again.
    var focusRequest = 0

    @ObservationIgnored var onOpen: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onTogglePin: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onHide: () -> Void = {}
    @ObservationIgnored var onShowSettings: () -> Void = {}
    @ObservationIgnored var onShowInFinder: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onToggleArchive: () -> Void = {}
    @ObservationIgnored var onArchive: (NoteSummary) -> Void = { _ in }
    @ObservationIgnored var onUnarchive: (NoteSummary) -> Void = { _ in }

    var sortedNotes: [NoteSummary] { sortOrder.sorted(notes) }

    /// Replaces the notes and keeps the selection on `preferred` (or the previous selection) if it still exists.
    func update(_ notes: [NoteSummary], selecting preferred: URL? = nil) {
        self.notes = notes
        let sorted = sortedNotes
        let wanted = preferred ?? selection
        selection = sorted.contains { $0.url == wanted } ? wanted : sorted.first?.url
    }

    func moveSelection(by step: Int) {
        let sorted = sortedNotes
        guard !sorted.isEmpty else { return }
        let index = sorted.firstIndex { $0.url == selection } ?? 0
        selection = sorted[min(max(index + step, 0), sorted.count - 1)].url
    }

    func openSelection() {
        if let note = sortedNotes.first(where: { $0.url == selection }) { onOpen(note) }
    }
}

struct GalleryView: View {
    @Bindable var model: GalleryModel
    @FocusState private var focused: Bool
    @State private var showingSortMenu = false
    @State private var sortButtonFrame = CGRect.zero

    private let tileWidth: CGFloat = 160
    private let spacing: CGFloat = 12

    var body: some View {
        let notes = model.sortedNotes
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                toolbar
                if notes.isEmpty {
                    emptyState
                } else {
                    GeometryReader { geometry in
                        ScrollViewReader { proxy in
                            ScrollView {
                                content(notes).padding(spacing)
                            }
                            .onChange(of: model.selection) { _, selection in
                                if let selection { proxy.scrollTo(selection) }
                            }
                        }
                        .onAppear { model.columns = columns(for: geometry.size.width) }
                        .onChange(of: geometry.size.width) { _, width in model.columns = columns(for: width) }
                    }
                }
            }
            if showingSortMenu { sortMenu }
        }
        .coordinateSpace(.named("gallery"))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: model.focusRequest) {
            focused = true
            showingSortMenu = false  // a menu left open before the sheet moved on does not come back with it
        }
        .onKeyPress(.leftArrow) { move(-1, inList: 0) }
        .onKeyPress(.rightArrow) { move(1, inList: 0) }
        .onKeyPress(.upArrow) { move(-model.columns, inList: -1) }
        .onKeyPress(.downArrow) { move(model.columns, inList: 1) }
        .onKeyPress(.return) {
            model.openSelection()
            return .handled
        }
        .onExitCommand { model.onHide() }
    }

    private var toolbar: some View {
        SheetToolbar {
            // One button: its icon shows the current layout, a click switches to the other one.
            GlassIconButton(
                systemImage: model.layout == .grid ? "square.grid.2x2" : "list.bullet",
                label: model.layout == .grid ? "Grid" : "List"
            ) {
                model.layout = model.layout == .grid ? .list : .grid
            }
            .accessibilityIdentifier("layoutButton")
            GlassIconButton(systemImage: "arrow.up.arrow.down", label: "Sort by") {
                showingSortMenu.toggle()
            }
            .accessibilityIdentifier("sortButton")
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named("gallery"))
            } action: {
                sortButtonFrame = $0
            }
            GlassIconButton(
                systemImage: model.showsArchive ? "archivebox.fill" : "archivebox",
                label: model.showsArchive ? "Back to Notes" : "Archive"
            ) {
                model.showsArchive.toggle()
                model.onToggleArchive()
            }
            .accessibilityIdentifier("archiveButton")
            if model.showsArchive {
                Text("Archive").font(.leafTitle)
            }
            Spacer()
            GlassIconButton(systemImage: "gearshape", label: "Settings") { model.onShowSettings() }
                .accessibilityIdentifier("settingsButton")
        }
    }

    /// The sort menu: a plain panel under the button, drawn inside the sheet.
    private var sortMenu: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { showingSortMenu = false }
            ChoiceMenu(
                title: "Sort by",
                choices: [(.modified, "Date Modified"), (.created, "Date Created"), (.title, "Title")],
                selection: $model.sortOrder
            ) { showingSortMenu = false }
            .glassSurface(in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .offset(x: sortButtonFrame.minX, y: sortButtonFrame.maxY + 6)
        }
    }

    @ViewBuilder
    private func content(_ notes: [NoteSummary]) -> some View {
        switch model.layout {
        case .grid:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: spacing)], spacing: spacing) {
                ForEach(notes) { note in
                    NoteTile(note: note, selected: note.url == model.selection).modifier(item(note))
                }
            }
        case .list:
            LazyVStack(spacing: 2) {
                ForEach(notes) { note in
                    NoteRow(note: note, selected: note.url == model.selection).modifier(item(note))
                }
            }
        }
    }

    private func item(_ note: NoteSummary) -> NoteItem {
        NoteItem(note: note, model: model)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            if model.showsArchive {
                IconTile(systemImage: "archivebox.fill", colors: [.orange, .brown], size: 44)
                Text("The archive is empty").font(.leafTitle)
                Text("Press ⌘E in a note to archive it.").font(.leafBody).foregroundStyle(Look.muted)
            } else {
                IconTile(systemImage: "note.text", colors: [Look.mint, Look.teal], size: 44)
                Text("No notes yet").font(.leafTitle)
                Text("Press ⌘N to write one.").font(.leafBody).foregroundStyle(Look.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func move(_ gridStep: Int, inList listStep: Int) -> KeyPress.Result {
        let step = model.layout == .grid ? gridStep : listStep
        guard step != 0 else { return .ignored }
        model.moveSelection(by: step)
        return .handled
    }

    private func columns(for width: CGFloat) -> Int {
        max(1, Int((width - spacing) / (tileWidth + spacing)))
    }
}

/// Click, context menu and accessibility shared by tiles and rows.
private struct NoteItem: ViewModifier {
    let note: NoteSummary
    let model: GalleryModel

    func body(content: Content) -> some View {
        content
            .id(note.url)
            .contentShape(Rectangle())
            .onTapGesture {
                model.selection = note.url
                model.onOpen(note)
            }
            .contextMenu {
                if model.showsArchive {
                    Button("Move Back to Notes") { model.onUnarchive(note) }
                } else {
                    Button(note.pinned ? "Unpin" : "Pin") { model.onTogglePin(note) }
                    Button("Archive") { model.onArchive(note) }
                }
                Button("Show in Finder") { model.onShowInFinder(note) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("noteTile")
            .accessibilityLabel(Text(verbatim: note.title))
            .accessibilityValue(Text(verbatim: note.preview))
    }
}

private struct NoteTile: View {
    let note: NoteSummary
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: note.title).font(.leafHeadline).lineLimit(2)
                Spacer(minLength: 0)
                if note.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                }
            }
            if !note.preview.isEmpty {
                Text(verbatim: note.preview).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(4)
            }
            Spacer(minLength: 0)
            RelativeDateText(date: note.modified)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 150, alignment: .topLeading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            if selected { RoundedRectangle(cornerRadius: 16).strokeBorder(Look.brand, lineWidth: 2.5) }
        }
    }
}

private struct NoteRow: View {
    let note: NoteSummary
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: note.title).font(.leafHeadline).lineLimit(1)
                if !note.preview.isEmpty {
                    Text(verbatim: note.preview).font(.leafCallout).foregroundStyle(Look.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if note.pinned {
                Image(systemName: "pin.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
            }
            RelativeDateText(date: note.modified)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 10).fill(Look.brand.opacity(0.22))
            }
        }
    }
}

/// "5 minutes ago", kept current while it is on screen.
struct RelativeDateText: View {
    let date: Date

    var body: some View {
        TimelineView(.everyMinute) { _ in
            Text(date, format: .relative(presentation: .named)).font(.leafCaption).foregroundStyle(Look.faint)
        }
    }
}
