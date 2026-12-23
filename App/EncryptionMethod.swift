// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// How notes encrypted from now on open (ADR-0019); each note keeps how it was encrypted.
enum EncryptionMethod: String {
    case touchID
    case password
    /// Touch ID on this Mac, and the note's password anywhere.
    case both
}
