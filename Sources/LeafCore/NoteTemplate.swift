// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// The text new notes and daily notes start with, chosen in Settings. `{{date}}`, `{{weekday}}` and `{{time}}` are
/// filled in when the note is made; everything else is kept as written.
public enum NoteTemplate {
    public static func expand(
        _ template: String, at date: Date, locale: Locale = .current, timeZone: TimeZone = .current
    ) -> String {
        guard template.contains("{{") else { return template }
        func format(_ style: Date.FormatStyle) -> String {
            var style = style
            style.locale = locale
            style.timeZone = timeZone
            return date.formatted(style)
        }
        return
            template
            .replacingOccurrences(of: "{{date}}", with: format(.dateTime.day().month(.wide).year()))
            .replacingOccurrences(of: "{{weekday}}", with: format(.dateTime.weekday(.wide)))
            .replacingOccurrences(of: "{{time}}", with: format(.dateTime.hour().minute()))
    }

    /// The title of the daily note for `date`: `2026-09-30`, the same in every language, so it sorts and is found.
    public static func dailyTitle(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// A daily note: its title as a heading, then the daily template.
    public static func dailyNote(template: String, at date: Date, timeZone: TimeZone = .current) -> String {
        let heading = "# \(dailyTitle(for: date, timeZone: timeZone))\n"
        let body = expand(template, at: date, timeZone: timeZone)
        return body.isEmpty ? heading + "\n" : heading + "\n" + body
    }
}
