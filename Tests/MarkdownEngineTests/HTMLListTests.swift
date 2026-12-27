// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Testing

@testable import MarkdownEngine

/// Lists in the HTML export, which PDF and rich text are made from.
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

    @Test func anItemOfTheOtherKindStartsAListOfItsOwn() {
        #expect(html("- a\n1. b\n- c") == "<ul><li>a</li></ul><ol><li>b</li></ol><ul><li>c</li></ul>")
        #expect(
            html("- a\n  - b\n  1. c\n- d")
                == "<ul><li>a<ul><li>b</li></ul><ol><li>c</li></ol></li><li>d</li></ul>")
    }
}
