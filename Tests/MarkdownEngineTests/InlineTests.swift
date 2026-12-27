// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct InlineTests {
    // MARK: Emphasis

    @Test func strongAndEmphasisTakeStarsOrUnderscores() {
        #expect(spans("**bold**") == [Pair(.syntax, "**"), Pair(.strong, "bold"), Pair(.syntax, "**")])
        #expect(spans("*em*") == [Pair(.syntax, "*"), Pair(.emphasis, "em"), Pair(.syntax, "*")])
        #expect(styled("_em_ and __strong__") == [Pair(.emphasis, "em"), Pair(.strong, "strong")])
    }

    @Test func tripleDelimitersGiveStrongInsideEmphasis() {
        #expect(styled("***both***") == [Pair(.emphasis, "**both**"), Pair(.strong, "both")])
    }

    @Test func emphasisAndStrongNest() {
        #expect(styled("*a **b** c*") == [Pair(.emphasis, "a **b** c"), Pair(.strong, "b")])
        #expect(styled("**a *b* c**") == [Pair(.strong, "a *b* c"), Pair(.emphasis, "b")])
    }

    @Test func emphasisFollowsTheRuleOfThree() {
        #expect(styled("*foo**bar**baz*") == [Pair(.emphasis, "foo**bar**baz"), Pair(.strong, "bar")])
        #expect(styled("*foo**bar*") == [Pair(.emphasis, "foo**bar")])
    }

    @Test func emphasisNeedsItsDelimitersAgainstTheText() {
        #expect(styled("x * not emphasis *").isEmpty)
        #expect(styled("a * b * c").isEmpty)
        #expect(styled("**unclosed").isEmpty)
        #expect(styled("closed**").isEmpty)
        #expect(styled("a*b*c") == [Pair(.emphasis, "b")])  // intraword works with *
    }

    @Test func underscoresDoNotEmphasizeInsideWords() {
        #expect(styled("snake_case_name").isEmpty)
        #expect(styled("привет_мир_тест").isEmpty)
        #expect(styled("__init__") == [Pair(.strong, "init")])
        #expect(styled("(_quoted_)") == [Pair(.emphasis, "quoted")])
    }

    @Test func emphasisWorksInUnicodeTextAndBesideEmoji() {
        #expect(styled("**жирный** и _курсив_") == [Pair(.strong, "жирный"), Pair(.emphasis, "курсив")])
        #expect(styled("👍**bold**👍") == [Pair(.strong, "bold")])
        let document = MarkdownDocument("👨‍👩‍👧 **b**")
        #expect(document.spans(inLineAt: 0).first == Span(.syntax, NSRange(location: 9, length: 2)))
    }

    @Test func strikethroughAndHighlightNeedExactlyTwo() {
        #expect(spans("~~gone~~") == [Pair(.syntax, "~~"), Pair(.strikethrough, "gone"), Pair(.syntax, "~~")])
        #expect(spans("==marked==") == [Pair(.syntax, "=="), Pair(.highlight, "marked"), Pair(.syntax, "==")])
        #expect(styled("~one~ ~~~three~~~ =one= a == b == c").isEmpty)
        #expect(styled("**~~both~~**") == [Pair(.strong, "~~both~~"), Pair(.strikethrough, "both")])
    }

    // MARK: Code spans and escapes

    @Test func codeSpansHoldNoMarkdown() {
        #expect(spans("`code`") == [Pair(.syntax, "`"), Pair(.code, "code"), Pair(.syntax, "`")])
        #expect(styled("``a ` b``") == [Pair(.code, "a ` b")])
        #expect(styled("`*not emphasis*`") == [Pair(.code, "*not emphasis*")])
        #expect(styled("*a `*` b*") == [Pair(.emphasis, "a `*` b"), Pair(.code, "*")])
        #expect(styled("`unclosed").isEmpty)
        #expect(styled("``one` ").isEmpty)
    }

    @Test func aBackslashEscapesPunctuation() {
        #expect(spans("\\*not\\*") == [Pair(.syntax, "\\"), Pair(.syntax, "\\")])
        #expect(styled("\\**strong?**").isEmpty == false)  // escaped first star leaves "*strong?**"
        #expect(spans("a \\b c").isEmpty)  // letters cannot be escaped
        #expect(styled("\\`not code`").isEmpty)
    }

    // MARK: Links and images

    @Test func inlineLinksTakeTheirDestinationWithoutTheTitle() {
        #expect(
            spans("[Leaf](https://example.com)") == [
                Pair(.syntax, "["), Pair(.link(destination: "https://example.com"), "Leaf"),
                Pair(.syntax, "](https://example.com)"),
            ])
        #expect(styled("[t](<a b> \"title\")") == [Pair(.link(destination: "a b"), "t")])
        #expect(styled("[t](a(b)c 'x')") == [Pair(.link(destination: "a(b)c"), "t")])
        #expect(styled("[empty]()") == [Pair(.link(destination: ""), "empty")])
    }

    @Test func imagesTakeTheirSourceAndWidth() {
        #expect(
            spans("![a cat](cat.png)") == [
                Pair(.syntax, "!["), Pair(.image(source: "cat.png"), "a cat"), Pair(.syntax, "](cat.png)"),
            ])
        #expect(
            spans("![a cat|300](cat.png)") == [
                Pair(.syntax, "!["), Pair(.image(source: "cat.png", width: 300), "a cat"), Pair(.syntax, "|300"),
                Pair(.syntax, "](cat.png)"),
            ], "a width closing the alt text, as Obsidian writes it")
        #expect(
            spans("![|240x100](cat.png)").first(where: \.kind.isImage)
                == Pair(.image(source: "cat.png", width: 240), ""), "a height is left to the picture")
    }

    @Test(arguments: ["a|b", "a|", "a|0", "a|123456", "a 300", "a|3x"])
    func anAltTextThatEndsInNoWidthIsOnlyText(alt: String) {
        #expect(spans("![\(alt)](cat.png)").contains(Pair(.image(source: "cat.png"), alt)))
    }

    @Test func linkTextHasEmphasisButNoNestedLinks() {
        #expect(styled("[**b**](u)") == [Pair(.link(destination: "u"), "**b**"), Pair(.strong, "b")])
        #expect(styled("[a [b](c) d](e)") == [Pair(.link(destination: "c"), "b")])
        #expect(styled("*a [b* c](u)") == [Pair(.link(destination: "u"), "b* c")])
    }

    @Test(arguments: ["[not a link]", "[a](b", "[a] (b)", "[a](b c d)"])
    func bracketsWithoutADestinationAreNotALink(text: String) {
        #expect(styled(text).allSatisfy { if case .link = $0.kind { false } else { true } })
    }

    // MARK: URLs

    @Test func autolinksTakeTheAddressInTheirBrackets() {
        #expect(
            spans("<https://example.com/a?b=1>") == [
                Pair(.syntax, "<"), Pair(.url("https://example.com/a?b=1"), "https://example.com/a?b=1"),
                Pair(.syntax, ">"),
            ])
        #expect(styled("<mailto:me@example.org>") == [Pair(.url("mailto:me@example.org"), "mailto:me@example.org")])
        #expect(styled("<not a link> <x:y z>").isEmpty)
    }

    @Test func bareURLsEndBeforeClosingPunctuation() {
        #expect(
            styled("see https://example.com/path.") == [
                Pair(.url("https://example.com/path"), "https://example.com/path")
            ])
        #expect(styled("(www.example.com)") == [Pair(.url("http://www.example.com"), "www.example.com")])
        #expect(
            styled("https://en.wikipedia.org/wiki/Leaf_(disambiguation)") == [
                Pair(
                    .url("https://en.wikipedia.org/wiki/Leaf_(disambiguation)"),
                    "https://en.wikipedia.org/wiki/Leaf_(disambiguation)")
            ])
        #expect(styled("xhttps://no.example").isEmpty)
        #expect(styled("https:// nothing").isEmpty)
        #expect(
            styled("**https://example.com/a_b_c**") == [
                Pair(.url("https://example.com/a_b_c"), "https://example.com/a_b_c"),
                Pair(.strong, "https://example.com/a_b_c"),
            ])
    }

    /// An address in a link's text or a picture's alt text ends with it, and is part of that link, not one of its own.
    @Test func anAddressInALinksTextIsItsText() {
        #expect(
            styled("[Docs at https://example.com/docs](https://example.com/docs)")
                == [Pair(.link(destination: "https://example.com/docs"), "Docs at https://example.com/docs")])
        #expect(
            styled("![Logo www.acme.com](attachments/x.png) www.b.c")
                == [
                    Pair(.image(source: "attachments/x.png"), "Logo www.acme.com"),
                    Pair(.url("http://www.b.c"), "www.b.c"),
                ])
        #expect(styled("[a <https://b.c> d](u)") == [Pair(.link(destination: "u"), "a <https://b.c> d")])
        #expect(
            styled("[see https://example.com/a[1]]") == [
                Pair(.url("https://example.com/a[1]"), "https://example.com/a[1]")
            ], "brackets that are no link: the address ends at the one that closes them")
        #expect(
            styled("https://example.com/a]b") == [Pair(.url("https://example.com/a]b"), "https://example.com/a]b")])
    }

    // MARK: Robustness

    @Test(arguments: [
        String(repeating: "*a ", count: 5_000), String(repeating: "_", count: 10_000),
        String(repeating: "[", count: 5_000) + String(repeating: "]", count: 5_000),
        String(repeating: "**a*", count: 3_000), String(repeating: "`", count: 5_000) + "x",
    ])
    func aPathologicalLineIsParsedWithinASecond(line: String) {
        let elapsed = ContinuousClock().measure { _ = MarkdownDocument(line).spans(inLineAt: 0) }
        #expect(elapsed < .seconds(1), "slow on \(line.prefix(10))…: \(elapsed)")
    }

    // MARK: Tags and wiki links

    @Test func tagsNeedABoundaryAndALetter() {
        #expect(styled("todo #kitchen now") == [Pair(.tag("kitchen"), "#kitchen")])
        #expect(styled("#дом/кухня") == [Pair(.tag("дом/кухня"), "#дом/кухня")])
        #expect(styled("#a_b-c.") == [Pair(.tag("a_b-c"), "#a_b-c")], "the full stop ends it")
        #expect(styled("issue#12 and #1 and x#y") == [], "no tag after a word, and none starting with a digit")
    }

    /// Emoji beyond the first 65,536 code points are symbols like ✅, not letters of a tag (audit ED-11).
    @Test func emojiEndATagWhereverTheyAreEncoded() {
        #expect(styled("🔥#hot") == [Pair(.tag("hot"), "#hot")], "an emoji before # is a boundary")
        #expect(styled("#done👍") == [Pair(.tag("done"), "#done")], "and after the name it ends the tag")
        #expect(styled("✅#done") == [Pair(.tag("done"), "#done")], "as a BMP symbol always did")
        #expect(styled("#𝒜lpha") == [Pair(.tag("𝒜lpha"), "#𝒜lpha")], "letters outside the BMP still count")
    }

    @Test func wikiLinksTakeTheNameInsideTheBrackets() {
        #expect(
            spans("see [[Trip ideas]] later")
                == [Pair(.syntax, "[["), Pair(.wikiLink("Trip ideas"), "Trip ideas"), Pair(.syntax, "]]")])
        #expect(styled("[[]] and [[unclosed") == [], "empty and unclosed links are plain text")
        #expect(styled("[text](https://example.com)") == [Pair(.link(destination: "https://example.com"), "text")])
    }

    @Test func documentCollectsItsTagsInOrderWithoutRepeats() {
        let document = MarkdownDocument("#work now\nnothing here\n#home and #work again\n```\n#code\n```")
        #expect(document.tags == ["work", "home"])
        #expect(MarkdownDocument("#Work and #work").tags == ["Work"], "the same tag in another case counts once")
    }
}
