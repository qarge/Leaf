// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

@MainActor
@Suite struct ScrollTests {
    /// Headings, tasks, code and quotes: lines whose laid-out height differs from TextKit's estimate.
    private static let longNote = (0..<400).map { index in
        switch index % 9 {
        case 0: "## Heading \(index)"
        case 1: "- [ ] task \(index) with a longer text that wraps around the line when the sheet is narrow"
        case 2: "```swift"
        case 3: "let x = \(index)"
        case 4: "```"
        case 5: "> quote \(index)"
        default: "Paragraph \(index) **bold** and _italic_ text that goes on for a while, so that it wraps."
        }
    }.joined(separator: "\n")

    /// Whatever asks the view to move, it stays on the text: not sideways, not past either end.
    @Test func theViewNeverLeavesTheText() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        #expect(editor.scrollView.verticalScrollElasticity == .none)
        #expect(editor.scrollView.horizontalScrollElasticity == .none)
        editor.load(Self.longNote)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let clip = editor.scrollView.contentView
        let lastTop = editor.textView.frame.height - clip.bounds.height

        clip.scroll(to: NSPoint(x: 30, y: lastTop + 500))
        #expect(clip.bounds.origin == NSPoint(x: 0, y: lastTop), "past the end and sideways")
        clip.scroll(to: NSPoint(x: -30, y: -500))
        #expect(clip.bounds.origin == .zero, "above the start and sideways")
    }

    /// The text getting shorter while the view shows its end never leaves blank space below it.
    @Test func aShorterTextPullsTheViewBackToItsEnd() {
        let (editor, window) = EmojiTests.makeEditor()
        defer { window.close() }
        editor.load(Self.longNote)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let storage = editor.textView.textStorage!
        storage.replaceCharacters(in: NSRange(location: storage.length / 2, length: storage.length / 2), with: "")
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let clip = editor.scrollView.contentView
        #expect(clip.bounds.maxY <= max(editor.textView.frame.height, clip.bounds.height))
    }
}
