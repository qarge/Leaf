// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation
import Testing

@testable import MarkdownEngine

@Suite struct CodeLexerTests {
    /// Tokens of line `line` of a fenced block, as (token, text) pairs.
    static func tokens(_ language: String, _ code: String, line: Int = 0) -> [Pair] {
        let text = "```\(language)\n\(code)\n```"
        let document = MarkdownDocument(text)
        let lineRange = document.line(at: line + 1).range
        let lineText = (text as NSString).substring(with: lineRange) as NSString
        return document.spans(inLineAt: line + 1).compactMap { span in
            guard case .codeToken = span.kind else { return nil }
            return Pair(span.kind, lineText.substring(with: span.range))
        }
    }

    static func t(_ token: CodeToken, _ text: String) -> Pair { Pair(.codeToken(token), text) }

    @Test func swift() {
        #expect(
            Self.tokens("swift", #"let name: String = "a\"b" // note"#) == [
                Self.t(.keyword, "let"), Self.t(.type, "String"), Self.t(.string, #""a\"b""#),
                Self.t(.comment, "// note"),
            ])
        #expect(
            Self.tokens("swift", "@MainActor func run() { #if DEBUG }") == [
                Self.t(.keyword, "@MainActor"), Self.t(.keyword, "func"), Self.t(.function, "run"),
                Self.t(.keyword, "#if"),
                Self.t(.type, "DEBUG"),
            ])
    }

    @Test func numbers() {
        #expect(
            Self.tokens("c", "x1 = 0x1F + 3.14e-2 + .5;") == [
                Self.t(.number, "0x1F"), Self.t(.number, "3.14e-2"), Self.t(.number, ".5"),
            ])
    }

    @Test func blockCommentsSpanLines() {
        let code = "int a; /* start\nstill a comment \"x\"\nend */ int b;"
        #expect(Self.tokens("c", code, line: 0) == [Self.t(.keyword, "int"), Self.t(.comment, "/* start")])
        #expect(Self.tokens("c", code, line: 1) == [Self.t(.comment, "still a comment \"x\"")])
        #expect(Self.tokens("c", code, line: 2) == [Self.t(.comment, "end */"), Self.t(.keyword, "int")])
    }

    @Test func multilineStrings() {
        let code = "def f():\n    \"\"\"Doc\n    # not a comment\n    \"\"\"\n    return None"
        #expect(Self.tokens("python", code, line: 1) == [Self.t(.string, "\"\"\"Doc")])
        #expect(Self.tokens("py", code, line: 2) == [Self.t(.string, "    # not a comment")])
        #expect(Self.tokens("py", code, line: 3) == [Self.t(.string, "    \"\"\"")])
        #expect(Self.tokens("py", code, line: 4) == [Self.t(.keyword, "return"), Self.t(.keyword, "None")])
        #expect(Self.tokens("js", "const s = `a\nb ${x}`;", line: 1) == [Self.t(.string, "b ${x}`")])
    }

    @Test func fenceEndsOpenLexerState() {
        let document = MarkdownDocument("```c\n/* open\n```\n**bold**")
        #expect(document.line(at: 3).info.block == .paragraph)
        #expect(document.spans(inLineAt: 3).contains { $0.kind == .strong })
    }

    @Test func keysAndDataFormats() {
        #expect(
            Self.tokens("json", #"{"name": "Leaf", "ok": true, "n": 3}"#) == [
                Self.t(.property, #""name""#), Self.t(.string, #""Leaf""#), Self.t(.property, #""ok""#),
                Self.t(.keyword, "true"), Self.t(.property, #""n""#), Self.t(.number, "3"),
            ])
        #expect(
            Self.tokens("yaml", "build-dir: out#1 # comment") == [
                Self.t(.property, "build-dir"), Self.t(.comment, "# comment"),
            ])
        #expect(
            Self.tokens("css", "@media screen { a { background-color: red; } } /* x */") == [
                Self.t(.keyword, "@media"), Self.t(.property, "background-color"), Self.t(.comment, "/* x */"),
            ])
    }

    @Test func markupShellAndSQL() {
        #expect(
            Self.tokens("html", #"<a href="https://x">link</a> <!-- note -->"#) == [
                Self.t(.keyword, "a"), Self.t(.property, "href"), Self.t(.string, #""https://x""#),
                Self.t(.keyword, "a"),
                Self.t(.comment, "<!-- note -->"),
            ])
        #expect(
            Self.tokens("sh", #"echo "$HOME" $# ${PATH} # done"#) == [
                Self.t(.keyword, "echo"), Self.t(.string, #""$HOME""#), Self.t(.property, "$#"),
                Self.t(.property, "${PATH}"),
                Self.t(.comment, "# done"),
            ])
        #expect(
            Self.tokens("SQL", "SELECT name FROM notes WHERE id = 'a' -- all") == [
                Self.t(.keyword, "SELECT"), Self.t(.keyword, "FROM"), Self.t(.keyword, "WHERE"), Self.t(.string, "'a'"),
                Self.t(.comment, "-- all"),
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
