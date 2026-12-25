// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// A key with its modifiers, independent of the shortcut library, so the rules can be tested here.
public struct ShortcutKeys: Hashable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let command = Self(rawValue: 1 << 0)
        public static let control = Self(rawValue: 1 << 1)
        public static let option = Self(rawValue: 1 << 2)
        public static let shift = Self(rawValue: 1 << 3)
    }

    /// The Carbon key code.
    public var key: Int
    public var modifiers: Modifiers
    /// F1…F20, which type nothing.
    public var isFunctionKey: Bool

    public init(key: Int, modifiers: Modifiers, isFunctionKey: Bool) {
        self.key = key
        self.modifiers = modifiers
        self.isFunctionKey = isFunctionKey
    }
}
