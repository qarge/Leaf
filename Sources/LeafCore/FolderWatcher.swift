// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import CoreServices
import Foundation

/// Reports files that change inside a folder (recursively), using FSEvents.
/// Changes made by Leaf itself are reported too; `NoteStore.reloadIfChanged` tells them apart.
public final class FolderWatcher: Sendable {
    /// `onChange` as an object, which the stream's C callback can be handed.
    private final class Handler: Sendable {
        /// Told of the files that changed.
        let onChange: @Sendable ([URL]) -> Void

        /// A handler for `onChange`.
        init(_ onChange: @escaping @Sendable ([URL]) -> Void) { self.onChange = onChange }
    }

    /// Only `init` and `deinit` touch it, and FSEvents itself on `queue`: never two threads at once.
    private nonisolated(unsafe) let stream: FSEventStreamRef
    private let queue = DispatchQueue(label: "Leaf.FolderWatcher")

    /// Starts watching `folder`; nil when FSEvents gives no stream.
    /// - Parameters:
    ///   - latency: how long FSEvents gathers changes before it reports them, in seconds.
    ///   - onChange: called on a private queue with the changed file URLs.
    public init?(folder: URL, latency: TimeInterval = 0.1, onChange: @escaping @Sendable ([URL]) -> Void) {
        let handler = Unmanaged.passRetained(Handler(onChange))
        var context = FSEventStreamContext(
            version: 0, info: handler.toOpaque(), retain: nil,
            release: { info in
                if let info { Unmanaged<Handler>.fromOpaque(info).release() }
            }, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info, let changed = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String]
            else { preconditionFailure("The stream is made with this handler and kFSEventStreamCreateFlagUseCFTypes") }
            let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
            handler.onChange(changed.prefix(count).map { URL(filePath: $0) })
        }
        guard
            let stream = FSEventStreamCreate(
                nil, callback, &context, [folder.resolvingSymlinksInPath().path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
                FSEventStreamCreateFlags(
                    kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
                        | kFSEventStreamCreateFlagNoDefer))
        else {
            handler.release()
            return nil
        }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
