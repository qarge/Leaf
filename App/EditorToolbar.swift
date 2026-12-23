// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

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
