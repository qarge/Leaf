// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Another program run to its end, such as `osascript` reading Apple Notes (audit PERF-2): what it wrote is read from
/// both its output and its errors at once, so neither pipe fills up and stalls it, and one that runs past its time
/// is ended, so a program that stops answering never leaves the caller waiting for good.
public enum ExternalProgram {
    public struct Result: Sendable {
        public let status: Int32
        public let output: Data
        public let errors: Data
    }

    /// The program was still running when its time ran out, and was ended.
    public struct TimedOut: Error, Equatable {}

    public static func run(_ executable: URL, arguments: [String], timeout: Duration) async throws -> Result {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let deadline = Task {
            try await Task.sleep(for: timeout)
            process.terminate()
        }
        // Both end once the program has closed its ends, which it does as it exits or is ended.
        async let written = drain(output.fileHandleForReading)
        async let complaints = drain(errors.fileHandleForReading)
        let result = await (written, complaints)
        process.waitUntilExit()
        deadline.cancel()
        let ended = await deadline.result
        if case .success = ended, process.terminationReason == .uncaughtSignal { throw TimedOut() }
        return Result(status: process.terminationStatus, output: result.0, errors: result.1)
    }

    /// Reads to the end on a thread of its own: the read blocks, and the shared pool must not wait on it.
    private static func drain(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async { continuation.resume(returning: handle.readDataToEndOfFile()) }
        }
    }
}
