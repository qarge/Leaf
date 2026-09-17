// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import Foundation

/// A lexical category inside a fenced code block.
public enum CodeToken: Hashable, Sendable {
    case keyword
    case type
    case string
    case number
    case comment
    case function
    case property
}

/// A small table-driven lexer for syntax highlighting in fenced code blocks. It recognizes comments, strings,
/// numbers, keywords, capitalized types, function calls and keys, which is enough to colour notes; it is not
/// a parser. Its state (inside a block comment or a multi-line string) is carried from line to line in
/// `BlockState`, so edits re-highlight exactly the lines they affect.
enum CodeLexer {
    enum State: Hashable, Sendable {
        case normal
        case blockComment(close: String)
        case string(close: String)
    }

    struct Rules: Sendable {
        var keywords: Set<String> = []
        var caseInsensitiveKeywords = false
        var lineComments: [String] = []
        var blockComments: [(open: String, close: String)] = []
        /// Single-line strings with backslash escapes.
        var strings: [String] = ["\"", "'"]
        /// Strings that may span lines, closed by the same delimiter.
        var multilineStrings: [String] = []
        var capitalizedTypes = false
        /// `#include`, `#if`.
        var hashDirectives = false
        /// `@decorator`, `@media`, `@objc`.
        var atAttributes = false
        /// `$VAR`, `${VAR}`.
        var dollarVariables = false
        /// A name (or a string) directly followed by this character is a key: `"key":`, `key:`, `attr=`.
        var propertySeparator: UInt16?
        /// `<tag>` names.
        var tags = false
        /// Extra identifier characters besides letters, digits and `_`.
        var identifierCharacters: Set<UInt16> = []
    }

    // MARK: Languages

    static func rules(for language: String?) -> Rules? {
        guard let language else { return nil }
        return languages[language.lowercased()]
    }

