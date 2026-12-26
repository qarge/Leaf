// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct BlockTests {
    // MARK: Headings

    @Test(arguments: [("# One", 1), ("## Two", 2), ("###### Six", 6), ("   ### Indented", 3), ("#", 1), ("## ", 2)])
    func aHeadingHasTheLevelOfItsMarker(text: String, level: Int) {
        #expect(info(text).block == .heading(level: level))
    }

    @Test(arguments: ["#hashtag", "####### seven", "    # four spaces", "\\# escaped"])
    func aMalformedMarkerIsNotAHeading(text: String) {
        #expect(info(text).block == .paragraph)
    }

    @Test func headingMarkersAndTheClosingSequenceAreSyntax() {
        #expect(
            spans("## Title ##") == [
                Pair(.syntax, "## "), Pair(.heading(level: 2), "Title"), Pair(.syntax, " ##"),
            ])
        #expect(spans("# C#") == [Pair(.syntax, "# "), Pair(.heading(level: 1), "C#")])
    }

    @Test func headingContentHasInlineSyntax() {
        #expect(styled("# A **bold** idea") == [Pair(.heading(level: 1), "A **bold** idea"), Pair(.strong, "bold")])
    }

    // MARK: Thematic breaks

    @Test(arguments: ["---", "***", "___", "- - -", " *  *  * ", "-----"])
    func threeOrMoreMarksAreAThematicBreak(text: String) {
        #expect(info(text).block == .thematicBreak)
        #expect(spans(text) == [Pair(.thematicBreak, text)])
    }

    @Test(arguments: ["--", "-*-", "--- a", "***bold***"])
    func fewerOrMixedMarksAreNotAThematicBreak(text: String) {
        #expect(info(text).block != .thematicBreak)
    }

    // MARK: Fenced code

    @Test func aFencedCodeBlockHasItsLanguageAndNoMarkdown() {
        let document = MarkdownDocument("```swift\nlet a = **1**\n```\nafter")
        #expect(document.line(at: 0).info.block == .fence(language: "swift", isOpening: true))
        #expect(document.line(at: 1).info.block == .code(language: "swift"))
        #expect(
            document.spans(inLineAt: 1).first == Span(.codeBlock(language: "swift"), NSRange(location: 0, length: 13)))
        #expect(!document.spans(inLineAt: 1).contains { $0.kind == .strong }, "no Markdown inside code")
        #expect(document.line(at: 2).info.block == .fence(language: "swift", isOpening: false))
        #expect(document.line(at: 3).info.block == .paragraph)
    }

    @Test func closingFenceMustBeAtLeastAsLongAndOfTheSameCharacter() {
        let document = MarkdownDocument("````\n```\n~~~~\n````")
        #expect(document.line(at: 1).info.block == .code(language: nil))
        #expect(document.line(at: 2).info.block == .code(language: nil))
        #expect(document.line(at: 3).info.block == .fence(language: nil, isOpening: false))
    }

    @Test func unclosedFenceRunsToTheEnd() {
        let document = MarkdownDocument("text\n~~~\n# not a heading\n- not a list")
        #expect(document.line(at: 2).info.block == .code(language: nil))
        #expect(document.line(at: 3).info.block == .code(language: nil))
    }

    @Test func backtickInInfoStringIsNotAFence() {
        #expect(info("``` a`b").block == .paragraph)
        #expect(info("~~~ a`b").block == .fence(language: "a`b", isOpening: true))
    }

    @Test func aFenceMayBeIndentedInAListItem() {
        let document = MarkdownDocument("- step\n  ```sh\n  ls\n  ```")
        #expect(document.line(at: 1).info.block == .fence(language: "sh", isOpening: true))
        #expect(document.line(at: 2).info.block == .code(language: "sh"))
        #expect(document.line(at: 3).info.block == .fence(language: "sh", isOpening: false))
    }

    // MARK: Lists

    @Test func bulletAndOrderedItemsHaveTheirMarkers() throws {
        let bullet = try #require(info("- item").listItem)
        #expect(bullet.marker == "-")
        #expect(bullet.number == nil)
        #expect(bullet.contentStart == 2)
        #expect(bullet.isChecked == nil)

        let ordered = try #require(info("12) twelve").listItem)
        #expect(ordered.marker == "12)")
        #expect(ordered.number == 12)
        #expect(ordered.isOrdered)
        #expect(ordered.contentStart == 4)
    }

    @Test func nestedIndentationIsCountedInColumns() {
        #expect(info("    * deep").listItem?.indent == 4)
        #expect(info("\t+ tab").listItem?.indent == 4)
        #expect(info("  \t- mixed").listItem?.indent == 4)
    }

    @Test func aCheckboxMakesAnItemATask() {
        #expect(info("- [ ] todo").listItem?.isChecked == false)
        #expect(info("* [x] done").listItem?.isChecked == true)
        #expect(info("1. [X] done").listItem?.isChecked == true)
        #expect(info("- [ ]").listItem?.isChecked == false)
        #expect(info("- [y] not a task").listItem?.isChecked == nil)
        #expect(info("- [ ]not a task").listItem?.isChecked == nil)
        #expect(
            spans("- [x] Done **now**") == [
                Pair(.listMarker(isOrdered: false), "-"), Pair(.taskMarker(isChecked: true), "[x]"),
                Pair(.syntax, "**"),
                Pair(.strong, "now"), Pair(.syntax, "**"),
            ])
    }

    @Test func emptyItemsKeepTheirMarker() {
        #expect(info("-").listItem?.contentStart == 1)
        #expect(info("- ").listItem?.contentStart == 2)
        #expect(info("3.").listItem?.number == 3)
    }

    @Test(arguments: ["-item", "*emphasis*", "1.5 million", "1234567890. too long", "+1 vote"])
    func aMalformedMarkerIsNotAListItem(text: String) {
        #expect(info(text).listItem == nil)
    }

    // MARK: Quotes and callouts

    @Test func quotesNest() {
        #expect(info("> quote").quoteDepth == 1)
        #expect(info("> > nested").quoteDepth == 2)
        #expect(info(">>tight").quoteDepth == 2)
        #expect(
            spans("> - [ ] task").prefix(3) == [
                Pair(.quoteMarker, "> "), Pair(.listMarker(isOrdered: false), "-"),
                Pair(.taskMarker(isChecked: false), "[ ]"),
            ])
        #expect(info(">").block == .blank)
    }

    @Test func aCalloutGoesOnToTheEndOfItsQuote() {
        let document = MarkdownDocument("> [!WARNING]- Careful **now**\n> body\n>\n> more\n\n> plain quote")
        #expect(document.line(at: 0).info.callout == "warning")
        #expect(
            document.spans(inLineAt: 0).prefix(2) == [
                Span(.quoteMarker, NSRange(location: 0, length: 2)),
                Span(.calloutMarker(type: "warning"), NSRange(location: 2, length: 11)),
            ])
        #expect(document.line(at: 1).info.callout == "warning")
        #expect(document.line(at: 2).info.callout == "warning")
        #expect(document.line(at: 3).info.callout == "warning")
        #expect(document.line(at: 4).info.callout == nil)
        #expect(document.line(at: 5).info.callout == nil)
    }

    @Test(arguments: ["[!note] not quoted", "> [!] empty", "> [!note]x"])
    func aMalformedHeaderIsNotACallout(text: String) {
        #expect(info(text).callout == nil)
    }

    // MARK: Lines

    @Test func aLineOfSpacesIsBlankAndTextIsAParagraph() {
        #expect(info("").block == .blank)
        #expect(info(" \t ").block == .blank)
        #expect(info("text").block == .paragraph)
    }
}
