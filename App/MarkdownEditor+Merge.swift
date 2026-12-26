// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Editor
import Foundation
import LeafCore

/// A save's merge, shown in the sheet and in a note's own window alike.
extension MarkdownEditor {
    /// The save of `sent` merged in a change made elsewhere: shows it, keeping whatever was typed while the save ran.
    func showMerged(
        _ saved: Note, sent: Note, in store: NoteStore?, autosaver: Autosaver<ContinuousClock>
    ) async {
        let merged = saved.body
        let current = text
        guard
            let shown = current == sent.body ? merged : TextMerge.merge(base: sent.body, ours: current, theirs: merged)
        else {
            // Typed into the very lines that changed elsewhere, in the moment the save took. Taking what was sent as
            // the base again makes the next save see the merged file as an outside change and keep it as a copy.
            // Awaited here, inside the save, so the next save cannot run before the base is reset.
            await store?.setBase(sent)
            return
        }
        let caret = TextMerge.position(textView.selectedRange().location, from: current, to: shown)
        load(shown, selection: NSRange(location: caret, length: 0))
        if shown != merged { autosaver.noteChanged() }
    }
}