    private static let languages: [String: Rules] = {
        var table: [String: Rules] = [:]
        func add(_ names: [String], _ rules: Rules) {
            for name in names { table[name] = rules }
        }
        func words(_ list: String) -> Set<String> { Set(list.split(separator: " ").map(String.init)) }

        let cComments = (lineComments: ["//"], blockComments: [(open: "/*", close: "*/")])

        var swift = Rules()
        swift.keywords = words(
            "associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private precedencegroup protocol public rethrows static struct subscript typealias var break case catch continue default defer do else fallthrough for guard if in repeat return throw switch where while as false is nil self Self super throws true try async await actor some any nonisolated isolated consume borrowing consuming macro package lazy weak unowned mutating nonmutating override required convenience final dynamic optional get set willSet didSet"
        )
        swift.lineComments = cComments.lineComments
        swift.blockComments = cComments.blockComments
        swift.strings = ["\""]
        swift.multilineStrings = ["\"\"\""]
        swift.capitalizedTypes = true
        swift.hashDirectives = true
        swift.atAttributes = true
        add(["swift"], swift)

        var python = Rules()
        python.keywords = words(
            "False None True and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield match case self"
        )
        python.lineComments = ["#"]
        python.multilineStrings = ["\"\"\"", "'''"]
        python.atAttributes = true
        add(["python", "py", "python3"], python)

        var javascript = Rules()
        javascript.keywords = words(
            "break case catch class const continue debugger default delete do else export extends false finally for function if import in instanceof let new null return super switch this throw true try typeof undefined var void while with yield async await of static get set"
        )
        javascript.lineComments = cComments.lineComments
        javascript.blockComments = cComments.blockComments
        javascript.multilineStrings = ["`"]
        javascript.atAttributes = true
        javascript.identifierCharacters = [0x24]  // $
        add(["javascript", "js", "jsx", "mjs", "cjs"], javascript)

        var typescript = javascript
        typescript.keywords.formUnion(
            words(
                "interface type enum implements namespace declare abstract private protected public readonly as any unknown never keyof infer is satisfies module string number boolean"
            ))
        typescript.capitalizedTypes = true
        add(["typescript", "ts", "tsx"], typescript)

        var json = Rules()
        json.keywords = words("true false null")
        json.strings = ["\""]
        json.propertySeparator = 0x3A  // :
        add(["json", "jsonc", "json5"], json)

        var shell = Rules()
        shell.keywords = words(
            "if then else elif fi case esac for while until do done in function return exit local export readonly declare echo cd set unset shift source alias true false"
        )
        shell.lineComments = ["#"]
        shell.dollarVariables = true
        add(["shell", "sh", "bash", "zsh", "fish"], shell)

        var go = Rules()
        go.keywords = words(
            "break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var true false nil iota"
        )
        go.lineComments = cComments.lineComments
        go.blockComments = cComments.blockComments
        go.multilineStrings = ["`"]
        add(["go", "golang"], go)

        var rust = Rules()
        rust.keywords = words(
            "as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while"
        )
        rust.lineComments = cComments.lineComments
        rust.blockComments = cComments.blockComments
        rust.strings = ["\""]  // a single quote also starts lifetimes ('a), so it is not a string here
        rust.capitalizedTypes = true
        rust.atAttributes = false
        add(["rust", "rs"], rust)

        var cFamily = Rules()
        cFamily.keywords = words(
            "auto break case char const continue default do double else enum extern float for goto if inline int long register restrict return short signed sizeof static struct switch typedef union unsigned void volatile while bool true false nullptr NULL class namespace template typename public private protected virtual override final new delete this throw try catch using operator friend explicit constexpr noexcept static_cast dynamic_cast const_cast reinterpret_cast decltype mutable self id nil YES NO"
        )
        cFamily.lineComments = cComments.lineComments
        cFamily.blockComments = cComments.blockComments
        cFamily.hashDirectives = true
        cFamily.atAttributes = true
        add(["c", "h", "cpp", "c++", "cc", "cxx", "hpp", "objc", "objective-c", "objectivec", "m", "mm"], cFamily)

        var csharp = Rules()
        csharp.keywords = words(
            "abstract as base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern false finally fixed float for foreach goto if implicit in int interface internal is lock long namespace new null object operator out override params private protected public readonly ref return sbyte sealed short sizeof stackalloc static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using virtual void volatile while var async await get set init record with"
        )
        csharp.lineComments = cComments.lineComments
        csharp.blockComments = cComments.blockComments
        csharp.multilineStrings = ["\"\"\""]
        csharp.capitalizedTypes = true
        csharp.hashDirectives = true
        add(["csharp", "cs", "c#"], csharp)

        var java = Rules()
        java.keywords = words(
            "abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for goto if implements import instanceof int interface long native new package private protected public return short static strictfp super switch synchronized this throw throws transient try void volatile while true false null var record sealed permits yield"
        )
        java.lineComments = cComments.lineComments
        java.blockComments = cComments.blockComments
        java.multilineStrings = ["\"\"\""]
        java.capitalizedTypes = true
        java.atAttributes = true
        add(["java"], java)

        var kotlin = Rules()
        kotlin.keywords = words(
            "as break class continue do else false for fun if in interface is null object package return super this throw true try typealias typeof val var when while by catch constructor companion data enum finally get import init inline internal lateinit open override private protected public sealed set suspend vararg"
        )
        kotlin.lineComments = cComments.lineComments
        kotlin.blockComments = cComments.blockComments
        kotlin.multilineStrings = ["\"\"\""]
        kotlin.capitalizedTypes = true
        kotlin.atAttributes = true
        add(["kotlin", "kt", "kts"], kotlin)

        var ruby = Rules()
        ruby.keywords = words(
            "BEGIN END alias and begin break case class def defined? do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require puts"
        )
        ruby.lineComments = ["#"]
        ruby.capitalizedTypes = true
        ruby.atAttributes = true
        add(["ruby", "rb"], ruby)

        var sql = Rules()
        sql.keywords = words(
            "select from where and or not insert into values update set delete create table drop alter add index view join left right inner outer full cross on as group by order having limit offset union all distinct null is in like between exists case when then else end primary key foreign references default unique check with returning desc asc count sum avg min max begin commit rollback transaction if integer int text varchar boolean date timestamp true false"
        )
        sql.caseInsensitiveKeywords = true
        sql.lineComments = ["--"]
        sql.blockComments = cComments.blockComments
        sql.strings = ["'", "\""]
        add(["sql", "sqlite", "postgresql", "postgres", "mysql"], sql)

        var yaml = Rules()
        yaml.keywords = words("true false null yes no on off")
        yaml.lineComments = ["#"]
        yaml.propertySeparator = 0x3A
        yaml.identifierCharacters = [0x2D, 0x2E]  // - .
        add(["yaml", "yml"], yaml)

        var html = Rules()
        html.blockComments = [(open: "<!--", close: "-->")]
        html.tags = true
        html.propertySeparator = 0x3D  // =
        html.identifierCharacters = [0x2D]
        add(["html", "xml", "svg", "plist", "xhtml"], html)

        var css = Rules()
        css.keywords = words("none auto inherit initial unset important")
        css.blockComments = cComments.blockComments
        css.atAttributes = true
        css.propertySeparator = 0x3A
        css.identifierCharacters = [0x2D]
        add(["css", "scss", "less"], css)

        return table
    }()

