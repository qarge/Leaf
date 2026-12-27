// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Testing

@testable import Editor

@Suite struct FindMatchesTests {
    @Test func everyOccurrenceIsFoundWhateverItsCaseAndAccents() {
        let text = "Café au lait, CAFE, кофе"
        #expect(
            FindMatches.ranges(of: "cafe", in: text) == [
                NSRange(location: 0, length: 4), NSRange(location: 14, length: 4),
            ])
        #expect(FindMatches.ranges(of: "КОФЕ", in: text) == [NSRange(location: 20, length: 4)])
        #expect(FindMatches.ranges(of: "", in: text).isEmpty)
        #expect(FindMatches.ranges(of: "tea", in: text).isEmpty)
    }

    @Test func matchesFollowOneAnotherWithoutOverlapping() {
        #expect(FindMatches.ranges(of: "aa", in: "aaaa").map(\.location) == [0, 2])
    }

    @Test func theMatchAfterTheCaretComesFirstAndTheLastWrapsAround() {
        let ranges = [NSRange(location: 2, length: 1), NSRange(location: 10, length: 1)]
        #expect(FindMatches.index(nearest: 0, in: ranges) == 0)
        #expect(FindMatches.index(nearest: 5, in: ranges) == 1)
        #expect(FindMatches.index(nearest: 50, in: ranges) == 0)
        #expect(FindMatches.index(nearest: 0, in: []) == nil)

        #expect(FindMatches.index(1, steppedBy: 1, count: 2) == 0)
        #expect(FindMatches.index(0, steppedBy: -1, count: 2) == 1)
        #expect(FindMatches.index(0, steppedBy: 1, count: 0) == nil)
    }

    /// A reminder's notification opens its note on the item's line, the whole line matched: a line that only
    /// starts with it, or any one of its words, is not the item.
    @Test func aReminderLineIsFoundByItsWholeText() {
        let text = "- [ ] Milk\n- [ ] Call Anna (@2026-10-16 15:00) later\r\n- [ ] Call Anna (@2026-10-16 15:00)"
        #expect(
            FindMatches.line("- [ ] Call Anna (@2026-10-16 15:00)", in: text) == NSRange(location: 54, length: 35))
        #expect(FindMatches.line("- [ ] Milk", in: text) == NSRange(location: 0, length: 10))
        #expect(FindMatches.line("- [ ] Gone", in: text) == nil)
    }
}

@Suite struct FindPatternTests {
    /// After an edit, only matches that appeared, went away or were touched by it need redrawing; those that only moved
    /// with the text keep their look (review RV-4).
    @Test func onlyMatchesTheEditChangedNeedRedrawing() {
        let range = { NSRange(location: $0, length: $1) }
        let old = [range(0, 3), range(10, 3), range(20, 3)]
        let typedBetween = FindMatches.changedRanges(
            old: old, new: [range(0, 3), range(12, 3), range(22, 3)], replaced: range(5, 0), delta: 2)
        #expect(typedBetween.isEmpty, "typing between matches moves them, nothing more")
        let typedAfter = FindMatches.changedRanges(
            old: old, new: [range(0, 3), range(10, 3), range(20, 3), range(30, 3)], replaced: range(30, 0), delta: 3)
        #expect(typedAfter == [range(30, 3)], "a new match is drawn")
        let broken = FindMatches.changedRanges(
            old: old, new: [range(0, 3), range(19, 3)], replaced: range(10, 1), delta: -1)
        #expect(broken == [range(10, 2)], "one broken by the edit is redrawn where its text now is")
    }

