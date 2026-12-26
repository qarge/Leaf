// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Why a font could not be added or downloaded. The app words the message.
public enum FontLibraryError: Error, Equatable, Sendable {
    /// CoreText finds no font in the file.
    case notAFont(URL)
    /// Neither this Mac nor Apple's catalogue has the family.
    case notAvailable(String)
    /// The system refused a font file, for the reason it gives.
    case refused(URL, reason: String)
}
