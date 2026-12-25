// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreText
import os

/// Fonts beyond the four system designs (ADR-0012): every family on this Mac, the families Apple offers to download,
/// and font files the user adds. Leaf keeps added files in a folder of its own and registers them for its own
/// process only, so they never change what other apps see.
public enum FontLibrary {
    /// Families this process can draw with, sorted, without the hidden system ones.
    public static func installedFamilies() -> [String] {
        sorted(NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") })
    }

    /// Families Apple offers to download that this Mac does not have yet, sorted. Takes about 0.2 s.
    @concurrent public nonisolated static func downloadableFamilies() async -> [String] {
        let installed = Set(CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? [])
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontDownloadableAttribute: true] as CFDictionary)
        let offered =
            CTFontDescriptorCreateMatchingFontDescriptors(
                descriptor, Set([kCTFontDownloadableAttribute as String]) as CFSet)
            as? [CTFontDescriptor] ?? []
        return sorted(Set(offered.compactMap(family)).subtracting(installed))
    }

    /// Has the system download a family Apple offers (a few seconds). Once downloaded, it stays on the Mac for every
    /// app, as in Font Book. For a family this Mac has, it answers at once. It gives up after `timeout`, because
    /// without a connection the system may keep reporting a stalled download instead of an error.
    @concurrent public nonisolated static func download(_ family: String, timeout: Duration = .seconds(120))
        async throws
    {
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let deadline = ContinuousClock.now + timeout
        let state = OSAllocatedUnfairLock(initialState: (failure: (any Error)?.none, finished: false))
        // The system reports no percentages for most fonts (only "stalled"), so the app shows a spinner.
        let isFound: Bool = try await withCheckedThrowingContinuation { continuation in
            @Sendable func finish(_ result: Result<Bool, any Error>) {
                let first = state.withLock { state in
                    defer { state.finished = true }
                    return !state.finished
                }
                if first { continuation.resume(with: result) }
            }
            let started = CTFontDescriptorMatchFontDescriptorsWithProgressHandler(
                [descriptor] as CFArray, Set([kCTFontFamilyNameAttribute as String]) as CFSet
            ) { phase, info in
                let info = info as NSDictionary
                switch phase {
                case .didFailWithError:
                    let error = info[kCTFontDescriptorMatchingError] as? any Error
                    state.withLock { $0.failure = error }
                case .didFinish:
                    let result = info[kCTFontDescriptorMatchingResult] as? [Any] ?? []
                    finish(state.withLock { $0.failure }.map { .failure($0) } ?? .success(!result.isEmpty))
                default:
                    if ContinuousClock.now > deadline { finish(.failure(FontLibraryError.notAvailable(family))) }
                }
                return !state.withLock { $0.finished }  // false cancels the download once it has given up
            }
            if !started { finish(.failure(FontLibraryError.notAvailable(family))) }
        }
        guard isFound else { throw FontLibraryError.notAvailable(family) }
    }

    // MARK: Added font files

    /// The families in the added font files, each with the files that hold it. Throws when the folder is there but
    /// cannot be read.
    public nonisolated static func addedFonts(in folder: URL) throws -> [String: [URL]] {
        var fonts: [String: [URL]] = [:]
        for file in try files(in: folder) {
            for family in families(in: file) { fonts[family, default: []].append(file) }
        }
        return fonts
    }

    /// Copies font files into `folder` under free names, registers the copies and answers the families they hold.
    /// A file that is not a font stops everything before anything is copied.
    @discardableResult
    public nonisolated static func add(_ files: [URL], to folder: URL) throws -> [String] {
        let found = files.map { (file: $0, families: families(in: $0)) }
        if let file = found.first(where: \.families.isEmpty)?.file { throw FontLibraryError.notAFont(file) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in files {
            let copy = freeURL(for: file.lastPathComponent, in: folder)
            try FileManager.default.copyItem(at: file, to: copy)
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(copy as CFURL, .process, &error),
                let error = error?.takeRetainedValue(),
                CFErrorGetCode(error) != CTFontManagerError.alreadyRegistered.rawValue
            {
                try? FileManager.default.removeItem(at: copy)  // a copy that cannot be used would only linger
                throw FontLibraryError.refused(file, reason: error.localizedDescription)
            }
        }
        return sorted(Set(found.flatMap(\.families)))
    }

    /// Registers every added font file again, as each launch must. Answers when CoreText is done.
    @concurrent public nonisolated static func registerAddedFonts(in folder: URL) async throws {
        let urls = try files(in: folder)
        guard !urls.isEmpty else { return }
        await withCheckedContinuation { continuation in
            // One batch posts one change notification, so the editor restyles once.
            CTFontManagerRegisterFontURLs(urls as CFArray, .process, true) { _, done in
                if done { continuation.resume() }
                return true
            }
        }
    }

    /// Unregisters an added family and deletes Leaf's copies of its files; a collection file goes with every family
    /// in it. The files the user chose stay where they were.
    public nonisolated static func remove(family: String, from folder: URL) throws {
        for file in try addedFonts(in: folder)[family] ?? [] {
            var error: Unmanaged<CFError>?
            _ = CTFontManagerUnregisterFontsForURL(file as CFURL, .process, &error)
            _ = error?.takeRetainedValue()
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)  // still there, and maybe in use
                throw error
            }
        }
    }

    // MARK: Helpers

    /// The families CoreText finds in a file, sorted; none when it is not a font.
    nonisolated static func families(in file: URL) -> [String] {
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor] ?? []
        return sorted(Set(descriptors.compactMap(family)))
    }

    private nonisolated static func family(_ descriptor: CTFontDescriptor) -> String? {
        CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String
    }

    /// A missing folder holds no fonts; it is made when the first one is added.
    private nonisolated static func files(in folder: URL) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    /// `Name.ttf`, `Name 2.ttf`, …: never overwrites a file that is already there.
    private nonisolated static func freeURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let pathExtension = (name as NSString).pathExtension
        var candidate = folder.appending(path: name)
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appending(path: "\(base) \(suffix)").appendingPathExtension(pathExtension)
            suffix += 1
        }
        return candidate
    }

    private nonisolated static func sorted(_ families: some Sequence<String>) -> [String] {
        families.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}