    /// A paragraph looks up its matches by binary search instead of walking all of them (audit CP-8).
    @Test func matchesOverlappingAParagraphAreFoundBySearching() {
        let matches = [
            NSRange(location: 0, length: 3), NSRange(location: 10, length: 3), NSRange(location: 20, length: 5),
        ]
        #expect(FindMatches.indices(overlapping: NSRange(location: 0, length: 5), in: matches) == 0..<1)
        #expect(FindMatches.indices(overlapping: NSRange(location: 11, length: 12), in: matches) == 1..<3)
        #expect(FindMatches.indices(overlapping: NSRange(location: 4, length: 5), in: matches).isEmpty)
        #expect(
            FindMatches.indices(overlapping: NSRange(location: 25, length: 5), in: matches).isEmpty,
            "touching is not overlapping")
        #expect(FindMatches.indices(overlapping: NSRange(location: 0, length: 100), in: matches) == 0..<3)
        #expect(FindMatches.indices(overlapping: NSRange(location: 3, length: 0), in: []).isEmpty)
    }

    /// Replace All replaces exactly what was found and counted, never the empty matches of `a*` (audit ED-4).
    @Test func replaceAllSkipsEmptyMatchesLikeFindDoes() {
        let pattern = FindMatches.Pattern("a*", isRegularExpression: true)
        #expect(pattern.ranges(in: "baaac").count == 1)
        #expect(pattern.replacingAll("X", in: "baaac") == "bXc")
        #expect(FindMatches.Pattern("(o)", isRegularExpression: true).replacingAll("[$1]", in: "foo") == "f[o][o]")
    }

    @Test func regularExpressionsFindAndReplaceWithGroups() {
        let text = "Call 2026-09-20, then 2026-10-01."
        let pattern = FindMatches.Pattern("(\\d{4})-(\\d{2})-(\\d{2})", isRegularExpression: true)
        #expect(pattern.ranges(in: text).count == 2)
        #expect(pattern.replacingAll("$3.$2.$1", in: text) == "Call 20.09.2026, then 01.10.2026.")
        #expect(!pattern.isBroken)
    }

    /// `^` and `$` stand for the start and the end of every line, whatever breaks the lines.
    @Test(arguments: ["\n", "\r\n"]) func anchorsMatchAtEveryLine(lineBreak: String) throws {
        let text = ["- milk", "", "- eggs"].joined(separator: lineBreak)
        let starts = FindMatches.Pattern("^- ", isRegularExpression: true)
        let last = (text as NSString).length - 6
        #expect(starts.ranges(in: text) == [NSRange(location: 0, length: 2), NSRange(location: last, length: 2)])
        #expect(starts.replacement("* ", for: NSRange(location: last, length: 2), in: text) == "* ")
        #expect(
            starts.replacingAll("* ", in: text) == ["* milk", "", "* eggs"].joined(separator: lineBreak))
        #expect(
            FindMatches.Pattern("(\\w)$", isRegularExpression: true).replacingAll("$1.", in: text)
                == ["- milk.", "", "- eggs."].joined(separator: lineBreak))
        #expect(
            FindMatches.Pattern("^.+$", isRegularExpression: true).replacingAll("x", in: text)
                == ["x", "", "x"].joined(separator: lineBreak), "the line break stays")
    }

    /// What an expression looks at around its match counts when one match is replaced too, not only in Replace All.
    @Test(arguments: ["(foo)(?=bar)", "(?<=x)(foo)", "\\B(foo)\\B"])
    func oneMatchIsReplacedAsInReplaceAll(query: String) {
        let pattern = FindMatches.Pattern(query, isRegularExpression: true)
        let text = "xfoobar"
        let match = NSRange(location: 1, length: 3)
        #expect(pattern.ranges(in: text) == [match])
        #expect(pattern.replacement("[$1]", for: match, in: text) == "[foo]")
        #expect(pattern.replacingAll("[$1]", in: text) == "x[foo]bar")
    }

    /// A group that never gives back (`++`, `(?>…)`) looks past the match's end before another branch takes it.
    @Test(arguments: [("(\\d++)(?!px)|(\\d)", "12px"), ("(?>(a+))(?=a)|(aa)", "aaac")])
    func oneMatchFillsTheSameGroupsAsReplaceAll(query: String, text: String) throws {
        let pattern = FindMatches.Pattern(query, isRegularExpression: true)
        let match = try #require(pattern.ranges(in: text).first)
        let one = pattern.replacement("<$1|$2>", for: match, in: text)
        #expect(pattern.replacingAll("<$1|$2>", in: text).hasPrefix(one))
    }

    @Test func aBrokenExpressionFindsNothing() {
        let pattern = FindMatches.Pattern("(unclosed", isRegularExpression: true)
        #expect(pattern.isBroken)
        #expect(pattern.ranges(in: "(unclosed text").isEmpty)
        #expect(pattern.replacingAll("x", in: "(unclosed text") == "(unclosed text")
    }

    @Test func plainQueriesStillIgnoreCaseAndAccents() {
        let pattern = FindMatches.Pattern("cafe", isRegularExpression: false)
        #expect(pattern.ranges(in: "Café and CAFE").count == 2)
        #expect(pattern.replacingAll("tea", in: "Café and CAFE") == "tea and tea")
    }
}

