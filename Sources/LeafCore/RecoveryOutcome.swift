// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// What happened to a save that was still in the recovery journal at launch.
public enum RecoveryOutcome: Sendable, Equatable {
    /// The save had completed; only the journal entry was left behind.
    case alreadySaved(URL)
    /// The journaled text was written to the note file.
    case restored(URL)
    /// The note file changed elsewhere, so the journaled text was saved as a separate copy.
    case savedAsConflictCopy(URL)
    /// The text could not be written back this time (the folder is not reachable, the file cannot be read). The
    /// entry is kept, under a name later saves never write to, and tried again at the next launch. The URL is the
    /// note's, or the entry's own when the entry itself could not be read.
    case notRecovered(URL)
}
