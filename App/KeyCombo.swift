// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import SwiftUI

/// A shortcut drawn as keyboard keys: "⇧⌘G" becomes ⇧ ⌘ G.
struct KeyCombo: View {
    let shortcut: String
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(Self.keys(of: shortcut).enumerated()), id: \.offset) { _, key in
                Text(verbatim: key)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                    // Dark on the light key, whatever colour the text around it has.
                    .foregroundStyle(Color(nsColor: .labelColor).opacity(0.85))
                    .padding(.horizontal, size * 0.5)
                    .frame(minWidth: size * 1.9, minHeight: size * 1.9)
                    .background {
                        RoundedRectangle(cornerRadius: size * 0.42)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.92))
                            .shadow(color: .black.opacity(0.2), radius: 0, y: 1.5)
                            .overlay(
                                RoundedRectangle(cornerRadius: size * 0.42)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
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
