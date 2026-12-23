// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// The strip above a note: a round button back to the gallery on the left; on the right a new note, find, the outline
/// and the More menu, so nothing about a note needs a shortcut (the owner's request, 2026-10-06).
struct EditorToolbar: View {
    /// The More menu's state and where the buttons are.
    let model: EditorToolbarModel
    /// The note's headings and length, for the outline's button.
    let info: NoteInfoModel
    /// The find bar's state, for its button.
    let find: FindModel
    /// Back to the gallery.
    let onBack: () -> Void
    /// Starts a new note.
    let onNewNote: () -> Void
    /// Shows or hides the find bar.
    let onFind: () -> Void
    /// Shows or hides the outline.
    let onOutline: () -> Void
    /// Shows or hides the More menu.
    let onMore: () -> Void

    var body: some View {
        SheetToolbar {
            SoftIconButton(systemImage: "chevron.left", label: "Show Gallery", action: onBack)
                .accessibilityIdentifier("galleryButton")
            Spacer()
            SoftIconButton(systemImage: "square.and.pencil", label: "New Note", action: onNewNote)
                .accessibilityIdentifier("newNoteButton")
            SoftIconButton(
                systemImage: "magnifyingglass", label: "Find in Note", staysPressed: find.isVisible, action: onFind
            )
            .accessibilityIdentifier("findButton")
            SoftIconButton(
                systemImage: "list.bullet.indent", label: "Outline", staysPressed: info.isOutlineOpen,
                bounce: info.jumps, action: onOutline
            )
            .background(AnchorView(anchor: model.outlineAnchor))
            .accessibilityIdentifier("outlineButton")
            SoftIconButton(systemImage: "ellipsis", label: "More", staysPressed: model.isMoreOpen, action: onMore)
                .background(AnchorView(anchor: model.moreAnchor))
                .accessibilityIdentifier("moreButton")
        }
    }
}
