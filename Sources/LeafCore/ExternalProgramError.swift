// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

/// Why `ExternalProgram` has no output to give.
public enum ExternalProgramError: Error, Equatable, Sendable {
    /// The program was still running when its time ran out, and was ended.
    case timedOut
}
