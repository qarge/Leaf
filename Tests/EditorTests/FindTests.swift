// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import AppKit
import Testing

@testable import Editor

struct FindMatchesTests {
    @Test func findsEveryOccurrenceIgnoringCaseAndAccents() {
        let text = "Café au lait, CAFE, кофе"
        #expect(
            FindMatches.ranges(of: "cafe", in: text) == [
                NSRange(location: 0, length: 4), NSRange(location: 14, length: 4),
            ])
        #expect(FindMatches.ranges(of: "КОФЕ", in: text) == [NSRange(location: 20, length: 4)])
        #expect(FindMatches.ranges(of: "", in: text).isEmpty)
        #expect(FindMatches.ranges(of: "tea", in: text).isEmpty)
    }

    @Test func overlappingAndRepeatedMatches() {
        #expect(FindMatches.ranges(of: "aa", in: "aaaa").map(\.location) == [0, 2])
    }

    @Test func picksTheMatchAfterTheCaretAndWrapsAround() {
        let ranges = [NSRange(location: 2, length: 1), NSRange(location: 10, length: 1)]
        #expect(FindMatches.index(nearest: 0, in: ranges) == 0)
        #expect(FindMatches.index(nearest: 5, in: ranges) == 1)
        #expect(FindMatches.index(nearest: 50, in: ranges) == 0)
        #expect(FindMatches.index(nearest: 0, in: []) == nil)

        #expect(FindMatches.index(1, steppedBy: 1, count: 2) == 0)
        #expect(FindMatches.index(0, steppedBy: -1, count: 2) == 1)
        #expect(FindMatches.index(0, steppedBy: 1, count: 0) == nil)
    }
}

@MainActor
struct EditorFindTests {
    let editor = MarkdownEditor()

    @Test func findSelectsAndCountsMatches() {
        editor.load("one two\nTWO three")
        editor.textView.setSelectedRange(NSRange(location: 0, length: 0))

        #expect(editor.find("two") == 2)
        #expect(editor.textView.selectedRange() == NSRange(location: 4, length: 3))
        #expect(editor.findProgress == (1, 2))

        editor.goToMatch(step: 1)
        #expect(editor.textView.selectedRange() == NSRange(location: 8, length: 3))
        #expect(editor.findProgress == (2, 2))

        editor.goToMatch(step: 1)  // wraps around
        #expect(editor.textView.selectedRange() == NSRange(location: 4, length: 3))

        editor.clearFind()
        #expect(editor.findProgress == (0, 0))
    }

    @Test func matchesAreHighlightedInTheShownText() throws {
        editor.load("one two three")
        editor.find("two")

        let range = NSRange(location: 0, length: editor.text.utf16.count)
        let paragraph = try #require(
            editor.textContentStorage(editor.textView.textContentStorage!, textParagraphWith: range)?.attributedString)
        let background = paragraph.attribute(.backgroundColor, at: 4, effectiveRange: nil) as? NSColor
        #expect(background != nil, "the match is highlighted")
        #expect(paragraph.attribute(.backgroundColor, at: 0, effectiveRange: nil) == nil, "the rest is not")
    }
}
