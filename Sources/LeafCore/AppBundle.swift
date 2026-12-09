// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What an app says about itself in its Info.plist.
public enum AppBundle {
    /// Whether the app at `url` never comes to the front (`LSBackgroundOnly`), so it never takes the keyboard. Read
    /// from its bundle, not by waiting to see: an app still launching looks the same as one that never shows. False
    /// when the bundle cannot be read.
    public static func isBackgroundOnly(at url: URL) -> Bool {
        let value = Bundle(url: url)?.object(forInfoDictionaryKey: "LSBackgroundOnly")
        return value as? Bool ?? (value as? String).map { NSString(string: $0).boolValue } ?? false
    }
}
