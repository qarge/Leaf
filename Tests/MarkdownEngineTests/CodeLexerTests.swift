// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct CodeLexerTests {
    /// Tokens of line `line` of a fenced block, as (token, text) pairs.
    private static func tokens(_ language: String, _ code: String, line: Int = 0) -> [Pair] {
        let text = "```\(language)\n\(code)\n```"
        let document = MarkdownDocument(text)
        let lineRange = document.line(at: line + 1).range
        let lineText = (text as NSString).substring(with: lineRange) as NSString
        return document.spans(inLineAt: line + 1).compactMap { span in
            guard case .codeToken = span.kind else { return nil }
            return Pair(span.kind, lineText.substring(with: span.range))
        }
    }

    private static func token(_ token: CodeToken, _ text: String) -> Pair { Pair(.codeToken(token), text) }

    @Test func swiftCodeHasItsTokens() {
        #expect(
            Self.tokens("swift", #"let name: String = "a\"b" // note"#) == [
                Self.token(.keyword, "let"), Self.token(.type, "String"), Self.token(.string, #""a\"b""#),
                Self.token(.comment, "// note"),
            ])
        #expect(
            Self.tokens("swift", "@MainActor func run() { #if DEBUG }") == [
                Self.token(.keyword, "@MainActor"), Self.token(.keyword, "func"), Self.token(.function, "run"),
                Self.token(.keyword, "#if"),
                Self.token(.type, "DEBUG"),
            ])
    }

    @Test func numbersKeepTheirPrefixAndExponent() {
        #expect(
            Self.tokens("c", "x1 = 0x1F + 3.14e-2 + .5;") == [
                Self.token(.number, "0x1F"), Self.token(.number, "3.14e-2"), Self.token(.number, ".5"),
            ])
    }

    @Test func blockCommentsSpanLines() {
        let code = "int a; /* start\nstill a comment \"x\"\nend */ int b;"
        #expect(Self.tokens("c", code, line: 0) == [Self.token(.keyword, "int"), Self.token(.comment, "/* start")])
        #expect(Self.tokens("c", code, line: 1) == [Self.token(.comment, "still a comment \"x\"")])
        #expect(Self.tokens("c", code, line: 2) == [Self.token(.comment, "end */"), Self.token(.keyword, "int")])
    }

    @Test func multilineStringsSpanLines() {
        let code = "def f():\n    \"\"\"Doc\n    # not a comment\n    \"\"\"\n    return None"
        #expect(Self.tokens("python", code, line: 1) == [Self.token(.string, "\"\"\"Doc")])
        #expect(Self.tokens("py", code, line: 2) == [Self.token(.string, "    # not a comment")])
        #expect(Self.tokens("py", code, line: 3) == [Self.token(.string, "    \"\"\"")])
        #expect(Self.tokens("py", code, line: 4) == [Self.token(.keyword, "return"), Self.token(.keyword, "None")])
        #expect(Self.tokens("js", "const s = `a\nb ${x}`;", line: 1) == [Self.token(.string, "b ${x}`")])
    }

    @Test func fenceEndsOpenLexerState() {
        let document = MarkdownDocument("```c\n/* open\n```\n**bold**")
        #expect(document.line(at: 3).info.block == .paragraph)
        #expect(document.spans(inLineAt: 3).contains { $0.kind == .strong })
    }

    @Test func dataFormatsMarkTheirKeys() {
        #expect(
            Self.tokens("json", #"{"name": "Leaf", "ok": true, "n": 3}"#) == [
                Self.token(.property, #""name""#), Self.token(.string, #""Leaf""#), Self.token(.property, #""ok""#),
                Self.token(.keyword, "true"), Self.token(.property, #""n""#), Self.token(.number, "3"),
            ])
        #expect(
            Self.tokens("yaml", "build-dir: out#1 # comment") == [
                Self.token(.property, "build-dir"), Self.token(.comment, "# comment"),
            ])
        #expect(
            Self.tokens("css", "@media screen { a { background-color: red; } } /* x */") == [
                Self.token(.keyword, "@media"), Self.token(.property, "background-color"),
                Self.token(.comment, "/* x */"),
            ])
    }

    @Test func markupShellAndSQLHaveTheirTokens() {
        #expect(
            Self.tokens("html", #"<a href="https://x">link</a> <!-- note -->"#) == [
                Self.token(.keyword, "a"), Self.token(.property, "href"), Self.token(.string, #""https://x""#),
                Self.token(.keyword, "a"),
                Self.token(.comment, "<!-- note -->"),
            ])
        #expect(
            Self.tokens("sh", #"echo "$HOME" $# ${PATH} # done"#) == [
                Self.token(.keyword, "echo"), Self.token(.string, #""$HOME""#), Self.token(.property, "$#"),
                Self.token(.property, "${PATH}"),
                Self.token(.comment, "# done"),
            ])
        #expect(
            Self.tokens("SQL", "SELECT name FROM notes WHERE id = 'a' -- all") == [
                Self.token(.keyword, "SELECT"), Self.token(.keyword, "FROM"), Self.token(.keyword, "WHERE"),
                Self.token(.string, "'a'"),
                Self.token(.comment, "-- all"),
            ])
    }

    @Test func unknownOrMissingLanguageIsPlain() {
        #expect(Self.tokens("", "let x = 1 // c").isEmpty)
        #expect(Self.tokens("brainfuck", "let x = 1").isEmpty)
    }

    @Test func typingACommentOpenerReparsesFollowingCodeLines() {
        let text = "```swift\nlet a = 1\nlet b = 2\nlet c = 3\n```\nafter"
        let document = MarkdownDocument(text)
        let changed = document.replaceCharacters(in: NSRange(location: 9, length: 0), with: "/* ")
        #expect(changed.contains(3), "lines below the edit are re-highlighted")
        #expect(document.spans(inLineAt: 3).contains { $0.kind == .codeToken(.comment) })
        #expect(document.line(at: 5).info.block == .paragraph)
    }
}
