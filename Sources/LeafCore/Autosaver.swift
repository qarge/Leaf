// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import Foundation

/// Decides when to save: `debounce` after the last change, but no later than `maxDelay` after the first
/// unsaved change, so continuous typing still gets saved. Saves never overlap. A failed save keeps the
/// changes marked unsaved and is retried after `maxDelay`.
@MainActor
public final class Autosaver<C: Clock> where C.Duration == Duration {
    /// Whether text waits to be saved. False as soon as a save takes the text, before it is on disk: `isIdle` tells
    /// when nothing is left to do.
    public private(set) var hasUnsavedChanges = false {
        didSet {
            // While text is unsaved, macOS must ask the app before terminating it.
            guard oldValue != hasUnsavedChanges else { return }
            if hasUnsavedChanges {
                ProcessInfo.processInfo.disableSuddenTermination()
            } else {
                ProcessInfo.processInfo.enableSuddenTermination()
            }
        }
    }

    /// No unsaved text and no save still running. `hasUnsavedChanges` turns false as soon as a save takes the
    /// text, so it alone does not say the file is written: check this before loading anything into the editor.
    public var isIdle: Bool { !hasUnsavedChanges && savesRunning == 0 }
    private var savesRunning = 0

    /// Unsaved text, or text a save asked for has not read yet: it waits for a write in turn (`inTurn`). Check this in
    /// a write that changes what the editor holds.
    public var hasTextToSave: Bool { hasUnsavedChanges || savesWaiting > 0 }
    private var savesWaiting = 0

    /// Called with the error of every failed save attempt.
    public var onError: ((any Error) -> Void)?

    private let debounce: Duration
    private let maxDelay: Duration
    private let clock: C
    private let save: @MainActor () async throws -> Void
    private var debounceTask: Task<Void, Never>?
    private var maxDelayTask: Task<Void, Never>?
    private var inFlight: Task<Void, any Error>?

    /// An autosaver that keeps time by `clock`.
    /// - Parameter save: reads the current text when called and writes it; called at most once at a time.
    public init(
        debounce: Duration = .milliseconds(300),
        maxDelay: Duration = .seconds(2),
        clock: C,
        save: @escaping @MainActor () async throws -> Void
    ) {
        self.debounce = debounce
        self.maxDelay = maxDelay
        self.clock = clock
        self.save = save
    }

    /// Call after every edit.
    public func noteChanged() {
        hasUnsavedChanges = true
        debounceTask?.cancel()
        debounceTask = scheduleSave(after: debounce)
        if maxDelayTask == nil { maxDelayTask = scheduleSave(after: maxDelay) }
    }

    /// Saves pending changes now, and those made while a save runs, and waits until nothing is left to save or write.
    /// Throws when a save fails, and only then leaves text unsaved. Call before hiding the sheet, switching notes,
    /// sleeping or quitting.
    public func flush() async throws {
        while !isIdle {
            if hasUnsavedChanges {
                try await saveNow()
            } else {
                try await inFlight?.value
            }
            await Task.yield()  // lets a write that just ended count itself done before the next look
        }
    }

    /// Runs `write`, another write of the same file (a pin, the lock), in turn with the saves: after the save running,
    /// and before any save asked for meanwhile, which then reads what `write` left. `isIdle` is false until it ends.
    /// What it throws goes to the caller, not to `onError`: no save failed. Not re-entrant: `write` must not wait for
    /// this autosaver (`flush`, another `inTurn`), which waits for it.
    public func inTurn<T>(_ write: @MainActor () async throws -> T) async throws -> T {
        let previous = inFlight
        let (turn, endTurn) = AsyncStream<Void>.makeStream()
        inFlight = Task<Void, any Error> { for await _ in turn {} }  // what the next save waits for
        savesRunning += 1
        defer {
            savesRunning -= 1
            endTurn.finish()
        }
        _ = try? await previous?.value  // a failed save is reported already, and its text stays unsaved
        return try await write()
    }

    private func scheduleSave(after delay: Duration) -> Task<Void, Never> {
        let deadline = clock.now.advanced(by: delay)  // fixed now, not when the task starts running
        return Task { [clock] in  // `self` held strongly: text that waits is saved, whoever lets go
            do { try await clock.sleep(until: deadline, tolerance: nil) } catch { return }
            guard !Task.isCancelled else { return }
            try? await self.saveNow()  // it tells `onError` itself, and tries again
        }
    }

    private func saveNow() async throws {
        debounceTask?.cancel()
        debounceTask = nil
        maxDelayTask?.cancel()
        maxDelayTask = nil
        hasUnsavedChanges = false
        let previous = inFlight
        savesWaiting += 1
        let task = Task { @MainActor [save] in  // `self` held strongly: a save asked for is made, whoever lets go
            _ = try? await previous?.value  // reported by its own `saveNow`
            self.savesWaiting -= 1  // it reads the text now
            try await save()
        }
        inFlight = task
        savesRunning += 1
        defer { savesRunning -= 1 }
        do {
            try await task.value
        } catch {
            hasUnsavedChanges = true
            if maxDelayTask == nil { maxDelayTask = scheduleSave(after: maxDelay) }
            onError?(error)
            throw error
        }
    }
}

extension Autosaver where C == ContinuousClock {
    /// An autosaver that keeps real time.
    public convenience init(
        debounce: Duration = .milliseconds(300),
        maxDelay: Duration = .seconds(2),
        save: @escaping @MainActor () async throws -> Void
    ) {
        self.init(debounce: debounce, maxDelay: maxDelay, clock: ContinuousClock(), save: save)
    }
}
