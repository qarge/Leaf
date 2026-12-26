// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit

/// A pasted or dropped picture, not yet read: a file, PNG bytes, or TIFF bytes to turn into PNG. Reading and
/// converting can take a while for a large picture, so the app does it off the main thread (audit CP-10).
public enum PastedPicture: Sendable, Equatable {
    case file(URL)
    case bytes(Data)
    case tiff(Data)

    /// The bytes to store. Call it off the main thread.
    public nonisolated func data() throws -> Data {
        switch self {
        case .file(let url): return try Data(contentsOf: url)
        case .bytes(let data): return data
        case .tiff(let data):
            guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileReadCorruptFile)  // AppKit gives no reason; the person reads the system's words
            }
            return png
        }
    }
}
