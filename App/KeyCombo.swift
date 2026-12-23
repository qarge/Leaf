// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A shortcut drawn as keyboard keys: "⇧⌘G" becomes ⇧ ⌘ G. The keys are drawn at the combo's size (DS-2.4).
struct KeyCombo: View {
    /// The keys' text, in points, unless the caller gives another size.
    static let defaultSize: CGFloat = 12
    /// Between two keys, in points.
    private static let keyGap: CGFloat = 3
    /// A key's padding beside its text, its least side and its corner's radius, as shares of the size: a key grows
    /// with it (DS-2.3).
    private static let paddingScale: CGFloat = 0.5
    private static let sideScale: CGFloat = 1.9
    private static let cornerScale: CGFloat = 0.42
    /// A key's tones (DS-2.5): the text dark on the light cap whatever colour the text around it has, the cap, its
    /// edge and the shadow under it, which drops this many points.
    private static let capText = Color(nsColor: .labelColor).opacity(0.85)
    private static let capFill = Color(nsColor: .textBackgroundColor).opacity(0.92)
    private static let capEdge = Color.primary.opacity(0.12)
    private static let capShadow = Color.black.opacity(0.2)
    private static let capShadowDrop: CGFloat = 1.5

    /// The shortcut as text, such as "⌃⌥N".
    let shortcut: String
    /// The text's size, in points; the caps grow with it.
    var size = Self.defaultSize

    var body: some View {
        HStack(spacing: Self.keyGap) {
            ForEach(Array(Self.keys(of: shortcut).enumerated()), id: \.offset) { _, key in
                Text(verbatim: key)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.capText)
                    .padding(.horizontal, size * Self.paddingScale)
                    .frame(minWidth: size * Self.sideScale, minHeight: size * Self.sideScale)
                    .background {
                        RoundedRectangle(cornerRadius: size * Self.cornerScale)
                            .fill(Self.capFill)
                            .shadow(color: Self.capShadow, radius: 0, y: Self.capShadowDrop)
                            .overlay(
                                RoundedRectangle(cornerRadius: size * Self.cornerScale)
                                    .strokeBorder(Self.capEdge, lineWidth: Look.Stroke.thin))
                    }
            }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(Text(verbatim: Self.spoken(shortcut)))
    }

    /// What VoiceOver says: the keys by name, "Command Shift O", not the symbols (audit A11Y-4).
    static func spoken(_ shortcut: String) -> String {
        keys(of: shortcut).map(spokenKey).joined(separator: " ")
    }

    private static func spokenKey(_ key: String) -> String {
        switch key {
        case "⌘": String(localized: "key.command", defaultValue: "Command")
        case "⌥": String(localized: "key.option", defaultValue: "Option")
        case "⌃": String(localized: "key.control", defaultValue: "Control")
        case "⇧": String(localized: "key.shift", defaultValue: "Shift")
        case "⌫": String(localized: "key.delete", defaultValue: "Delete")
        case "⌦": String(localized: "key.forward-delete", defaultValue: "Forward Delete")
        case "↩", "⏎", "Return": String(localized: "key.return", defaultValue: "Return")
        case "⎋", "Esc": String(localized: "key.escape", defaultValue: "Escape")
        case "⇥", "Tab": String(localized: "key.tab", defaultValue: "Tab")
        case "Space", "␣": String(localized: "key.space", defaultValue: "Space")
        case "←": String(localized: "key.left", defaultValue: "Left Arrow")
        case "→": String(localized: "key.right", defaultValue: "Right Arrow")
        case "↑": String(localized: "key.up", defaultValue: "Up Arrow")
        case "↓": String(localized: "key.down", defaultValue: "Down Arrow")
        case ",": String(localized: "key.comma", defaultValue: "Comma")
        case ".": String(localized: "key.period", defaultValue: "Period")
        case "/": String(localized: "key.slash", defaultValue: "Slash")
        default:
            // "⇧Tab" and the like: a modifier glued to a named key.
            if let first = key.first, "⌃⌥⇧⌘".contains(first), key.count > 1 {
                spokenKey(String(first)) + " " + spokenKey(String(key.dropFirst()))
            } else {
                key
            }
        }
    }

    /// Modifier symbols become keys of their own; the rest is one key.
    static func keys(of shortcut: String) -> [String] {
        var keys: [String] = []
        var rest = ""
        for character in shortcut {
            if "⌃⌥⇧⌘".contains(character), rest.isEmpty {
                keys.append(String(character))
            } else if character == " " {
                if !rest.isEmpty { keys.append(rest) }
                rest = ""
            } else {
                rest.append(character)
            }
        }
        if !rest.isEmpty { keys.append(rest) }
        return keys
    }
}
