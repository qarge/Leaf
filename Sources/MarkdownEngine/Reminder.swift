// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// An unticked checklist item's reminder.
public struct Reminder: Hashable, Sendable {
    /// The line it is on.
    public let line: Int
    /// The item's words, without the box and the reminder.
    public let text: String
    /// The whole line as written, to find it again.
    public let written: String
    /// When it is due.
    public let time: ReminderTime

    /// A reminder on line `line`.
    public init(line: Int, text: String, written: String, time: ReminderTime) {
        (self.line, self.text, self.written, self.time) = (line, text, written, time)
    }

    /// Whether a reminder at `date` shows in a check at `now`: after the time the last check remembered, up to now.
    /// With nothing remembered nothing shows, so one already past when Leaf first reads it never does.
    public static func isDue(at date: Date, checkedUpTo since: Date?, now: Date) -> Bool {
        date > (since ?? now) && date <= now
    }
}

extension MarkdownDocument {
    /// The reminders of the unticked checklist items, top to bottom.
    public var reminders: [Reminder] {
        let all = string as NSString
        return (0..<lineCount).compactMap { index in
            let spans = spans(inLineAt: index)
            guard let marker = spans.first(where: \.kind.isUntickedTask),
                let span = spans.first(where: \.kind.isReminder),
                case .reminder(let time) = span.kind
            else { return nil }
            let content = all.substring(with: line(at: index).range) as NSString
            let start = NSMaxRange(marker.range)
            let before = content.substring(with: NSRange(location: start, length: span.range.location - start))
            let after = content.substring(from: NSMaxRange(span.range))
            let words = (before + " " + after).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return Reminder(line: index, text: words, written: content as String, time: time)
        }
    }
}
