// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// State of the find bar (⌘F) that floats over the note.
@Observable
final class FindModel {
    var isVisible = false
    var query = ""
    var replacement = ""
    var isReplacing = false
    var isRegularExpression = false
    /// The query was meant as a regular expression but could not be understood.
    var isBroken = false
    var current = 0
    var total = 0
    /// Bumped each time the bar is shown, so the field takes keyboard focus again.
    var focusRequest = 0

    @ObservationIgnored var onQuery: (String) -> Void = { _ in }
    @ObservationIgnored var onStep: (Int) -> Void = { _ in }
    @ObservationIgnored var onToggleReplace: () -> Void = {}
    @ObservationIgnored var onReplace: () -> Void = {}
    @ObservationIgnored var onReplaceAll: () -> Void = {}
    @ObservationIgnored var onClose: () -> Void = {}
}

/// What the strip above a note shows besides the outline: whether its More menu is open, and where its buttons are,
/// so the menus under them know their place and leave the buttons' own clicks alone.
@Observable
final class EditorToolbarModel {
    var isMoreOpen = false
    @ObservationIgnored let outlineAnchor = ViewAnchor()
    @ObservationIgnored let moreAnchor = ViewAnchor()
}

/// The strip above a note: a round button back to the gallery on the left; on the right a new note, find, the outline
/// and the More menu, so nothing about a note needs a shortcut (the owner's request of 2026-10-06).
struct EditorToolbar: View {
    let model: EditorToolbarModel
    let info: NoteInfoModel
    let find: FindModel
    let onBack: () -> Void
    let onNewNote: () -> Void
    let onFind: () -> Void
    let onOutline: () -> Void
    let onMore: () -> Void

    var body: some View {
        SheetToolbar {
            GlassIconButton(systemImage: "chevron.left", label: "All notes", action: onBack)
                .accessibilityIdentifier("galleryButton")
            Spacer()
            GlassIconButton(systemImage: "square.and.pencil", label: "New Note", action: onNewNote)
                .accessibilityIdentifier("newNoteButton")
            GlassIconButton(
                systemImage: "magnifyingglass", label: "Find in Note", isActive: find.isVisible, action: onFind
            )
            .accessibilityIdentifier("findButton")
            GlassIconButton(
                systemImage: "list.bullet.indent", label: "Outline", isActive: info.isOutlineOpen,
                bounce: info.jumps, action: onOutline
            )
            .background(AnchorView(anchor: model.outlineAnchor))
            .accessibilityIdentifier("outlineButton")
            GlassIconButton(systemImage: "ellipsis", label: "More", isActive: model.isMoreOpen, action: onMore)
                .background(AnchorView(anchor: model.moreAnchor))
                .accessibilityIdentifier("moreButton")
        }
    }
}

/// Find, and optionally replace, inside the note. It floats under the toolbar, over the text.
struct FindBarView: View {
    @Bindable var model: FindModel
    @FocusState private var focus: Field?

    private enum Field {
        case query
        case replacement
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Look.muted).accessibilityHidden(true)
                TextField("Find in note", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.leafBody)
                    .foregroundStyle(model.isBroken ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .focused($focus, equals: .query)
                    .onSubmit { model.onStep(1) }
                    .frame(minWidth: 60)
                    .layoutPriority(-1)  // the field shrinks; the buttons stay
                    .accessibilityLabel(Text("Find in note"))
                    .accessibilityIdentifier("findField")
                Button {
                    model.isRegularExpression.toggle()
                    model.onQuery(model.query)
                } label: {
                    Text(verbatim: ".*")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(
                            model.isRegularExpression ? AnyShapeStyle(Look.brand) : AnyShapeStyle(Look.muted)
                        )
                        .frame(width: 26, height: 22)
                        .contentShape(Capsule())
                }
                .buttonStyle(SoftButtonStyle(shape: Capsule(), raised: false, isActive: model.isRegularExpression))
                .help(Text("Regular expression"))
                .accessibilityLabel(Text("Regular expression"))
                .accessibilityAddTraits(model.isRegularExpression ? .isSelected : [])
                .accessibilityIdentifier("regexButton")
                HStack(spacing: 0) {
                    GlassIconButton(systemImage: "chevron.left", label: "Find Previous", size: 22, bordered: false) {
                        model.onStep(-1)
                    }
                    GlassIconButton(systemImage: "chevron.right", label: "Find Next", size: 22, bordered: false) {
                        model.onStep(1)
                    }
                }
                if !model.query.isEmpty {
                    Text(counter)
                        .font(.leafCaption)
                        .monospacedDigit()
                        .foregroundStyle(Look.muted)
                        .fixedSize()
                        .accessibilityElement()
                        .accessibilityAddTraits(.isStaticText)
                        .accessibilityLabel(Text(verbatim: counter))
                        .accessibilityIdentifier("findCounter")
                }
                GlassIconButton(
                    systemImage: "arrow.2.squarepath", label: "Replace", size: 22, bordered: false,
                    isActive: model.isReplacing
                ) {
                    model.onToggleReplace()
                    if model.isReplacing { focus = .replacement }
                }
                .accessibilityIdentifier("replaceToggleButton")
                GlassIconButton(systemImage: "xmark", label: "Close", size: 22, bordered: false, action: model.onClose)
                    .accessibilityIdentifier("findCloseButton")
            }
            if model.isReplacing {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.down.right").foregroundStyle(Look.muted).accessibilityHidden(true)
                    TextField("Replace with", text: $model.replacement)
                        .textFieldStyle(.plain)
                        .font(.leafBody)
                        .frame(minWidth: 60)
                        .layoutPriority(-1)
                        .focused($focus, equals: .replacement)
                        .onSubmit(model.onReplace)
                        .accessibilityLabel(Text("Replace with"))
                        .accessibilityIdentifier("replaceField")
                    GlassTextButton(title: "Replace", action: model.onReplace)
                        .accessibilityIdentifier("replaceButton")
                    GlassTextButton(title: "All", action: model.onReplaceAll)
                        .accessibilityLabel(Text("Replace All"))
                        .accessibilityIdentifier("replaceAllButton")
                }
            }
        }
        .padding(10)
        .frame(width: 360)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .pointerStyle(.default)
        .onChange(of: model.query) { model.onQuery(model.query) }
        .onAppear { focus = .query }
        .onChange(of: model.focusRequest) { focus = .query }
        .onExitCommand(perform: model.onClose)
    }

    private var counter: String {
        model.isBroken
            ? String(localized: "Bad pattern")
            : (model.total == 0 ? String(localized: "No matches") : "\(model.current)/\(model.total)")
    }
}