    // MARK: Lexing

    /// Tokens of one code line in `range`, starting in `state`; returns the state after the line.
    static func tokenize(_ c: [UInt16], range: Range<Int>, rules: Rules, state: State) -> (spans: [Span], state: State)
    {
        var spans: [Span] = []
        let end = range.upperBound
        var i = range.lowerBound
        var state = state

        func add(_ token: CodeToken, _ from: Int, _ to: Int) {
            if to > from { spans.append(Span(.codeToken(token), NSRange(location: from, length: to - from))) }
        }

        switch state {
        case .normal:
            break
        case .blockComment(let close):
            guard let found = find(close, in: c, from: i, end: end, escapes: false) else {
                add(.comment, i, end)
                return (spans, state)
            }
            add(.comment, i, found)
            i = found
            state = .normal
        case .string(let close):
            guard let found = find(close, in: c, from: i, end: end, escapes: true) else {
                add(.string, i, end)
                return (spans, state)
            }
            add(.string, i, found)
            i = found
            state = .normal
        }

        while i < end {
            let unit = c[i]
            if unit == 0x20 || unit == 0x09 {
                i += 1
                continue
            }
            let atWordStart = i == range.lowerBound || c[i - 1] == 0x20 || c[i - 1] == 0x09

            if let comment = rules.lineComments.first(where: { starts(with: $0, in: c, at: i, end: end) }),
                comment != "#" || atWordStart
            {
                add(.comment, i, end)
                break
            }
            if let block = rules.blockComments.first(where: { starts(with: $0.open, in: c, at: i, end: end) }) {
                let bodyStart = i + block.open.utf16.count
                if let found = find(block.close, in: c, from: bodyStart, end: end, escapes: false) {
                    add(.comment, i, found)
                    i = found
                } else {
                    add(.comment, i, end)
                    state = .blockComment(close: block.close)
                    break
                }
                continue
            }
            if let delimiter = rules.multilineStrings.first(where: { starts(with: $0, in: c, at: i, end: end) }) {
                let bodyStart = i + delimiter.utf16.count
                if let found = find(delimiter, in: c, from: bodyStart, end: end, escapes: true) {
                    add(.string, i, found)
                    i = found
                } else {
                    add(.string, i, end)
                    state = .string(close: delimiter)
                    break
                }
                continue
            }
            if let delimiter = rules.strings.first(where: { starts(with: $0, in: c, at: i, end: end) }) {
                let stringEnd = find(delimiter, in: c, from: i + 1, end: end, escapes: true) ?? end
                add(isKey(c, after: stringEnd, end: end, rules: rules) ? .property : .string, i, stringEnd)
                i = stringEnd
                continue
            }
            let atBoundary =
                i == range.lowerBound
                || !(isIdentifierCharacter(c[i - 1], rules) || [0x23, 0x24, 0x40].contains(c[i - 1]))
            if atBoundary, isDigit(unit) || (unit == 0x2E && i + 1 < end && isDigit(c[i + 1])) {
                let start = i
                while i < end,
                    isIdentifierCharacter(c[i], rules) || c[i] == 0x2E
                        || ((c[i] == 0x2B || c[i] == 0x2D) && (c[i - 1] == 0x65 || c[i - 1] == 0x45)
                            && !isHex(c, start, i))
                {
                    i += 1
                }
                add(.number, start, i)
                continue
            }
            if isIdentifierStart(unit, rules) {
                let start = i
                while i < end, isIdentifierCharacter(c[i], rules) { i += 1 }
                let word = String(decoding: c[start..<i], as: UTF16.self)
                if rules.keywords.contains(rules.caseInsensitiveKeywords ? word.lowercased() : word) {
                    add(.keyword, start, i)
                } else if isKey(c, after: i, end: end, rules: rules) {
                    add(.property, start, i)
                } else if nextNonSpace(c, from: i, end: end) == 0x28 {  // (
                    add(.function, start, i)
                } else if rules.capitalizedTypes, (0x41...0x5A).contains(c[start]) {
                    add(.type, start, i)
                }
                continue
            }
            if (unit == 0x23 && rules.hashDirectives) || (unit == 0x40 && rules.atAttributes),
                i + 1 < end, isIdentifierStart(c[i + 1], rules)
            {
                let start = i
                i += 1
                while i < end, isIdentifierCharacter(c[i], rules) { i += 1 }
                add(.keyword, start, i)
                continue
            }
            if unit == 0x24, rules.dollarVariables, i + 1 < end {
                let start = i
                i += 1
                if c[i] == 0x7B {  // ${...}
                    while i < end, c[i] != 0x7D { i += 1 }
                    i = min(i + 1, end)
                } else if [0x23, 0x3F, 0x40, 0x2A, 0x21, 0x24].contains(c[i]) || isDigit(c[i]) {
                    i += 1  // special parameters: $# $? $@ $* $! $$ $1
                } else {
                    while i < end, isIdentifierCharacter(c[i], rules) { i += 1 }
                }
                add(.property, start, i)
                continue
            }
            if unit == 0x3C, rules.tags {  // <tag or </tag
                var nameStart = i + 1
                if nameStart < end, c[nameStart] == 0x2F { nameStart += 1 }
                var nameEnd = nameStart
                while nameEnd < end, isIdentifierCharacter(c[nameEnd], rules) || c[nameEnd] == 0x3A { nameEnd += 1 }
                add(.keyword, nameStart, nameEnd)
                i = max(nameEnd, i + 1)
                continue
            }
            i += 1
        }
        return (spans, state)
    }

