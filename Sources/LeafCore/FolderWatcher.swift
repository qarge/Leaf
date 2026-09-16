// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 <OWNER>

import CoreServices
import Foundation

/// Reports files that change inside a folder (recursively), using FSEvents.
/// Changes made by Leaf itself are reported too; `NoteStore.reloadIfChanged` tells them apart.
public final class FolderWatcher: Sendable {
    private final class Handler: Sendable {
        let onChange: @Sendable ([URL]) -> Void
        init(_ onChange: @escaping @Sendable ([URL]) -> Void) { self.onChange = onChange }
    }

    private nonisolated(unsafe) let stream: FSEventStreamRef
    private let queue = DispatchQueue(label: "Leaf.FolderWatcher")

    /// - Parameter onChange: called on a private queue with the changed file URLs.
    public init?(folder: URL, latency: TimeInterval = 0.1, onChange: @escaping @Sendable ([URL]) -> Void) {
        let handler = Unmanaged.passRetained(Handler(onChange))
        var context = FSEventStreamContext(
            version: 0, info: handler.toOpaque(), retain: nil,
            release: { Unmanaged<Handler>.fromOpaque($0!).release() }, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            let handler = Unmanaged<Handler>.fromOpaque(info!).takeUnretainedValue()
            let array = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
            handler.onChange(array.prefix(count).map { URL(filePath: $0) })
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