@Suite struct EditorFindTests {
    private let editor = MarkdownEditor()

    @Test func findSelectsAndCountsMatches() {
        editor.load(marked: "‸one two\nTWO three")

        #expect(editor.find("two") == 2)
        #expect(editor.marked == "one «two»\nTWO three")
        #expect(editor.findProgress == (1, 2))

        editor.goToMatch(step: 1)
        #expect(editor.marked == "one two\n«TWO» three")
        #expect(editor.findProgress == (2, 2))

        editor.goToMatch(step: 1)  // wraps around
        #expect(editor.marked == "one «two»\nTWO three")

        editor.clearFind()
        #expect(editor.findProgress == (0, 0))
    }

    /// Matches must follow the text, or Replace edits the wrong characters or crashes (audit ED-3, CP-1).
    @Test func matchesFollowEditsMadeAfterFinding() throws {
        editor.load(marked: "‸foo bar foo")
        #expect(editor.find("foo") == 2)
        try editor.select(marked: "‸foo bar")
        editor.type("xyz ")
        #expect(editor.replaceCurrentMatch(with: "Q"))
        #expect(editor.text.contains("Q bar") || editor.text.hasSuffix("bar Q"), "a real match was replaced")
        #expect(editor.text.hasPrefix("xyz "), "the typed text is untouched")
        #expect(!editor.text.contains("Qo"), "never a range shifted by the edit")

        editor.textView.selectAll(nil)
        editor.type("x")
        #expect(!editor.replaceCurrentMatch(with: "Q"), "nothing left to replace, and no crash")
        #expect(editor.text == "x")
    }

    @Test func loadingAnotherNoteForgetsTheMatches() {
        editor.load("cat cat cat")
        #expect(editor.find("cat") == 3)
        editor.load("a")
        #expect(editor.findProgress == (0, 0))
        #expect(!editor.replaceCurrentMatch(with: "dog"))
        #expect(editor.text == "a")
    }

    @Test func replacingAfterUndoFindsTheMatchesAgain() {
        editor.load(marked: "‸cat cat cat")
        editor.find("cat")
        #expect(editor.replaceCurrentMatch(with: "tiger"))
        endUndoGroup()
        editor.textView.undoManager?.undo()
        #expect(editor.text == "cat cat cat")
        #expect(editor.replaceCurrentMatch(with: "tiger"))
        #expect(["tiger cat cat", "cat tiger cat", "cat cat tiger"].contains(editor.text))
    }

    @Test func oneMatchIsReplacedAndThenAllOfThem() {
        editor.load(marked: "‸one two\nTWO three two")
        #expect(editor.find("two") == 3)

        #expect(editor.replaceCurrentMatch(with: "2"))
        #expect(editor.text == "one 2\nTWO three two")
        #expect(editor.findProgress.total == 2)

        endUndoGroup()
        #expect(editor.replaceAllMatches(with: "2") == 2)
        #expect(editor.text == "one 2\n2 three 2")
        #expect(editor.document.string == editor.text, "the parser follows")

        editor.textView.undoManager?.undo()
        #expect(editor.text == "one 2\nTWO three two", "undo takes back Replace All in one step")
    }

    @Test func regularExpressionReplacementUsesGroups() {
        editor.load("2026-09-20")
        #expect(editor.find("(\\d{4})-(\\d{2})-(\\d{2})", isRegularExpression: true) == 1)
        #expect(editor.replaceAllMatches(with: "$3.$2.$1") == 1)
        #expect(editor.text == "20.09.2026")
    }

    @Test func matchesAreHighlightedInTheShownText() throws {
        editor.load("one two three")
        editor.find("two")
        #expect(try editor.shown(.backgroundColor, at: "‸two") as NSColor? != nil, "the match is highlighted")
        #expect(try editor.shown(.backgroundColor, at: "‸one") as NSColor? == nil, "the rest is not")
    }
}