    // MARK: Helpers

    private static func starts(with prefix: String, in c: [UInt16], at index: Int, end: Int) -> Bool {
        var position = index
        for unit in prefix.utf16 {
            guard position < end, c[position] == unit else { return false }
            position += 1
        }
        return true
    }

    /// The index just after the next `delimiter` from `start`, skipping backslash-escaped characters.
    private static func find(_ delimiter: String, in c: [UInt16], from start: Int, end: Int, escapes: Bool) -> Int? {
        let length = delimiter.utf16.count
        var i = start
        while i < end {
            if escapes, c[i] == 0x5C {
                i += 2
                continue
            }
            if starts(with: delimiter, in: c, at: i, end: end) { return i + length }
            i += 1
        }
        return nil
    }

    private static func isKey(_ c: [UInt16], after index: Int, end: Int, rules: Rules) -> Bool {
        guard let separator = rules.propertySeparator else { return false }
        return nextNonSpace(c, from: index, end: end) == separator
    }

    private static func nextNonSpace(_ c: [UInt16], from start: Int, end: Int) -> UInt16? {
        var i = start
        while i < end, c[i] == 0x20 || c[i] == 0x09 { i += 1 }
        return i < end ? c[i] : nil
    }

    private static func isDigit(_ unit: UInt16) -> Bool { (0x30...0x39).contains(unit) }

    private static func isHex(_ c: [UInt16], _ start: Int, _ index: Int) -> Bool {
        index - start >= 2 && c[start] == 0x30 && (c[start + 1] == 0x78 || c[start + 1] == 0x58)
    }

    private static func isIdentifierStart(_ unit: UInt16, _ rules: Rules) -> Bool {
        (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit) || unit == 0x5F || unit >= 0x80
            || rules.identifierCharacters.contains(unit) && unit != 0x2E
    }

    private static func isIdentifierCharacter(_ unit: UInt16, _ rules: Rules) -> Bool {
        isIdentifierStart(unit, rules) || isDigit(unit) || rules.identifierCharacters.contains(unit)
    }
}
