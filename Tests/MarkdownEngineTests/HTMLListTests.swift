// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Testing

@testable import MarkdownEngine

/// Lists and quotes in the HTML export, which PDF and rich text are made from.
@Suite struct HTMLListTests {
    private func html(_ markdown: String) -> String {
        MarkdownDocument(markdown).htmlBody.replacing("\n", with: "")
    }

    /// A blank line ends a list, and the next item's number goes on from there.
    @Test func aNumberedListStartsAtItsFirstNumber() {
        #expect(html("1. a\n\n2. b") == "<ol><li>a</li></ol><ol start=\"2\"><li>b</li></ol>")
        #expect(html("3) c\n4) d") == "<ol start=\"3\"><li>c</li><li>d</li></ol>")
        #expect(html("0. zero") == "<ol start=\"0\"><li>zero</li></ol>")
    }

    /// Code that starts an item is part of it, and the numbers go on.
    @Test func codeThatStartsAnItemStaysInTheItem() {
        #expect(
            html("1. a\n2. ```sh\n   ls\n   ```\n3. b")
                == "<ol><li>a</li><li><pre><code class=\"language-sh\">   ls</code></pre></li><li>b</li></ol>")
        #expect(
            html("- [x] ```\nls\n```")
                == "<ul><li class=\"task\"><input type=\"checkbox\" disabled checked> <pre><code>ls</code></pre></li></ul>"
        )
    }

    /// An empty line of a quote is part of it, as in the editor; a line without its marker ends it.
    @Test func anEmptyLineOfAQuoteKeepsTheQuoteOpen() {
        let quote = "<blockquote class=\"quote\">"
        #expect(html("> a\n>\n> b") == quote + "<p>a</p><p>b</p></blockquote>")
        #expect(html("> a\n\n> b") == quote + "<p>a</p></blockquote>" + quote + "<p>b</p></blockquote>")
        #expect(html("> > a\n>\n> b") == quote + quote + "<p>a</p></blockquote><p>b</p></blockquote>")
        #expect(html(">\n> [!tip] a") == "<blockquote class=\"quote callout tip\"><p>a</p></blockquote>")
    }

    /// A callout has its own colour, so it is a box of its own.
    @Test(arguments: ["\n", "\n>\n"]) func aCalloutInAQuoteStartsItsOwnBox(between: String) {
        #expect(
            html("> [!note] a" + between + "> [!tip] b")
                == "<blockquote class=\"quote callout note\"><p>a</p></blockquote>"
                + "<blockquote class=\"quote callout tip\"><p>b</p></blockquote>")
    }

    private func box(_ type: String, _ content: String) -> String {
        "<blockquote class=\"quote\(type)\">\(content)</blockquote>"
    }

    /// It stands in the quote around it, which goes on after it.
    @Test func aCalloutInsideAQuoteLeavesTheQuoteAsItIs() {
        let todo = box(" callout todo", "<p>b</p>")
        #expect(html("> [!question] a\n> > [!todo] b") == box(" callout question", "<p>a</p>" + todo))
        #expect(html("> a\n> > [!todo] b\n> c") == box("", "<p>a</p>" + todo + "<p>c</p>"))
        #expect(
            html("> a\n> > [!todo] b\n> [!todo] c")
                == box("", "<p>a</p>" + todo) + box(" callout todo", "<p>c</p>"))
        #expect(
            html("> a\n> > [!todo] b\n> > [!tip] c") == box("", "<p>a</p>" + todo + box(" callout tip", "<p>c</p>")))
    }

    /// Only the innermost of the quotes its first line opens is the callout, and a quote opened later in it is plain.
    @Test func onlyACalloutsOwnQuoteIsDrawnAsOne() {
        let todo = box(" callout todo", "<p>b</p>")
        #expect(html("> > [!todo] b\n> c") == box("", todo + "<p>c</p>"))
        #expect(html("> [!todo] a\n> > b") == box(" callout todo", "<p>a</p>" + box("", "<p>b</p>")))
        #expect(
            html("> a\n> > [!todo] b\n> c\n> > d")
                == box("", "<p>a</p>" + todo + "<p>c</p>" + box("", "<p>d</p>")))
    }

    /// The parser ends it there, in a block of code too, and the editor draws what follows as a quote of its own.
    @Test(arguments: ["~~~", "> ~~~"]) func aLineOutsideTheQuotesEndsTheCallout(closing: String) {
        let code = "<pre><code>code</code></pre>"
        #expect(
            html("> [!note] a\n> ~~~\ncode\n\(closing)\n> b")
                == box(" callout note", "<p>a</p>" + code) + box("", "<p>b</p>"))
        #expect(
            html("> [!note] a\n> ~~~\ncode\n\(closing)\n>\n> [!note] b")
                == box(" callout note", "<p>a</p>" + code) + box(" callout note", "<p>b</p>"))
    }

    @Test func anItemOfTheOtherKindStartsAListOfItsOwn() {
        #expect(html("- a\n1. b\n- c") == "<ul><li>a</li></ul><ol><li>b</li></ol><ul><li>c</li></ul>")
        #expect(
            html("- a\n  - b\n  1. c\n- d")
                == "<ul><li>a<ul><li>b</li></ul><ol><li>c</li></ol></li><li>d</li></ul>")
    }
}
