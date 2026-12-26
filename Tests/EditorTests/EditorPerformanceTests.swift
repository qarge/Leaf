// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

/// Typing latency of the real editor (parser mirror + display styling + viewport layout) on a 10,000-line note.
/// The budget (p95 < 16 ms) is for release builds; debug numbers are printed and checked loosely.
@Suite struct EditorPerformanceTests {
    @Test func typingInATenThousandLineNoteKeepsUpWithTheKeys() throws {
        let (editor, window) = makeEditor(size: NSSize(width: 700, height: 900))
        defer { window.close() }
        let note = (0..<10_000).map { index in
            switch index % 50 {
            case 0: "# Heading \(index) 🍃"
            case 10: "```swift\nlet value = \(index)\n```"
            case 20: "- [ ] Task \(index) with **bold** text"
            case 30: "> [!note] Callout with *italic* and `code` 🇺🇦"
            default:
                "Line \(index): plain text with **bold**, *italic*, `code`, [a link](https://example.com) и кириллица."
            }
        }.joined(separator: "\n")

        let clock = ContinuousClock()
        let layoutManager = try #require(editor.textView.textLayoutManager)
        func layOut() {
            editor.textView.layoutSubtreeIfNeeded()
            layoutManager.textViewportLayoutController.layoutViewport()
        }
        let open = clock.measure {
            editor.load(note, selection: NSRange(location: 0, length: 0))
            layOut()
        }
        let middle = editor.document.line(at: editor.document.lineCount / 2).range.location
        editor.textView.setSelectedRange(NSRange(location: middle + 5, length: 0))
        editor.textView.scrollRangeToVisible(editor.textView.selectedRange())
        layOut()

        var typing: [Duration] = []
        for _ in 0..<200 {
            typing.append(
                clock.measure {
                    editor.textView.insertText("a", replacementRange: editor.textView.selectedRange())
                    layOut()
                })
        }
        var caret: [Duration] = []
        for _ in 0..<100 {
            caret.append(
                clock.measure {
                    editor.textView.moveDown(nil)
                    layOut()
                })
        }
        typing.sort()
        caret.sort()
        print("Editor, 10,000 lines: open \(open), typing p95 \(typing[190]), caret p95 \(caret[95])")
        #expect(open < .seconds(3))
        #expect(typing[190] < .milliseconds(50))
        #expect(caret[95] < .milliseconds(50))
        #expect(editor.textView.textLayoutManager != nil)
    }
}
