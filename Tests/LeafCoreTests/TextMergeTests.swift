// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import LeafCore

struct TextMergeTests {
    let base = "# Plan\none\ntwo\nthree\nfour"

    @Test func changesToDifferentLinesBothLand() {
        let ours = "# Plan\nONE\ntwo\nthree\nfour"
        let theirs = "# Plan\none\ntwo\nthree\nFOUR"
        #expect(TextMerge.merge(base: base, ours: ours, theirs: theirs) == "# Plan\nONE\ntwo\nthree\nFOUR")
    }

    @Test func insertionsAndDeletionsElsewhereBothLand() {
        let ours = "# Plan\none\ntwo\ntwo and a half\nthree\nfour"
        let theirs = "# Plan\ntwo\nthree\nfour\nfive"
        #expect(
            TextMerge.merge(base: base, ours: ours, theirs: theirs)
                == "# Plan\ntwo\ntwo and a half\nthree\nfour\nfive")
    }

    @Test func theSameLineChangedTwoWaysIsAConflict() {
        #expect(
            TextMerge.merge(base: base, ours: "# Plan\n1\ntwo\nthree\nfour", theirs: "# Plan\nI\ntwo\nthree\nfour")
                == nil)
        #expect(TextMerge.merge(base: "a", ours: "a\nmine", theirs: "a\ntheirs") == nil, "both appended")
    }

    @Test func theSameChangeOnBothSidesIsFine() {
        let both = "# Plan\none\n2\nthree\nfour"
        #expect(TextMerge.merge(base: base, ours: both, theirs: both) == both)
    }

    @Test func lineBreaksAndCharactersSurviveExactly() {
        let base = "Привет\r\nмир 👋🏽\r\nend"
        let ours = "Привет!\r\nмир 👋🏽\r\nend"
        let theirs = "Привет\r\nмир 👋🏽\r\nend\r\n"
        #expect(TextMerge.merge(base: base, ours: ours, theirs: theirs) == "Привет!\r\nмир 👋🏽\r\nend\r\n")
    }

    @Test func oneSideUnchangedGivesTheOther() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let edited = randomEdit(of: base, using: &generator)
            #expect(TextMerge.merge(base: base, ours: edited, theirs: base) == edited)
            #expect(TextMerge.merge(base: base, ours: base, theirs: edited) == edited)
        }
    }

    @Test func caretFollowsTheTextAroundIt() {
        let old = "line one\nline two"
        #expect(TextMerge.position(4, from: old, to: old + "\nline three") == 4, "a change after the caret")
        #expect(TextMerge.position(12, from: old, to: "new first line\n" + old) == 27, "a change before it")
        #expect(TextMerge.position(12, from: old, to: "x") == 1, "nothing to hold on to")
    }

    private func randomEdit(of text: String, using generator: inout some RandomNumberGenerator) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for _ in 0..<Int.random(in: 1...4, using: &generator) {
            let index = Int.random(in: 0...lines.count, using: &generator)
            switch Int.random(in: 0..<3, using: &generator) {
            case 0: lines.insert("new \(index)", at: index)
            case 1 where index < lines.count: lines.remove(at: index)
            default: if index < lines.count { lines[index] += "!" }
            }
        }
        return lines.joined(separator: "\n")
    }
}
