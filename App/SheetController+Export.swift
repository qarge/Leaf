// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import Editor
import LeafCore
import MarkdownEngine
import SwiftUI
import os

/// Exporting a note and copying it with formatting.
extension SheetController {
    /// File → Export: the note as Markdown, HTML, PDF or rich text, saved wherever the user points. Without a format
    /// (Export… in the More menu) the save panel asks for one too.
    func exportNote(as format: ExportFormat?) {
        guard note?.isLocked != true else { return NSSound.beep() }  // the empty editor over its lock
        let body = editor.text
        let title = title(of: body)
        let save = NSSavePanel()
        // The note's own naming rules give a file name safe on every disk; only the extension differs.
        let name = NoteNaming.fileName(
            title: title, created: note?.created ?? Date(), untitledPrefix: String(localized: "Untitled"))
        let hasPictures = Export.hasStoredPictures(body: body, baseURL: store?.folder)
        let chooser = format == nil ? ExportFormatChooser(panel: save, hasPictures: hasPictures) : nil
        save.accessoryView = chooser
        save.nameFieldStringValue =
            "\((name as NSString).deletingPathExtension).\((format ?? .markdown).fileExtension(withPictures: hasPictures))"
        save.canCreateDirectories = true
        save.message = String(localized: "Where to save the note")
        NSApp.activate()  // the sheet never activates Leaf, and a modal panel needs it
        guard save.runModal() == .OK, let url = save.url else { return }
        do {
            try Export.write(
                format ?? chooser?.format ?? .markdown, body: body, title: title, baseURL: store?.folder, to: url)
        } catch {
            reportExportError(error)
        }
    }

    /// Edit → Copy with Formatting: the note formatted, with the Markdown as the plain-text fallback.
    func copyAsRichText() {
        guard note?.isLocked != true else { return NSSound.beep() }
        let body = editor.text
        do {
            try Export.copyAsRichText(
                body: body, title: title(of: body),
                baseURL: store?.folder, isConcealed: note?.isEncrypted == true)
        } catch {
            reportExportError(error)
        }
    }

    /// The title of the note in view, which begins with `body`. An encrypted one that begins with a picture has none,
    /// and goes by its file's name.
    private func title(of body: String) -> String {
        let encrypted = note.flatMap { $0.isEncrypted ? $0.url : nil }
        return NoteNaming.title(of: body, isEncrypted: encrypted != nil)
            ?? encrypted.map(Self.name(ofEncrypted:)) ?? String(localized: "Untitled")
    }

    private func reportExportError(_ error: any Error) {
        Log.sheet.error("Could not export the note: \(error.localizedDescription, privacy: .private)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Leaf could not export the note")
        alert.informativeText =
            switch error {
            case ExportError.couldNotRender: String(localized: "The note could not be laid out for this format.")
            default: error.localizedDescription
            }
        presentAlert(alert)
    }
}

/// The format menu Export… puts in the save panel, as Save As has in other Mac apps: a new choice changes the name's
/// extension.
private final class ExportFormatChooser: NSStackView {
    private(set) var format = ExportFormat.markdown
    private let formats = NSPopUpButton()
    private weak var panel: NSSavePanel?
    private let hasPictures: Bool

    init(panel: NSSavePanel, hasPictures: Bool) {
        self.panel = panel
        self.hasPictures = hasPictures
        super.init(frame: .zero)
        for format in ExportFormat.allCases {
            let title =
                switch format {
                case .markdown: String(localized: "Markdown File")
                case .html: String(localized: "Web Page (HTML)")
                case .pdf: String(localized: "PDF Document")
                case .richText: String(localized: "Rich Text (RTF)")
                }
            formats.addItem(withTitle: title)
        }
        formats.target = self
        formats.action = #selector(choose)
        addView(NSTextField(labelWithString: String(localized: "Format:")), in: .center)
        addView(formats, in: .center)
        edgeInsets = NSEdgeInsets(
            top: Look.Space.m, left: Look.Space.xxl, bottom: Look.Space.m, right: Look.Space.xxl)
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func choose() {
        format = ExportFormat.allCases[formats.indexOfSelectedItem]
        guard let panel else { return }
        let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = "\(name).\(format.fileExtension(withPictures: hasPictures))"
    }
}
