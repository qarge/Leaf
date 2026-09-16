// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

/// A synthetic note mixing everything the live editor must handle: headings, emphasis, tasks, quotes,
/// fenced code, wrapped paragraphs, Cyrillic, ZWJ emoji, flags and skin tones.
enum SampleDocument {
    static func make(lines count: Int = 10_000) -> String {
        var lines: [String] = []
        var block = 0
        while lines.count < count {
            switch block % 50 {
            case 0: lines.append("# Heading \(block) 🍃")
            case 1: lines.append("## Подзаголовок \(block)")
            case 10: lines += ["```swift", "let value = \(block)  // code **not bold**", "print(value)", "```"]
            case 20: lines.append("- [ ] Task \(block) with **bold** text")
            case 21: lines.append("- [x] Done \(block) 👨‍👩‍👧 family and 🇺🇦 flag")
            case 30: lines.append("> Quote with *italic* and `code` 🇯🇵")
            case 40:
                lines.append(
                    "Long paragraph \(block): "
                        + String(
                            repeating: "Lorem ipsum **dolor** sit amet, *consectetur* adipiscing elit 👍🏽. ", count: 5))
            default: lines.append("Line \(block): plain text with **bold**, *italic*, `inline code` и кириллица.")
            }
            block += 1
        }
        return lines.prefix(count).joined(separator: "\n")
    }
}
