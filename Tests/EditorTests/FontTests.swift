// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import CoreText
import Testing

@testable import Editor

@MainActor
@Suite struct FontTests {
    /// Ships with macOS; the tests copy it, so they own the files they add and remove.
    private static let georgia = URL(filePath: "/System/Library/Fonts/Supplemental/Georgia.ttf")

    private static func folder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "LeafFontTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Registering a file again fails with "already registered" exactly when it is registered.
    private static func isRegistered(_ file: URL) -> Bool {
        var error: Unmanaged<CFError>?
        if CTFontManagerRegisterFontsForURL(file as CFURL, .process, &error) {
            CTFontManagerUnregisterFontsForURL(file as CFURL, .process, nil)
            return false
        }
        return error.map { CFErrorGetCode($0.takeRetainedValue()) } == CTFontManagerError.alreadyRegistered.rawValue
    }

    // MARK: The setting

    @Test func theStoredValueOfEveryFaceRoundTrips() {
        for font in [EditorFont.system, .rounded, .serif, .monospaced, .family("Georgia")] {
            #expect(EditorFont(rawValue: font.rawValue) == font)
        }
        #expect(EditorFont(rawValue: "serif") == .serif)  // as older versions stored it
        #expect(EditorFont(rawValue: "Georgia") == .family("Georgia"))
        #expect(EditorFont(rawValue: "") == nil)
    }

    @Test func aFamilyDrawsTheTextAndBoldHeadings() {
        var style = EditorStyle()
        style.font = .family("Georgia")
        #expect(style.baseFont.familyName == "Georgia")
        #expect(style.baseFont.pointSize == style.fontSize)
        let heading = style.headingFont(level: 1)
        #expect(heading.familyName == "Georgia")
        #expect(NSFontManager.shared.traits(of: heading).contains(.boldFontMask))
    }

    @Test func aMissingFamilyDrawsInTheSystemFace() {
        var style = EditorStyle()
        style.font = .family("No Such Family 7f3a")
        #expect(style.baseFont.fontName == EditorStyle().baseFont.fontName)
        #expect(style.headingFont(level: 2).fontName == EditorStyle().headingFont(level: 2).fontName)
    }

    // MARK: Added font files

    @Test func anAddedFileIsCopiedRegisteredAndRemovedByFamily() throws {
        let source = try Self.folder()
        let fonts = try Self.folder().appending(path: "Fonts")
        let file = source.appending(path: "My Georgia.ttf")
        try FileManager.default.copyItem(at: Self.georgia, to: file)

        #expect(try FontLibrary.add([file], to: fonts) == ["Georgia"])
        #expect(try FontLibrary.add([file], to: fonts) == ["Georgia"])  // a second copy never overwrites the first
        let copies = try #require(try FontLibrary.addedFonts(in: fonts)["Georgia"])
        #expect(copies.map(\.lastPathComponent).sorted() == ["My Georgia 2.ttf", "My Georgia.ttf"])
        #expect(copies.allSatisfy(Self.isRegistered))

        try FontLibrary.remove(family: "Georgia", from: fonts)
        #expect(try FontLibrary.addedFonts(in: fonts).isEmpty)
        #expect(!copies.contains { FileManager.default.fileExists(atPath: $0.path) })
        #expect(FileManager.default.fileExists(atPath: file.path))  // the file the user chose stays
    }

    @Test func aFileThatIsNotAFontStopsTheAddBeforeAnythingIsCopied() throws {
        let source = try Self.folder()
        let fonts = try Self.folder().appending(path: "Fonts")
        let good = source.appending(path: "Georgia.ttf")
        try FileManager.default.copyItem(at: Self.georgia, to: good)
        let bad = source.appending(path: "notes.ttf")
        try Data("not a font".utf8).write(to: bad)

        #expect(throws: FontLibraryError.notAFont(bad)) { try FontLibrary.add([good, bad], to: fonts) }
        #expect(!FileManager.default.fileExists(atPath: fonts.path))
    }

    @Test func addedFilesAreRegisteredAgainAtLaunch() async throws {
        let fonts = try Self.folder()
        let copy = fonts.appending(path: "Georgia.ttf")
        try FileManager.default.copyItem(at: Self.georgia, to: copy)
        try Data("not a font".utf8).write(to: fonts.appending(path: "stray.txt"))  // skipped, not fatal

        try await FontLibrary.registerAddedFonts(in: fonts)
        #expect(Self.isRegistered(copy))
        try FontLibrary.remove(family: "Georgia", from: fonts)
        try await FontLibrary.registerAddedFonts(in: Self.folder().appending(path: "missing"))  // returns at once
    }

    /// A folder that cannot be read is no empty one: Leaf says so instead of showing no added fonts.
    @Test func aFolderThatCannotBeReadIsAnError() async throws {
        let fonts = try Self.folder()
        try FileManager.default.copyItem(at: Self.georgia, to: fonts.appending(path: "Georgia.ttf"))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: fonts.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fonts.path) }
        #expect(throws: CocoaError.self) { try FontLibrary.addedFonts(in: fonts) }
        #expect(throws: CocoaError.self) { try FontLibrary.remove(family: "Georgia", from: fonts) }
        await #expect(throws: CocoaError.self) { try await FontLibrary.registerAddedFonts(in: fonts) }
    }

    /// A font that could not be removed stays chosen, so it must go on drawing the text.
    @Test func aFontThatCannotBeRemovedStaysRegistered() throws {
        let fonts = try Self.folder()
        try FontLibrary.add([Self.georgia], to: fonts)
        let copy = try #require(try FontLibrary.addedFonts(in: fonts)["Georgia"]?.first)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: fonts.path)
        #expect(throws: CocoaError.self) { try FontLibrary.remove(family: "Georgia", from: fonts) }
        #expect(Self.isRegistered(copy))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fonts.path)
        try FontLibrary.remove(family: "Georgia", from: fonts)
        #expect(!Self.isRegistered(copy))
    }

    @Test func aFamilyThisMacHasNeedsNoDownload() async throws {
        try await FontLibrary.download("Georgia", timeout: .seconds(20))
    }

    @Test func aFamilyNobodyHasIsNotAvailable() async {
        await #expect(throws: FontLibraryError.notAvailable("No Such Family 7f3a")) {
            try await FontLibrary.download("No Such Family 7f3a", timeout: .seconds(20))
        }
    }

    @Test func theDownloadListLeavesOutFamiliesThisMacHas() async {
        let offered = await FontLibrary.downloadableFamilies()
        #expect(Set(offered).isDisjoint(with: FontLibrary.installedFamilies()))
        #expect(!FontLibrary.installedFamilies().contains { $0.hasPrefix(".") })
    }
}
