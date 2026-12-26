// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Another program run to its end, such as `osascript` reading Apple Notes (audit PERF-2): what it wrote is read from
/// both its output and its errors at once, so neither pipe fills up and stalls it, and one that runs past its time
/// is ended, so a program that stops answering never leaves the caller waiting for good. A program it started in turn
/// is asked to end with it, never made to, and is waited for while it keeps the output open.
public enum ExternalProgram {
    /// What a program left when it ended.
    public struct Output: Sendable {
        /// Its exit status, 0 when all went well.
        public let status: Int32
        /// What it wrote to its standard output.
        public let output: Data
        /// What it wrote to its standard error.
        public let errors: Data
    }

    /// How long a program asked to end has, before it is ended without being asked.
    private static let grace: Duration = .seconds(2)

    /// Runs `executable` with `arguments` and waits for its end.
    /// - Throws: `ExternalProgramError.timedOut` when `timeout` ran out first, or why it could not be started.
    @concurrent public nonisolated static func run(
        _ executable: URL, arguments: [String], timeout: Duration
    ) async throws -> Output {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        // Signalled at the program's end. `waitUntilExit()`, called on another thread than `run()`, can wait for good.
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        let deadline = Task {
            do { try await Task.sleep(for: timeout) } catch { return false }  // cancelled: it ended in time
            process.terminate()
            try? await Task.sleep(for: grace)  // cancelled once it has ended
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            return true
        }
        // Both end once the program has closed its ends, which it does as it exits or is ended.
        async let written = onItsOwnThread { output.fileHandleForReading.readDataToEndOfFile() }
        async let complaints = onItsOwnThread { errors.fileHandleForReading.readDataToEndOfFile() }
        let result = await (written, complaints)
        await onItsOwnThread { ended.wait() }
        deadline.cancel()
        if await deadline.value { throw ExternalProgramError.timedOut }
        return Output(status: process.terminationStatus, output: result.0, errors: result.1)
    }

    /// Runs `work` on a thread of its own: it blocks until the program writes or ends, and the shared pool, which has
    /// few threads, must not wait on that.
    private static func onItsOwnThread<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in
            // Not the shared pool: `work` blocks.
            DispatchQueue.global().async { continuation.resume(returning: work()) }
        }
    }
}
