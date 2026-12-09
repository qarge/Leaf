// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// The sheet of paper behind the text: `textBackgroundColor`, faded by the transparency setting so that the blurred
/// desktop behind the window shows through.
final class PaperView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
    }
}
