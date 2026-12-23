// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

extension NSPasteboard {
    /// The nspasteboard.org convention for naming the app a copy came from, by its bundle identifier. Clipboard
    /// managers (Maccy since 2.4) otherwise credit the app in front when they notice the copy, and Leaf's sheet never
    /// brings Leaf to the front: the copy went to the app it floats over.
    public static let sourceType = PasteboardType("org.nspasteboard.source")

    /// The nspasteboard.org mark for a secret: clipboard managers (Maccy among them) do not keep a copy that has it.
    public static let concealedType = PasteboardType("org.nspasteboard.ConcealedType")

    /// The marks a copy from Leaf carries, each with its value: with `isConcealed` (a copy from an encrypted note) that
    /// clipboard managers should not keep it, then that it came from this app.
    public static func copyMarks(isConcealed: Bool) -> [(type: PasteboardType, value: String)] {
        var marks: [(type: PasteboardType, value: String)] = isConcealed ? [(concealedType, "")] : []
        if let id = Bundle.main.bundleIdentifier { marks.append((sourceType, id)) }
        return marks
    }

    /// Starts a copy: clears the pasteboard and declares Leaf's marks (`copyMarks`), then `types`, in one declaration,
    /// and writes the marks; the caller then writes each of `types`. A clipboard manager that looks as soon as
    /// `changeCount` moves never sees the content without the marks (final review, item 5).
    public func markAsCopiedHere(declaring types: [PasteboardType], isConcealed: Bool = false) {
        let marks = Self.copyMarks(isConcealed: isConcealed)
        declareTypes(marks.map(\.type) + types, owner: nil)
        for mark in marks { setString(mark.value, forType: mark.type) }
    }
}
