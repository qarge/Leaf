// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (c) 2026 qarge

import AppKit
import LeafCore
import MarkdownEngine
import UniformTypeIdentifiers

/// A live-preview Markdown editor on TextKit 2 (ADR-0003, ADR-0011).
///
/// `NSTextStorage` always holds the plain Markdown text: styling is produced for display only, per paragraph,
/// from a `MarkdownDocument` that mirrors every storage edit. The syntax of the lines under the selection is
/// shown; everywhere else it is hidden.
public final class MarkdownEditor: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NSTextContentStorageDelegate,
    NSTextLayoutManagerDelegate
{
    public let scrollView: NSScrollView
    public let textView: MarkdownTextView
    public private(set) var document = MarkdownDocument("")

    /// Called after every change of the text made by the user (typing, paste, undo, checkbox clicks).
    public var onTextChange: (() -> Void)?
    public var onCancel: (() -> Void)? {
        get { textView.onCancel }
        set { textView.onCancel = newValue }
    }

    /// Follows a ⌘-clicked link, a `leaf:` link or a `[[wiki link]]`, as `LinkPolicy` decided. The app shows files
    /// in Finder, asks before other schemes and opens notes; alone, the editor opens only web and mail links.
    public var openLink: (LinkAction) -> Void = { action in
        if case .open(let url) = action { NSWorkspace.shared.open(url) }
    }
    /// A ⌘-clicked `#tag`: the app searches the gallery for it.
    public var openTag: (String) -> Void = { _ in }

    /// Where relative image paths point: the note's folder. Pictures are only shown once it is set.
    public var imageFolder: URL? {
        didSet {
            images.removeAll()
            imagesBeingLoaded.removeAll()
            failedImages.removeAll()
            invalidateDisplay(fullRange)
        }
    }
    /// Claims a place for a pasted or dropped picture and answers at once with the path to write in the note,
    /// relative to the notes folder. The app writes the picture in the background and calls `pictureSaved(at:)`
    /// when it is there (audit CP-10). Returning `nil` leaves the paste to the text view.
    public var storeImage: (_ picture: PastedPicture, _ preferredName: String, _ fileExtension: String) -> String? = {
        _, _, _ in nil
    }
    /// The note in the editor is encrypted, locked or not: a picture pasted into it is sealed (whole-note encryption
    /// design, 2026-12-06). The app sets it with the note; a note's own window never shows an encrypted note.
    public var holdsEncryptedNote = false

    /// Whether `:shortcode` suggestions show and complete shortcodes turn into emoji.
    public var emojiShortcodes = true {
        didSet { if !emojiShortcodes { dismissCompletion() } }
    }
    /// Note titles suggested inside `[[`; the app keeps them up to date.
    public var noteTitles: [String] = []
    /// Tags suggested after `#`, gathered from the notes by the app.
    public var knownTags: [String] = []

    /// Labels of the copy button on code blocks; set localized strings from the app.
    public var copyLabel = "Copy"
    public var copiedLabel = "Copied"
    /// What VoiceOver offers as the action that copies the code block at the caret; set a localized string.
    public var copyCodeBlockLabel = "Copy Code Block"
    /// What VoiceOver calls the suggestion list; set a localized string from the app.
    public var suggestionsLabel = "Suggestions" {
        didSet { completionPanel.listLabel = suggestionsLabel }
    }
    /// The pasteboard code blocks are copied to (tests use a private one).
    var pasteboard = NSPasteboard.general
    /// The start of the opening fence whose button shows `copiedLabel`.
    private var copiedFence: Int?

    /// Shows the raw Markdown with no styling.
    /// Focus mode: every line but the ones being written fades, so the sentence at hand stands out.
    public var focusMode = false {
        didSet { if focusMode != oldValue { invalidateDisplay(fullRange) } }
    }
    /// Typewriter mode: the line being written stays in the middle of the view, and the text moves under it.
    public var typewriterMode = false {
        didSet {
            guard typewriterMode != oldValue else { return }
            fitTypewriterInset()
            centerCaretLineSoon()
        }
    }
    static let textInset = NSSize(width: 16, height: 28)
    private var centeringScheduled = false

    /// How much of a faded line shows in focus mode.
    nonisolated static let focusDimming: CGFloat = 0.3

    public var showsMarkdownSource = false {
        didSet {
            guard showsMarkdownSource != oldValue else { return }
            invalidateDisplay(fullRange)
            placeTableButtonSoon()
        }
    }

    /// Fonts and sizes. Setting it restyles the text that is already loaded.
    public var style = EditorStyle() {
        didSet {
            styler = ParagraphStyler(style: style)
            tableWidths.removeAll()
            applyBaseStyle()
        }
    }
    private lazy var styler = ParagraphStyler(style: style)
    private let undo = UndoManager()
    private var isLoading = false
    /// Character ranges (whole lines) whose syntax is currently shown.
    private var revealed: [NSRange] = []
    private var pendingInvalidation: NSRange?

    private var storage: NSTextStorage { textView.textStorage! }
    private var contentStorage: NSTextContentStorage { textView.textContentStorage! }
    private var layoutManager: NSTextLayoutManager { textView.textLayoutManager! }
    private var fullRange: NSRange { NSRange(location: 0, length: storage.length) }

    public override init() {
        scrollView = MarkdownTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? MarkdownTextView, textView.textLayoutManager != nil else {
            preconditionFailure("expected a TextKit 2 MarkdownTextView")
        }
        self.textView = textView
        super.init()
        // The window draws the background, so the editor can sit on a translucent sheet.
        scrollView.drawsBackground = false
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false  // Markdown needs straight quotes and dashes
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = Self.textInset
        scrollView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(viewResized), name: NSView.frameDidChangeNotification, object: scrollView)
        textView.typingAttributes = style.baseAttributes
        textView.font = style.baseFont
        textView.delegate = self
        storage.delegate = self
        contentStorage.delegate = self
        layoutManager.delegate = self
        textView.editor = self
    }

    // MARK: Find

    /// Every match of the current find query, and which one is shown.
    private(set) var matches: [NSRange] = []
    private(set) var currentMatch: Int?

    private var pattern = FindMatches.Pattern("", isRegularExpression: false)

    /// Highlights every occurrence of `query` and selects the one at or after the caret.
    /// - Returns: how many matches there are.
    @discardableResult
    public func find(_ query: String, isRegularExpression: Bool = false) -> Int {
        pattern = FindMatches.Pattern(query, isRegularExpression: isRegularExpression)
        let caret = textView.selectedRange().location
        matches = pattern.ranges(in: text)
        currentMatch = FindMatches.index(nearest: caret, in: matches)
        showCurrentMatch()
        return matches.count
    }

    /// Finds the matches again after the text changed, so a range always points at a match in the current text.
    /// The selection is left alone: this runs while the text storage is still processing the edit.
    /// - Parameter edit: the replaced range (in the text before the edit) and the change in length; `nil` after
    ///   `load()`, when the whole text is new.
    private func refreshMatches(near location: Int, edit: (replaced: NSRange, delta: Int)? = nil) {
        guard !pattern.query.isEmpty else { return }
        let old = matches
        let oldCurrent = currentMatch.flatMap { old.indices.contains($0) ? old[$0] : nil }
        matches = pattern.ranges(in: storage.string)
        currentMatch = matches.isEmpty ? nil : FindMatches.index(nearest: location, in: matches)
        guard let edit else {
            if !old.isEmpty || !matches.isEmpty { invalidateDisplay(fullRange) }
            return
        }
        // Only what the edit changed is redrawn; matches that merely moved keep their look (review RV-4).
        var redraw = FindMatches.changedRanges(old: old, new: matches, replaced: edit.replaced, delta: edit.delta)
        let newCurrent = currentMatch.map { matches[$0] }
        let movedCurrent = oldCurrent.map { shift($0, by: edit.replaced, delta: edit.delta) }
        if movedCurrent != newCurrent { redraw += [movedCurrent, newCurrent].compactMap { $0 } }
        for range in redraw { invalidateDisplay(range) }
    }

    /// Whether the query was meant as a regular expression but could not be understood.
    public var findPatternIsBroken: Bool { pattern.isBroken }

    /// Replaces the match in view, then finds the matches again. `$1` works when the query is an expression.
    /// - Returns: whether something was replaced.
    @discardableResult
    public func replaceCurrentMatch(with replacement: String) -> Bool {
        guard let index = currentMatch, matches.indices.contains(index), NSMaxRange(matches[index]) <= storage.length
        else { return false }
        let range = matches[index]
        let text = pattern.replacement(replacement, for: range, in: self.text)
        textView.breakUndoCoalescing()  // each replacement is its own undo step
        guard textView.shouldChangeText(in: range, replacementString: text) else { return false }
        storage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: style.baseAttributes))
        textView.didChangeText()
        textView.setSelectedRange(NSRange(location: range.location + (text as NSString).length, length: 0))
        find(pattern.query, isRegularExpression: pattern.regularExpression != nil)
        return true
    }

    /// Replaces every match in one undoable edit.
    /// - Returns: how many were replaced.
    @discardableResult
    public func replaceAllMatches(with replacement: String) -> Int {
        let count = matches.count
        guard count > 0 else { return 0 }
        let replaced = pattern.replacingAll(replacement, in: text)
        let whole = fullRange
        textView.breakUndoCoalescing()
        guard replaced != text, textView.shouldChangeText(in: whole, replacementString: replaced) else { return 0 }
        storage.replaceCharacters(
            in: whole, with: NSAttributedString(string: replaced, attributes: style.baseAttributes))
        textView.didChangeText()
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        find(pattern.query, isRegularExpression: pattern.regularExpression != nil)
        return count
    }

    /// Moves to the next (`1`) or previous (`-1`) match, wrapping around.
    public func goToMatch(step: Int) {
        guard let current = currentMatch else { return }
        currentMatch = FindMatches.index(current, steppedBy: step, count: matches.count)
        // Only the two matches that change colour are redrawn, not the whole text (audit CP-8).
        showCurrentMatch(
            redrawing: [current, currentMatch].compactMap { $0 }.filter(matches.indices.contains).map {
                matches[$0]
            })
    }

    /// Which match is shown, counting from 1, and how many there are, for the find bar.
    public var findProgress: (current: Int, total: Int) {
        (currentMatch.map { $0 + 1 } ?? 0, matches.count)
    }

    public func clearFind() {
        pattern = FindMatches.Pattern("", isRegularExpression: false)
        matches = []
        currentMatch = nil
        invalidateDisplay(fullRange)
    }

    /// - Parameter redrawing: the ranges whose look changed; the whole text when the matches themselves changed.
    private func showCurrentMatch(redrawing: [NSRange]? = nil) {
        if let index = currentMatch, matches.indices.contains(index) {
            textView.setSelectedRange(matches[index])
            textView.scrollRangeToVisible(matches[index])
        }
        for range in redrawing ?? [fullRange] { invalidateDisplay(range) }
    }

    /// Re-applies the base font to the stored text and redraws everything.
    private func applyBaseStyle() {
        keepingPlace {
            textView.typingAttributes = style.baseAttributes
            textView.font = style.baseFont
            storage.setAttributes(style.baseAttributes, range: fullRange)
            invalidateDisplay(fullRange)
        }
    }

    func appearanceDidChange() {
        keepingPlace { invalidateDisplay(fullRange) }
    }

    /// Redraws the whole text with the line at the top of the view left where it is: TextKit estimates the heights
    /// above the view anew, and a scrolled note would jump to other text.
    private func keepingPlace(_ redraw: () -> Void) {
        let clip = scrollView.contentView
        let scrolled = clip.bounds.minY
        guard scrolled > 0 else { return redraw() }
        let first = NSRange(
            location: textView.characterIndexForInsertion(at: NSPoint(x: 0, y: scrolled)),
            length: 0)
        let before = containerRect(of: first)
        redraw()
        guard let before else { return }
        textView.scrollRangeToVisible(first)  // lays out down to the line, so its rect is known
        guard let after = containerRect(of: first) else { return }
        let place = clip.bounds.offsetBy(dx: 0, dy: scrolled + after.minY - before.minY - clip.bounds.minY)
        clip.scroll(to: clip.constrainBoundsRect(place).origin)
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: Text

    public var text: String { storage.string }

    /// The headings of the text, for the outline.
    public var headings: [Heading] { document.headings }

    /// Replaces the whole text, clears undo and puts the caret at `selection` (default: the end).
    public func load(_ text: String, selection: NSRange? = nil) {
        // What was measured or clicked in the previous text means nothing in this one.
        tableWidths.removeAll()
        sidewaysOffsets.removeAll()
        hoveredPicture = nil
        resizedPicture = nil
        copiedFence = nil
        // Decoded pictures are large: keep only those this text still shows (audit CP-6).
        images = images.filter { text.contains($0.key) }
        imagesBeingLoaded.removeAll()
        failedImages.removeAll()
        isLoading = true
        document = MarkdownDocument(text)
        storage.setAttributedString(NSAttributedString(string: text, attributes: style.baseAttributes))
        isLoading = false
        pendingInvalidation = nil
        revealed = []
        refreshMatches(near: 0)  // the matches of the previous text mean nothing in this one
        let length = storage.length
        textView.setSelectedRange(selection.map { clamped($0) } ?? NSRange(location: length, length: 0))
        textView.scrollRangeToVisible(textView.selectedRange())
        undo.removeAllActions()
        updateRevealedLines()
        placeTableButtonSoon()
    }

    /// Selects `range`, clamped to the text, and scrolls it into view.
    public func select(_ range: NSRange) {
        textView.setSelectedRange(clamped(range))
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    /// Selects `range` and scrolls it to the top of the view, so a heading jumped to starts its section there.
    /// Near the end of the text the view stops where the text does, as scrolling always does.
    public func selectAtTop(_ range: NSRange) {
        let range = clamped(range)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)  // lays out down to the line, so its rect is known
        guard let rect = containerRect(of: range) else { return }
        // A rectangle as tall as the viewport, starting at the line: scrolling the least to show all of it puts
        // the line at the top, and AppKit stops at the end of the text on its own.
        let top = rect.minY + textView.textContainerInset.height - Self.roomAboveHeading
        textView.scrollToVisible(NSRect(x: 0, y: top, width: 1, height: scrollView.contentView.bounds.height))
    }

    // MARK: Mirroring edits into the parser

    public func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters), !isLoading else { return }
        let copied = copiedFence
        copiedFence = nil
        tableWidths.removeAll()  // a cell that grew moves the columns of every row of its table
        let replaced = NSRange(location: editedRange.location, length: editedRange.length - delta)
        // Blocks keep how far they are scrolled sideways, those after the edit moved with it; one the edit cut into
        // starts again. A table changed from its first character on (a row added) is still where it was.
        sidewaysOffsets = sidewaysOffsets.reduce(into: [:]) { kept, entry in
            if entry.key <= replaced.location {
                kept[entry.key] = entry.value
            } else if entry.key >= NSMaxRange(replaced) {
                kept[entry.key + delta] = entry.value
            }
        }
        refreshMatches(near: editedRange.location, edit: (replaced, delta))
        let replacement = textStorage.mutableString.substring(with: editedRange)
        let changedLines = document.replaceCharacters(in: replaced, with: replacement)
        assert(document.length == textStorage.length, "MarkdownDocument out of sync with the text")

        // Lines whose block structure changed may lie outside the edited paragraphs, which TextKit refreshes
        // itself; refresh them once the edit is complete.
        let first = document.line(at: changedLines.lowerBound)
        let last = document.line(at: changedLines.upperBound - 1)
        var affected = NSRange(
            location: first.range.location,
            length: NSMaxRange(last.range) + last.separatorLength - first.range.location)
        // Widening one cell re-aligns the whole table, so every row of it is redrawn, not just the edited line.
        for index in [changedLines.lowerBound, changedLines.upperBound - 1] {
            if let table = tableRange(containing: index) { affected = NSUnionRange(affected, table) }
        }
        if let copied {  // its button said "Copied"; the edit forgot the copy, so it says Copy again
            let fence = shift(NSRange(location: copied, length: 0), by: replaced, delta: delta).location
            let line = document.line(at: document.lineIndex(containing: min(fence, document.length)))
            affected = NSUnionRange(affected, NSRange(location: line.range.location, length: line.range.length))
        }
        pendingInvalidation =
            pendingInvalidation.map { NSUnionRange(shift($0, by: replaced, delta: delta), affected) }
            ?? affected
        revealed = revealed.map { shift($0, by: replaced, delta: delta) }
    }

    /// The start of a table row an edit is about to leave blank, between two other rows. A blank line ends a table,
    /// so the rows under it turned into plain text (the owner's report of 2026-10-06); once the edit is in, the
    /// emptied row goes, line break and all, as Delete Row would, and the table stays whole.
    private var emptiedTableRow: Int?

    public func textView(
        _ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?
    ) -> Bool {
        emptiedTableRow = nil
        guard let text, !isLoading, !textView.hasMarkedText(), NSMaxRange(range) <= storage.length else { return true }
        let index = document.lineIndex(containing: range.location)
        let line = document.line(at: index)
        guard case .table(let info) = line.info.block, info.row == .body, index + 1 < document.lineCount,
            case .table = document.line(at: index + 1).info.block, NSMaxRange(range) <= NSMaxRange(line.range),
            !text.contains(where: \.isNewline)
        else { return true }
        let left = (storage.mutableString.substring(with: line.range) as NSString).replacingCharacters(
            in: NSRange(location: range.location - line.range.location, length: range.length), with: text)
        if left.allSatisfy({ $0 == " " || $0 == "\t" }) { emptiedTableRow = line.range.location }
        return true
    }

    /// Takes out the blank line a table row was emptied to, with the line break before it, the caret at the end of
    /// the row above. It runs in the same key press as the edit, so one Undo puts both back.
    private func removeEmptiedTableRow() {
        guard let start = emptiedTableRow else { return }
        emptiedTableRow = nil
        guard start > 0, start <= storage.length else { return }
        let line = document.line(at: document.lineIndex(containing: start))
        guard line.range.location == start,
            storage.mutableString.substring(with: line.range).allSatisfy({ $0 == " " || $0 == "\t" })
        else { return }
        let removed = NSRange(location: start - 1, length: line.range.length + 1)
        guard textView.shouldChangeText(in: removed, replacementString: "") else { return }
        storage.replaceCharacters(in: removed, with: "")
        textView.didChangeText()
        textView.setSelectedRange(NSRange(location: removed.location, length: 0))
    }

    public func textDidChange(_ notification: Notification) {
        removeEmptiedTableRow()
        flushInvalidation()
        onTextChange?()
        updateCompletion()
        placeTableButtonSoon()
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        flushInvalidation()
        updateRevealedLines()
        updateCompletion()
        centerCaretLineSoon()
        placeTableButtonSoon()
    }

    // MARK: Typewriter mode

    /// Half a view of room above and below the text in typewriter mode, so the first and last lines can reach the
    /// middle too; the usual margin otherwise.
    private func fitTypewriterInset() {
        let height =
            typewriterMode
            ? max(Self.textInset.height, (scrollView.contentView.bounds.height / 2).rounded()) : Self.textInset.height
        guard textView.textContainerInset.height != height else { return }
        textView.textContainerInset = NSSize(width: Self.textInset.width, height: height)
    }

    @objc private func viewResized() {
        if viewportWidth != drawnViewport {
            drawnViewport = viewportWidth
            redrawWideBlocks()
        }
        placeTableButtonSoon()
        guard typewriterMode else { return }
        fitTypewriterInset()
        centerCaretLineSoon()
    }

    /// Once the edit or the move that changed the selection is laid out, and once per run of the event loop.
    private func centerCaretLineSoon() {
        guard typewriterMode, !centeringScheduled else { return }
        centeringScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            centeringScheduled = false
            centerCaretLine()
        }
    }

    /// Scrolls so the caret's line sits in the middle of the view, as far as the text allows.
    func centerCaretLine() {
        guard typewriterMode, textView.window != nil else { return }
        let selection = clamped(textView.selectedRange())
        // A caret far from the view (⌘↓, a search hit) is on a line TextKit has not laid out yet.
        textView.scrollRangeToVisible(selection)
        guard let middle = caretLineMiddle(selection), let travel = DirectScrolling.travel(of: scrollView) else {
            return
        }
        let clip = scrollView.contentView
        let wanted = middle + textView.textContainerOrigin.y - clip.bounds.height / 2
        let y = min(max(wanted, travel.lowerBound), travel.upperBound)
        guard abs(y - clip.bounds.origin.y) > 0.5 else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scrollView.reflectScrolledClipView(clip)
    }

    public func undoManager(for view: NSTextView) -> UndoManager? { undo }

    /// `range` limited to the text. Unlike `NSIntersectionRange`, keeps an empty range at the very end
    /// (which `NSIntersectionRange` turns into `{0, 0}`).
    private func clamped(_ range: NSRange) -> NSRange {
        let location = min(max(range.location, 0), storage.length)
        return NSRange(location: location, length: min(NSMaxRange(range), storage.length) - location)
    }

    /// Where a range recorded before an edit lies afterwards.
    private func shift(_ range: NSRange, by replaced: NSRange, delta: Int) -> NSRange {
        if range.location >= NSMaxRange(replaced) {
            return NSRange(location: range.location + delta, length: range.length)
        }
        if NSMaxRange(range) <= replaced.location { return range }
        return NSRange(location: min(range.location, replaced.location), length: max(0, range.length + delta))
    }

    // MARK: Showing syntax under the selection

    private func updateRevealedLines() {
        let now = revealedRanges()
        guard now != revealed else { return }
        let previous = revealed
        revealed = now
        for range in previous + now { invalidateDisplay(range) }
    }

    private func revealedRanges() -> [NSRange] {
        guard !showsMarkdownSource else { return [] }
        return textView.selectedRanges.map { value in
            let selection = clamped(value.rangeValue)
            let first = document.line(at: document.lineIndex(containing: selection.location))
            let last = document.line(at: document.lineIndex(containing: NSMaxRange(selection)))
            return NSRange(
                location: first.range.location,
                length: NSMaxRange(last.range) + last.separatorLength - first.range.location)
        }
    }

    private func isRevealed(_ line: MarkdownDocument.Line) -> Bool {
        // While loading, the selection still points into the previous text; the caret line is revealed afterwards.
        guard !isLoading else { return false }
        return textView.selectedRanges.contains { value in
            let selection = clamped(value.rangeValue)
            return selection.location <= NSMaxRange(line.range) && NSMaxRange(selection) >= line.range.location
        }
    }

    // MARK: Invalidation

    /// Makes TextKit ask for these paragraphs again, without changing the text or its attributes.
    private func invalidateDisplay(_ range: NSRange) {
        let range = NSIntersectionRange(range, fullRange)
        guard range.length > 0 || storage.length == 0 else { return }
        guard storage.editedMask.isEmpty else {  // cannot re-enter an edit; try again once it is over
            pendingInvalidation = pendingInvalidation.map { NSUnionRange($0, range) } ?? range
            DispatchQueue.main.async { [weak self] in self?.flushInvalidation() }
            return
        }
        storage.beginEditing()
        storage.edited(.editedAttributes, range: range, changeInLength: 0)
        storage.endEditing()
    }

    private func flushInvalidation() {
        guard let range = pendingInvalidation else { return }
        pendingInvalidation = nil
        invalidateDisplay(range)
    }

    // MARK: Images

    private var images: [String: Decorations.Image] = [:]
    /// The pictures being read, each by its own read: only a read still named here keeps what it found. Another text,
    /// another folder or a picture saved since forgets the reads under way.
    private(set) var imagesBeingLoaded: [String: UUID] = [:]
    /// Sources that could not be read or decoded; tried again only when a note is loaded (audit CP-7).
    private(set) var failedImages: Set<String> = []

    /// `CGImage` is immutable, so a background task may hand one back.
    private struct LoadedImage: @unchecked Sendable {
        let image: CGImage
        let pixels: CGSize
    }

    /// The picture of an `![alt](source)` that stands on a line of its own, once it is loaded, as large as `requested`
    /// says or fitted to `width`. The file is read and decoded off the main thread, and the lines showing it are
    /// redrawn when it arrives.
    func image(for source: String, width: CGFloat, requested: CGFloat? = nil) -> Decorations.Image? {
        if let ready = images[source] { return fitted(ready, width: width, requested: requested) }
        guard imagesBeingLoaded[source] == nil, !failedImages.contains(source),
            Self.pictureURL(for: source, in: imageFolder) != nil
        else { return nil }
        let folder = imageFolder
        let read = UUID()
        imagesBeingLoaded[source] = read
        Task { [weak self] in
            let scale = NSScreen.main?.backingScaleFactor ?? 2
            let loaded = await Task.detached(priority: .userInitiated) { Self.load(source, in: folder, scale: scale) }
                .value
            guard let self, imagesBeingLoaded[source] == read else { return }
            imagesBeingLoaded[source] = nil
            guard let loaded else {
                failedImages.insert(source)
                return
            }
            images[source] = Decorations.Image(image: loaded.image, size: loaded.pixels)
            redrawLines(showing: source)
        }
        return nil
    }

    /// As wide as the note asks, `![alt|300](file)`, in its own proportions, even wider than the text: it then
    /// scrolls sideways. Otherwise scaled to the text width, never enlarged, and never taller than the sheet is likely
    /// to be.
    private func fitted(_ picture: Decorations.Image, width: CGFloat, requested: CGFloat?) -> Decorations.Image {
        if let requested, picture.size.width > 0 {
            let height = (requested * picture.size.height / picture.size.width).rounded()
            return Decorations.Image(image: picture.image, size: CGSize(width: requested.rounded(), height: height))
        }
        let available = max(40, width)
        var size = picture.size
        if size.width > available { size = CGSize(width: available, height: size.height * available / size.width) }
        let maxHeight: CGFloat = 520
        if size.height > maxHeight { size = CGSize(width: size.width * maxHeight / size.height, height: maxHeight) }
        return Decorations.Image(
            image: picture.image, size: CGSize(width: size.width.rounded(), height: size.height.rounded()))
    }

    /// The file a picture's source names; the editor and the export find pictures by the same rule
    /// (`Attachments.pictureURL`).
    nonisolated static func pictureURL(for source: String, in folder: URL?) -> URL? {
        Attachments.pictureURL(for: source, in: folder)
    }

    /// Larger files are not pictures anyone pastes into a note; reading one would only stall and eat memory.
    nonisolated static let largestPicture = Attachments.largestPicture

    /// Only a regular file of a sane size is read: a note can name `/dev/zero` or a pipe, whose read never ends
    /// (audit SEC-4). Looks at the file without reading it.
    nonisolated static func isReadablePicture(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
            values.isRegularFile == true
        else { return false }
        return (values.fileSize ?? 0) <= largestPicture
    }

    /// The bytes and the file name (a sealed picture's own name) of the picture `source` names; nil when missing, not a
    /// regular file, over `largestPicture`, or sealed and not opened by the link's key. The one reader of the editor
    /// and the exports: a sealed picture is opened in memory, its plain bytes never reach the disk (whole-note
    /// encryption design, 2026-12-06).
    nonisolated static func pictureData(for source: String, in folder: URL?) -> (bytes: Data, name: String)? {
        guard let url = pictureURL(for: source, in: folder), isReadablePicture(url) else { return nil }
        let isSealed = url.pathExtension.lowercased() == SealedPicture.fileExtension
        let key = SealedPicture.parts(of: source).key
        // A sealed file its link holds no key for is not read: nothing could open it (review of Task 4).
        guard !isSealed || key != nil,
            let file = try? Data(contentsOf: url, options: .mappedIfSafe)  // unreadable: shown as missing
        else { return nil }
        guard isSealed, let key else { return (file, url.lastPathComponent) }
        guard let opened = try? SealedPicture.open(file, with: key) else { return nil }  // another key, or changed
        return (opened.bytes, opened.name)
    }

    private nonisolated static func load(_ pictureSource: String, in folder: URL?, scale: CGFloat) -> LoadedImage? {
        guard let data = pictureData(for: pictureSource, in: folder)?.bytes,
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2_000,
                ] as CFDictionary)
        else { return nil }
        return LoadedImage(
            image: image,
            pixels: CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
    }

    private func redrawLines(showing source: String) {
        let text = storage.mutableString
        for index in 0..<document.lineCount {
            // A plain substring check first, so only lines that mention the file are parsed (audit CP-7).
            let range = document.line(at: index).range
            guard text.range(of: source, options: .literal, range: range).location != NSNotFound,
                imageSource(inLineAt: index) == source
            else { continue }
            let line = document.line(at: index)
            invalidateDisplay(NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
        }
        flushInvalidation()
    }

    /// The file of an image that stands alone on a line, with nothing else but spaces around it.
    func imageSource(inLineAt index: Int) -> String? { picture(inLineAt: index)?.source }

    /// The file and the width written for an image that stands alone on a line.
    private func picture(inLineAt index: Int) -> (source: String, width: Int?)? {
        let line = document.line(at: index)
        guard case .paragraph = line.info.block, line.info.listItem == nil else { return nil }
        let spans = document.spans(inLineAt: index)
        guard let image = spans.first(where: { if case .image = $0.kind { true } else { false } }),
            case .image(let source, let width) = image.kind
        else { return nil }
        // Everything outside the image markup has to be blank for the picture to take the line.
        let markup = spans.filter { $0.kind == .syntax || $0.range == image.range }
        let covered = markup.reduce(into: IndexSet()) {
            $0.insert(integersIn: $1.range.lowerBound..<$1.range.upperBound)
        }
        let text = storage.mutableString.substring(with: line.range) as NSString
        for offset in 0..<text.length where !covered.contains(offset) {
            // A surrogate half (an emoji beyond the BMP) is text, not a space (audit ED-12).
            guard let scalar = Unicode.Scalar(text.character(at: offset)), CharacterSet.whitespaces.contains(scalar)
            else { return nil }
        }
        return (source, width)
    }

    /// The picture a line shows and how large: the width being dragged, the one the note asks, or the text's.
    private func shownPicture(inLineAt index: Int) -> Decorations.Image? {
        guard let found = picture(inLineAt: index) else { return nil }
        let key = document.line(at: index).range.location
        let requested = resizedPicture?.key == key ? resizedPicture?.width : found.width.map { CGFloat($0) }
        return image(for: found.source, width: viewportWidth, requested: requested)
    }

    /// Saves an image from the pasteboard next to the notes and writes its Markdown. Answers `false` when there
    /// is no image on it, so the text view pastes as usual.
    func insertImage(from pasteboard: NSPasteboard) -> Bool {
        guard textView.isEditable, let found = Self.imageData(on: pasteboard),
            let path = storeImage(found.picture, found.name, found.fileExtension)
        else { return false }
        // Brackets in the name and parentheses in the path would end the markup early (audit ED-14).
        let alt = found.name.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        let markdown = "![\(alt)](\(Self.markdownPath(path)))"
        return run { _, selection in
            TextEdit(
                range: selection, replacement: markdown,
                selection: NSRange(location: selection.location + (markdown as NSString).length, length: 0))
        }
    }

    /// Pastes `pasteboard` at the caret as ⌘V would: text, or a picture saved next to the notes.
    public func paste(from pasteboard: NSPasteboard) {
        guard textView.isEditable else { return }
        _ = textView.readSelection(from: pasteboard)
    }

    /// A relative path as it is written in the note: percent-encoded, parentheses included (audit ED-14).
    static func markdownPath(_ path: String) -> String {
        Attachments.linkPath(path)
    }

    /// The picture at `relativePath` has been written: a load that found the file still empty is forgotten, and the
    /// lines showing it draw it now.
    public func pictureSaved(at relativePath: String) {
        let source = Self.markdownPath(relativePath)
        imagesBeingLoaded[source] = nil  // a read under way may have found the file still empty
        failedImages.remove(source)
        images[source] = nil
        redrawLines(showing: source)
    }

    /// An image file on the pasteboard, or raw image data (a screenshot, a copied picture). Nothing is read from a
    /// file or converted here: that is the picture's own work, done off the main thread.
    static func imageData(on pasteboard: NSPasteboard) -> (picture: PastedPicture, name: String, fileExtension: String)?
    {
        // Only files: a copied web link is text, and reading it would download it on the main thread.
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            as? [URL],
            let url = urls.first(where: {
                NSImage.imageTypes.contains(UTType(filenameExtension: $0.pathExtension)?.identifier ?? "")
            }),
            isReadablePicture(url)
        {
            return (.file(url), url.deletingPathExtension().lastPathComponent, url.pathExtension.lowercased())
        }
        // Copied text often carries a picture of itself (cells from Numbers or Excel): text wins.
        guard pasteboard.availableType(from: [.string]) == nil else { return nil }
        // The pasteboard's bytes are taken now, while they are there; turning TIFF into PNG waits for later.
        if let png = pasteboard.data(forType: .png) { return (.bytes(png), "", "png") }
        if let tiff = pasteboard.data(forType: .tiff) { return (.tiff(tiff), "", "png") }
        return nil
    }

    // MARK: Tables

    /// Column widths of the table a line belongs to, measured once per table and kept until the text changes.
    private var tableWidths: [Int: [CGFloat]] = [:]

    /// The characters of the whole table a line belongs to, when it is part of one.
    private func tableRange(containing index: Int) -> NSRange? {
        guard index < document.lineCount, case .table = document.line(at: index).info.block else { return nil }
        var first = index
        while first > 0, case .table = document.line(at: first - 1).info.block { first -= 1 }
        var last = index
        while last + 1 < document.lineCount, case .table = document.line(at: last + 1).info.block { last += 1 }
        let start = document.line(at: first).range.location
        let end = document.line(at: last)
        return NSRange(location: start, length: NSMaxRange(end.range) + end.separatorLength - start)
    }

    /// The widths the cells of this row are laid out in, or nothing when the line is not part of a table.
    func tableColumns(forLineAt index: Int) -> [CGFloat] {
        guard case .table(let info) = document.line(at: index).info.block else { return [] }
        if let cached = tableWidths[index] { return cached }  // every row is cached, so no walk up (audit CP-9)
        var first = index
        while first > 0, case .table = document.line(at: first - 1).info.block { first -= 1 }
        let text = storage.mutableString
        let bold = NSFontManager.shared.convert(style.baseFont, toHaveTrait: .boldFontMask)
        var widths = [CGFloat](repeating: 0, count: info.alignments.count)
        var row = first
        while row < document.lineCount, case .table(let rowInfo) = document.line(at: row).info.block {
            let line = document.line(at: row)
            let font = rowInfo.row == .header ? bold : style.baseFont
            let lineText = text.substring(with: line.range) as NSString
            let spans = document.spans(inLineAt: row)
            for (column, cell) in rowInfo.cells.enumerated() where column < widths.count {
                let cellText = ParagraphStyler.visibleText(of: cell, in: lineText, spans: spans)
                widths[column] = max(widths[column], (cellText as NSString).size(withAttributes: [.font: font]).width)
            }
            row += 1
        }
        let padded = widths.map { ($0 + 2 * style.tableCellInset).rounded(.up) }
        for measured in first..<row { tableWidths[measured] = padded }
        return padded
    }

    /// Whether the line is the last one of its table, which leaves room under it.
    private func isLastTableLine(_ index: Int) -> Bool {
        guard case .table = document.line(at: index).info.block else { return false }
        guard index + 1 < document.lineCount else { return true }
        if case .table = document.line(at: index + 1).info.block { return false }
        return true
    }

    /// The table's next line that is drawn as a row of its own: the delimiter row only while it shows its Markdown.
    private func nextTableRow(after index: Int) -> Int? {
        var next = index + 1
        while next < document.lineCount, case .table(let info) = document.line(at: next).info.block {
            if info.row != .delimiter || isRevealed(document.line(at: next)) { return next }
            next += 1
        }
        return nil
    }

    // MARK: The table at the caret

    /// The table the caret is in, as the app's table button and menu need it.
    public struct TableAtCaret: Equatable, Sendable {
        /// The row of the caret's cell: 0 for the header (and the delimiter row under it), then 1, 2… for the rows.
        public let row: Int
        /// The column of the caret's cell, and how that column is lined up.
        public let column: Int
        public let alignment: TableAlignment
        /// Whether a command can apply there: no row above the header, and a table keeps a column.
        public let available: Set<TableAction>
    }

    /// The table the caret is in, or nil outside one.
    public var tableAtCaret: TableAtCaret? {
        guard storage.length > 0, textView.selectedRanges.count == 1 else { return nil }
        let selection = clamped(textView.selectedRange())
        let index = document.lineIndex(containing: selection.location)
        guard case .table(let info) = document.line(at: index).info.block,
            let column = EditCommands.tableColumn(text: storage.mutableString, document: document, selection: selection)
        else { return nil }
        let available = Set(
            TableAction.all.filter {
                EditCommands.table($0, text: storage.mutableString, document: document, selection: selection) != nil
            })
        var row = 0
        var above = index
        while info.row == .body, above > 0, case .table(let earlier) = document.line(at: above - 1).info.block,
            earlier.row == .body
        {
            row += 1
            above -= 1
        }
        if info.row == .body { row += 1 }
        return TableAtCaret(row: row, column: column, alignment: info.alignments[column], available: available)
    }

    /// Changes the table at the caret, as one undoable edit.
    public func perform(_ action: TableAction) {
        _ = run { EditCommands.table(action, text: $0, document: document, selection: $1) }
    }

    /// Remind Me on the checklist item at the caret: a preset's time, or no reminder (nil).
    public func remind(_ preset: ReminderPreset?) {
        let time = preset?.time(from: Date())
        guard preset == nil || time != nil else { return }
        _ = run { EditCommands.remind(time, text: $0, document: document, selection: $1) }
    }

    /// For Remind Me: whether the unticked checklist item at the caret has a reminder; nil outside such an item.
    public var reminderAtCaret: Bool? {
        guard storage.length > 0, textView.selectedRanges.count == 1 else { return nil }
        let spans = document.spans(inLineAt: document.lineIndex(containing: clamped(textView.selectedRange()).location))
        guard spans.contains(where: { $0.kind == .taskMarker(checked: false) }) else { return nil }
        return spans.contains { if case .reminder = $0.kind { true } else { false } }
    }

    /// A button the app lays at the top right corner of the table the caret is in, for its menu; out of the text
    /// elsewhere, and while the Markdown source shows.
    public var tableButton: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            placeTableButtonSoon()
        }
    }
    private var tableButtonScheduled = false

    /// Once the edit or the move is laid out, and once per run of the event loop.
    private func placeTableButtonSoon() {
        guard tableButton != nil, !tableButtonScheduled else { return }
        tableButtonScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            tableButtonScheduled = false
            placeTableButton()
        }
    }

    private func placeTableButton() {
        guard let button = tableButton else { return }
        let selection = clamped(textView.selectedRange())
        guard textView.isEditable, !showsMarkdownSource, storage.length > 0, textView.selectedRanges.count == 1,
            let table = tableRange(containing: document.lineIndex(containing: selection.location)),
            let top = containerRect(of: NSRange(location: table.location, length: 0))
        else { return button.removeFromSuperview() }
        let header = document.line(at: document.lineIndex(containing: table.location))
        let width = tableColumns(forLineAt: header.index).reduce(0, +)
        let shown = min(width - (sidewaysOffsets[table.location] ?? 0), viewportWidth)
        let origin = textView.textContainerOrigin
        let corner = NSPoint(
            x: origin.x + (textView.textContainer?.lineFragmentPadding ?? 0) + shown,
            y: origin.y + top.minY - (isRevealed(header) ? 0 : style.tableCellPadding))
        let size = button.fittingSize
        button.frame = NSRect(
            x: (corner.x - size.width / 2).rounded(), y: (corner.y - size.height / 2).rounded(), width: size.width,
            height: size.height)
        if button.superview !== textView { textView.addSubview(button) }
    }

    // MARK: Sideways

    /// How far each table or picture wider than the text is scrolled sideways, by the first character of its block.
    private var sidewaysOffsets: [Int: CGFloat] = [:]
    /// The text's width the tables and pictures on screen were drawn for.
    private var drawnViewport: CGFloat = 0

    /// The room the text leaves for a table or a picture: the container less its line padding.
    var viewportWidth: CGFloat {
        guard let container = textView.textContainer else { return 400 }
        return container.size.width - container.lineFragmentPadding * 2
    }

    private func sideways(key: Int, contentWidth: CGFloat, showsBar: Bool) -> Decorations.Sideways? {
        let viewport = viewportWidth
        guard contentWidth > viewport + 0.5 else { return nil }
        let offset = min(max(0, sidewaysOffsets[key] ?? 0), contentWidth - viewport)
        return .init(offset: offset, contentWidth: contentWidth, viewport: viewport, showsBar: showsBar)
    }

    /// What a line shows that can be wider than the text, a table off the caret or a picture: the key its offset is
    /// kept under, and its width.
    private func sidewaysExtent(ofLineAt index: Int) -> (key: Int, width: CGFloat)? {
        let line = document.line(at: index)
        if case .table = line.info.block {
            guard !isRevealed(line), let table = tableRange(containing: index) else { return nil }
            return (table.location, tableColumns(forLineAt: index).reduce(0, +))
        }
        guard let picture = shownPicture(inLineAt: index) else { return nil }
        return (line.range.location, picture.size.width)
    }

    /// The table or the picture wider than the text under a point of the text view, by its key; nil where nothing
    /// can move sideways.
    func sidewaysBlock(at point: NSPoint) -> Int? {
        guard !showsMarkdownSource, storage.length > 0 else { return nil }
        let index = textView.characterIndexForInsertion(at: point)
        let line = document.lineIndex(containing: min(index, storage.length))
        guard let block = sidewaysExtent(ofLineAt: line), block.width > viewportWidth + 0.5 else { return nil }
        return block.key
    }

    /// Moves a block sideways by a gesture's delta: a positive one shows more of its left.
    func scrollSideways(block key: Int, by delta: CGFloat) {
        guard key <= storage.length else { return }
        let index = document.lineIndex(containing: key)
        guard let extent = sidewaysExtent(ofLineAt: index), extent.key == key else { return }
        let old = sidewaysOffsets[key] ?? 0
        let new = min(max(0, old - delta), max(0, extent.width - viewportWidth))
        guard new != old else { return }
        sidewaysOffsets[key] = new
        let line = document.line(at: index)
        invalidateDisplay(
            tableRange(containing: index)
                ?? NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
        placeTableButtonSoon()
    }

    /// How far the table under a point is scrolled sideways, so a click there lands on the text it shows.
    func sidewaysShift(at point: NSPoint) -> CGFloat {
        guard !showsMarkdownSource, storage.length > 0 else { return 0 }
        let line = document.line(
            at: document.lineIndex(containing: min(textView.characterIndexForInsertion(at: point), storage.length)))
        guard case .table = line.info.block, !isRevealed(line), let table = tableRange(containing: line.index)
        else { return 0 }
        return sideways(
            key: table.location, contentWidth: tableColumns(forLineAt: line.index).reduce(0, +), showsBar: false)?
            .offset ?? 0
    }

    /// Where a click on a table row drawn in its grid puts the caret: into the cell under the pointer, found by the
    /// column's edges. The grid lines cells up by kerning the hidden pipe before each one, so that one character's
    /// advance spans most of a column, and the nearest character to a point in an empty or short cell lay across a
    /// pipe, in the cell beside it (the owner's report of 2026-10-06). Inside the cell, the nearest character within
    /// its text; an empty cell takes the caret between its pipes, after the first space. Nil off such a row.
    func tableCaret(at point: NSPoint) -> Int? {
        guard !showsMarkdownSource, storage.length > 0 else { return nil }
        let line = document.line(
            at: document.lineIndex(containing: min(textView.characterIndexForInsertion(at: point), storage.length)))
        guard case .table(let info) = line.info.block, info.row != .delimiter, !isRevealed(line) else { return nil }
        let columns = tableColumns(forLineAt: line.index)
        guard !columns.isEmpty else { return nil }
        let shift = sidewaysShift(at: point)
        let x = point.x + shift - textView.textContainerOrigin.x - (textView.textContainer?.lineFragmentPadding ?? 0)
        var edge: CGFloat = 0
        let column =
            columns.indices.first { index in
                edge += columns[index]
                return x < edge
            } ?? columns.count - 1
        let start = line.range.location
        guard column < info.cells.count else { return NSMaxRange(line.range) }  // a row short of cells: its end
        let cell = info.cells[column]
        if cell.length > 0 {
            let nearest = textView.characterIndexForInsertion(at: NSPoint(x: point.x + shift, y: point.y))
            return min(max(nearest, start + cell.location), start + NSMaxRange(cell))
        }
        let text = storage.mutableString
        var pipe = start + cell.location - 1
        while pipe >= start, text.character(at: pipe) != 0x7C { pipe -= 1 }
        return pipe + 1 + min(1, start + cell.location - pipe - 1)
    }

    /// Tables and pictures are drawn for the text's width: after a resize, they are drawn again.
    private func redrawWideBlocks() {
        let text = storage.mutableString
        for index in 0..<document.lineCount {
            let line = document.line(at: index)
            let isTable = if case .table = line.info.block { true } else { false }
            guard isTable || text.range(of: "![", options: .literal, range: line.range).location != NSNotFound
            else { continue }
            invalidateDisplay(NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
        }
    }

    // MARK: Resizing pictures

    /// The picture under the pointer, by the start of its line: it shows its outline and the corner that resizes it.
    private var hoveredPicture: Int?
    /// The picture being resized, by the start of its line, and its width so far.
    private var resizedPicture: (key: Int, width: CGFloat)?
    private var resizeStart: (point: NSPoint, size: CGSize, line: Int)?

    /// Where the picture of a line is drawn in the text view, and how far it shows: a picture wider than the text is
    /// cut at its edge. As laid out: right after an edit above it, until the viewport is laid out again, this is where
    /// it was. The hit tests find the line with `characterIndexForInsertion(at:)` first, which lays the viewport out;
    /// laying it out here as well (`containerRect(of:)`) would cost a pass on every pointer move.
    func pictureFrames(inLineAt index: Int) -> (picture: CGRect, visible: CGRect)? {
        let line = document.line(at: index)
        guard picture(inLineAt: index) != nil,
            let fragment = layoutManager.textLayoutFragment(
                for: textRange(NSRange(location: line.range.location, length: 0)).location)
                as? DecoratedLayoutFragment,
            let local = fragment.pictureFrame
        else { return nil }
        let origin = textView.textContainerOrigin
        let frame = fragment.layoutFragmentFrame
        let picture = local.offsetBy(dx: frame.minX + origin.x, dy: frame.minY + origin.y)
        let visible = picture.intersection(
            CGRect(x: frame.minX + origin.x, y: picture.minY, width: viewportWidth, height: picture.height))
        return (picture, visible)
    }

    /// The line of the picture under a point, if the point is on what shows of it.
    private func pictureLine(at point: NSPoint) -> Int? {
        guard !showsMarkdownSource, storage.length > 0 else { return nil }
        let index = document.lineIndex(containing: min(textView.characterIndexForInsertion(at: point), storage.length))
        guard let frames = pictureFrames(inLineAt: index), frames.visible.contains(point) else { return nil }
        return index
    }

    /// Whether a point is on the corner that resizes a picture: its lower right one, while it shows.
    func isOnPictureCorner(_ point: NSPoint) -> Bool {
        guard let index = pictureLine(at: point), let frames = pictureFrames(inLineAt: index),
            frames.visible.maxX >= frames.picture.maxX - 1
        else { return false }
        let side = DecoratedLayoutFragment.handleSide
        return CGRect(x: frames.picture.maxX - side, y: frames.picture.maxY - side, width: side, height: side)
            .contains(point)
    }

    /// The pointer moved over the text: a picture under it shows its outline and corner.
    func pointerMoved(to point: NSPoint?) {
        let hovered = point.flatMap { pictureLine(at: $0) }.map { document.line(at: $0).range.location }
        guard hovered != hoveredPicture, resizeStart == nil else { return }
        let previous = hoveredPicture
        hoveredPicture = hovered
        for key in [previous, hovered].compactMap(\.self) where key <= storage.length {
            let line = document.line(at: document.lineIndex(containing: key))
            invalidateDisplay(NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
        }
    }

    /// A drag on a picture's corner starts: answers whether there is one under the point.
    func beginPictureResize(at point: NSPoint) -> Bool {
        guard textView.isEditable, isOnPictureCorner(point), let index = pictureLine(at: point),
            let frames = pictureFrames(inLineAt: index)
        else { return false }
        resizeStart = (point, frames.picture.size, index)
        return true
    }

    /// The picture follows the pointer along its diagonal only, so it keeps its proportions; it is drawn at the new
    /// size at once, and the note is changed when the drag ends.
    func resizePicture(to point: NSPoint) {
        guard let start = resizeStart, start.size.width > 0 else { return }
        let size = start.size
        let diagonal = hypot(size.width, size.height)
        let along = ((point.x - start.point.x) * size.width + (point.y - start.point.y) * size.height) / diagonal
        let width = min(max(Self.smallestPicture, size.width * (diagonal + along) / diagonal), Self.widestPicture)
        let line = document.line(at: start.line)
        resizedPicture = (line.range.location, width.rounded())
        invalidateDisplay(NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
    }

    /// The drag ends: the width goes into the note, `![alt|300](file)`, as one undoable edit.
    func endPictureResize() {
        guard let start = resizeStart else { return }
        resizeStart = nil
        guard let resized = resizedPicture else { return }
        _ = run(scrolling: false) {
            EditCommands.imageWidth(
                Int(resized.width), inLineAt: start.line, text: $0, document: document, selection: $1)
        }
        resizedPicture = nil
        let line = document.line(at: start.line)
        invalidateDisplay(NSRange(location: line.range.location, length: line.range.length + line.separatorLength))
    }

    /// The room kept above a heading jumped to, in points.
    private static let roomAboveHeading: CGFloat = 6
    /// How far around a checkbox a click still ticks it, in points.
    private static let checkboxReach: CGFloat = 3
    /// How far around the copy label a click still copies, in points.
    private static let copyLabelReach = CGSize(width: 6, height: 4)
    /// The widths a picture can be dragged to, in points.
    static let smallestPicture: CGFloat = 40
    static let widestPicture: CGFloat = 4_000

    // MARK: TextKit 2 delegates

    public func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange)
        -> NSTextParagraph?
    {
        guard !showsMarkdownSource, document.length == storage.length, NSMaxRange(range) <= storage.length else {
            return nil
        }
        let line = document.line(at: document.lineIndex(containing: range.location))
        guard line.range.location == range.location else { return nil }
        let paragraph = storage.mutableString.substring(with: range)
        let styled = styler.attributedParagraph(
            paragraph, line: line, spans: document.spans(inLineAt: line.index), active: isRevealed(line),
            tableColumns: tableColumns(forLineAt: line.index), lastTableRow: isLastTableLine(line.index),
            imageShown: !isRevealed(line) && imageSource(inLineAt: line.index).flatMap { images[$0] } != nil,
            imageRoom: shownPicture(inLineAt: line.index).map {
                DecoratedLayoutFragment.room(for: $0, in: viewportWidth)
            }
                ?? 0)
        highlightMatches(in: styled, paragraph: range)
        if focusMode, !isRevealed(line) { Self.dim(styled) }
        return NSTextParagraph(attributedString: styled)
    }

    /// Fades every colour of a paragraph for focus mode; hidden syntax, being clear, stays clear.
    static func dim(_ styled: NSMutableAttributedString) {
        let whole = NSRange(location: 0, length: styled.length)
        styled.enumerateAttribute(.foregroundColor, in: whole) { value, range, _ in
            let color = value as? NSColor ?? .labelColor
            styled.addAttribute(
                .foregroundColor, value: color.withAlphaComponent(color.alphaComponent * focusDimming), range: range)
        }
    }

    /// Paints the find matches that fall inside this paragraph; the one in view stands out.
    private func highlightMatches(in styled: NSMutableAttributedString, paragraph: NSRange) {
        for index in FindMatches.indices(overlapping: paragraph, in: matches) {
            let overlap = NSIntersectionRange(matches[index], paragraph)
            guard overlap.length > 0 else { continue }
            let color: NSColor = index == currentMatch ? .systemOrange : .systemYellow
            styled.addAttribute(
                .backgroundColor,
                value: color.withAlphaComponent(
                    index == currentMatch ? EditorLook.currentMatchOpacity : EditorLook.matchOpacity),
                range: NSRange(location: overlap.location - paragraph.location, length: overlap.length))
        }
    }

    public func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let range = textElement.elementRange
        guard !showsMarkdownSource, let range, document.length == storage.length else {
            return NSTextLayoutFragment(textElement: textElement, range: range)
        }
        let start = contentStorage.offset(from: contentStorage.documentRange.location, to: range.location)
        let line = document.line(at: document.lineIndex(containing: start))
        var decorations = styler.decorations(
            line: line, spans: document.spans(inLineAt: line.index), active: isRevealed(line),
            appearance: textView.effectiveAppearance,
            copyLabel: currentCopyLabel(forLineAt: line.index))
        decorations.dimmed = focusMode && !isRevealed(line)
        if case .table(let info) = line.info.block, info.row != .delimiter, !isRevealed(line),
            let table = tableRange(containing: line.index), case let columns = tableColumns(forLineAt: line.index),
            !columns.isEmpty
        {
            let next = nextTableRow(after: line.index)
            decorations.table = styler.tableGrid(
                columns: columns, isHeader: info.row == .header, isLast: next == nil,
                closesBottom: next.map { isRevealed(document.line(at: $0)) } ?? true,
                appearance: textView.effectiveAppearance)
            decorations.sideways = sideways(
                key: table.location, contentWidth: columns.reduce(0, +), showsBar: next == nil)
        } else if let picture = shownPicture(inLineAt: line.index) {
            decorations.image = picture
            decorations.sideways = sideways(key: line.range.location, contentWidth: picture.size.width, showsBar: true)
            decorations.imageHovered = hoveredPicture == line.range.location
        }
        guard !decorations.isEmpty else { return NSTextLayoutFragment(textElement: textElement, range: range) }
        return DecoratedLayoutFragment(
            textElement: textElement, range: range, decorations: decorations, quoteIndent: style.quoteIndent)
    }

    // MARK: Commands

    /// Return, or ⇧Return (`splittingTable`), which in a table puts an empty line under the row instead of going down.
    func handleNewline(splittingTable: Bool = false) -> Bool {
        (splittingTable && run { EditCommands.tableSplit(text: $0, document: document, selection: $1) })
            || run { EditCommands.tableRow(text: $0, document: document, selection: $1) }
            || run { EditCommands.newline(text: $0, document: document, selection: $1) }
    }

    func handleTab(outdent: Bool) -> Bool {
        run { EditCommands.tableTab(text: $0, document: document, selection: $1, outdent: outdent) }
            || run { EditCommands.indent(text: $0, document: document, selection: $1, outdent: outdent) }
    }

    /// Format → Table: a small table where the caret is.
    public func insertTable() {
        _ = run { EditCommands.insertTable(text: $0, selection: $1) }
    }

    func toggleWrap(_ marker: String) {
        _ = run { EditCommands.toggleWrap(marker, text: $0, selection: $1) }
    }

    func insertLink() {
        _ = run { EditCommands.insertLink(text: $0, selection: $1) }
    }

    /// Applies a command as one undoable edit. Returns `false` when the command does not apply here, so the text
    /// view falls back to its default behaviour (also while an input method is composing text).
    private func run(scrolling: Bool = true, _ command: (NSString, NSRange) -> TextEdit?) -> Bool {
        guard textView.isEditable, !textView.hasMarkedText(), textView.selectedRanges.count == 1,
            let edit = command(storage.mutableString, clamped(textView.selectedRange()))
        else { return false }
        if storage.mutableString.substring(with: edit.range) != edit.replacement {
            textView.breakUndoCoalescing()
            guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return true }
            storage.replaceCharacters(
                in: edit.range, with: NSAttributedString(string: edit.replacement, attributes: style.baseAttributes))
            textView.didChangeText()
            textView.breakUndoCoalescing()
        }
        textView.setSelectedRange(edit.selection)
        if scrolling { textView.scrollRangeToVisible(edit.selection) }
        return true
    }

    // MARK: Clicks

    /// ⌘-click opens a link; a click on a drawn checkbox toggles it.
    func handleClick(at point: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard !showsMarkdownSource, storage.length > 0 else { return false }
        let index = textView.characterIndexForInsertion(at: point)
        let line = document.line(at: document.lineIndex(containing: min(index, storage.length)))
        let spans = document.spans(inLineAt: line.index)
        let offset = index - line.range.location

        if modifiers.contains(.command) {
            if let action = link(in: spans, near: offset) {
                openLink(action)
                return true
            }
            switch kind(in: spans, near: offset) {
            case .wikiLink(let name):
                openLink(.openNote(name))
                return true
            case .tag(let name):
                openTag(name)
                return true
            default:
                break
            }
        }
        if case .fence(_, isOpening: true) = line.info.block, copyButtonContains(point, fenceLine: line) {
            copyCodeBlock(openingFenceAt: line.index)
            return true
        }
        guard !isRevealed(line), let box = spans.first(where: { if case .taskMarker = $0.kind { true } else { false } })
        else { return false }
        let boxRange = NSRange(location: line.range.location + box.range.location, length: box.range.length)
        let origin = textView.textContainerOrigin
        let hit =
            containerRect(of: boxRange).map {
                $0.offsetBy(dx: origin.x, dy: origin.y)
                    .insetBy(dx: -Self.checkboxReach, dy: -Self.checkboxReach).contains(point)
            } ?? false
        guard hit else { return false }
        toggleTask(inLineAt: line.index)
        return true
    }

    // MARK: Suggestions

    private(set) lazy var completionPanel: CompletionPanel = {
        let panel = CompletionPanel()
        panel.onPick = { [weak self] suggestion in self?.accept(suggestion) }
        panel.sharingType = sharingType
        panel.listLabel = suggestionsLabel
        return panel
    }()

    /// Whether the editor's own floating windows (the suggestion list) may be captured by screen recording and
    /// sharing; the app sets it together with the sheet's (audit SEC-5).
    public var sharingType: NSWindow.SharingType = .readOnly {
        didSet { completionPanel.sharingType = sharingType }
    }
    /// The text being completed while suggestions are shown.
    private var completionRange: NSRange?

    /// Suggestions currently offered (empty when none are shown).
    var suggestions: [Suggestion] { completionRange == nil ? [] : completionPanel.entries }

    /// Hides the suggestions, for example when the sheet hides.
    public func dismissCompletion() {
        guard completionRange != nil else { return }
        completionRange = nil
        completionPanel.hide()
    }

    private func updateCompletion() {
        let selection = textView.selectedRange()
        guard textView.isEditable, !showsMarkdownSource, !textView.hasMarkedText(),
            textView.selectedRanges.count == 1, selection.length == 0, let window = textView.window,
            let found = completionQuery(at: clamped(selection).location), !found.suggestions.isEmpty,
            let anchor = screenRect(of: found.range)
        else { return dismissCompletion() }
        completionRange = found.range
        completionPanel.show(found.suggestions, near: anchor, parent: window)
    }

    /// What the caret is in the middle of typing: a `:shortcode`, a `[[note name` or a `#tag`.
    private func completionQuery(at caret: Int) -> (range: NSRange, suggestions: [Suggestion])? {
        let text = storage.mutableString
        if emojiShortcodes, let found = EditCommands.shortcodeQuery(text: text, document: document, caret: caret) {
            let entries = EmojiShortcodes.suggestions(for: found.query)
            return (found.range, entries.map { Suggestion(label: "\($0.emoji)  :\($0.shortcode):", insert: $0.emoji) })
        }
        if let found = EditCommands.wikiLinkQuery(text: text, document: document, caret: caret) {
            let titles = Self.names(matching: found.query, in: noteTitles)
            return (found.range, titles.map { Suggestion(label: $0, insert: "[[\($0)]]") })
        }
        if let found = EditCommands.tagQuery(text: text, document: document, caret: caret) {
            // Only the tags the app gathered: scanning the whole note on every keystroke would be too slow.
            // A tag already in use is finished as typed, so Return starts a new line instead of taking a
            // longer tag that begins the same way.
            guard !knownTags.contains(where: { $0.caseInsensitiveCompare(found.query) == .orderedSame }) else {
                return nil
            }
            let names = Self.names(matching: found.query, in: knownTags)
            return (
                found.range, names.filter { $0 != found.query }.map { Suggestion(label: "#\($0)", insert: "#\($0)") }
            )
        }
        return nil
    }

    /// Names that start with the query first, then names that contain it; ignoring case and without repeats.
    private static func names(matching query: String, in names: [String], limit: Int = 8) -> [String] {
        var prefix: [String] = []
        var inside: [String] = []
        var seen: Set<String> = []
        for name in names where seen.insert(name.lowercased()).inserted {
            if name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil {
                prefix.append(name)
            } else if name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                inside.append(name)
            }
        }
        return Array((prefix + inside).prefix(limit))
    }

    /// Where `range` is on screen.
    private func screenRect(of range: NSRange) -> NSRect? {
        guard let bounds = containerRect(of: range), let window = textView.window else { return nil }
        let origin = textView.textContainerOrigin
        return window.convertToScreen(textView.convert(bounds.offsetBy(dx: origin.x, dy: origin.y), to: nil))
    }

    func handleCompletionCommand(_ selector: Selector) -> Bool {
        guard completionRange != nil else { return false }
        switch selector {
        case #selector(NSResponder.moveUp(_:)):
            completionPanel.moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            completionPanel.moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
            guard let entry = completionPanel.selectedEntry else { return false }
            accept(entry)
        case #selector(NSResponder.cancelOperation(_:)):
            dismissCompletion()
        default:
            return false
        }
        return true
    }

    private func accept(_ suggestion: Suggestion) {
        guard let range = completionRange else { return }
        dismissCompletion()
        _ = run { _, _ in EditCommands.replacing(range, with: suggestion.insert) }
    }

    func replaceCompletedShortcode() {
        guard emojiShortcodes else { return }
        _ = run { EditCommands.completedShortcode(text: $0, document: document, caret: $1.location) }
    }

    // MARK: Code blocks

    /// The code between an opening fence and its closing fence (or the end of the text), without quote markers.
    func codeBlockText(openingFenceAt index: Int) -> String {
        var lines: [String] = []
        var next = index + 1
        while next < document.lineCount, case .code = document.line(at: next).info.block {
            let line = document.line(at: next)
            let code = document.spans(inLineAt: next).first { if case .codeBlock = $0.kind { true } else { false } }
            let range = code.map { NSRange(location: line.range.location + $0.range.location, length: $0.range.length) }
            lines.append(storage.mutableString.substring(with: range ?? line.range))
            next += 1
        }
        return lines.joined(separator: "\n")
    }

    func currentCopyLabel(forLineAt index: Int) -> String {
        copiedFence == document.line(at: index).range.location ? copiedLabel : copyLabel
    }

    /// The opening fence of the code block the caret is in, its fences included; nil outside one. The copy button
    /// is drawn inside the text, so this is how the keyboard and VoiceOver reach it (audit A11Y-5).
    public var codeBlockAtCaret: Int? {
        guard document.lineCount > 0 else { return nil }
        var index = document.lineIndex(containing: min(textView.selectedRange().location, storage.length))
        while index >= 0 {
            switch document.line(at: index).info.block {
            case .fence(_, isOpening: true): return index
            case .code, .fence(_, isOpening: false): index -= 1
            default: return nil
            }
        }
        return nil
    }

    /// Copies the code block the caret is in, as its button does. Answers whether there was one.
    @discardableResult
    public func copyCodeBlockAtCaret() -> Bool {
        guard let fence = codeBlockAtCaret else { return false }
        copyCodeBlock(openingFenceAt: fence)
        return true
    }

    /// Copies a code block and shows "Copied" on its button for a moment.
    func copyCodeBlock(openingFenceAt index: Int) {
        pasteboard.markAsCopiedHere(declaring: [.string], concealed: holdsEncryptedNote)
        pasteboard.setString(codeBlockText(openingFenceAt: index), forType: .string)
        let fence = document.line(at: index).range.location
        copiedFence = fence
        invalidateDisplay(document.line(at: index).range)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, copiedFence == fence else { return }
            copiedFence = nil
            invalidateDisplay(NSRange(location: fence, length: 1))
        }
    }

    /// Reads the fence's frame as laid out: `handleClick` found the line with `characterIndexForInsertion(at:)`, which
    /// lays the viewport out (see `pictureFrames`).
    private func copyButtonContains(_ point: NSPoint, fenceLine line: MarkdownDocument.Line) -> Bool {
        let location = textRange(NSRange(location: line.range.location, length: 0)).location
        guard let fragment = layoutManager.textLayoutFragment(for: location),
            let first = fragment.textLineFragments.first
        else { return false }
        let frame = fragment.layoutFragmentFrame
        let label = currentCopyLabel(forLineAt: line.index)
        let local = DecoratedLayoutFragment.copyLabelFrame(
            label, line: first.typographicBounds,
            containerWidth: layoutManager.textContainer?.size.width ?? frame.width, fragmentMinX: frame.minX)
        let origin = textView.textContainerOrigin
        return local.offsetBy(dx: frame.minX + origin.x, dy: frame.minY + origin.y)
            .insetBy(dx: -Self.copyLabelReach.width, dy: -Self.copyLabelReach.height).contains(point)
    }

    /// Ticks or unticks the checkbox of a task line as an undoable edit.
    public func toggleTask(inLineAt index: Int) {
        let line = document.line(at: index)
        guard let checked = line.info.listItem?.checked,
            let box = document.spans(inLineAt: index).first(where: { $0.kind == .taskMarker(checked: checked) })
        else { return }
        let mark = NSRange(location: line.range.location + box.range.location + 1, length: 1)
        let replacement = checked ? " " : "x"
        guard textView.shouldChangeText(in: mark, replacementString: replacement) else { return }
        storage.replaceCharacters(in: mark, with: replacement)
        textView.didChangeText()
    }

    /// The URL of a link or bare URL at a line offset (clicks land between characters, so check both sides).
    /// The span the click landed on, for the kinds that are not links.
    func kind(in spans: [Span], near offset: Int) -> SpanKind? {
        for span in spans
        where NSLocationInRange(offset, span.range) || (offset > 0 && NSLocationInRange(offset - 1, span.range)) {
            switch span.kind {
            case .wikiLink, .tag: return span.kind
            default: continue
            }
        }
        return nil
    }

    /// What following the link under a click does; `nil` when there is none to follow.
    func link(in spans: [Span], near offset: Int) -> LinkAction? {
        for span in spans {
            guard NSLocationInRange(offset, span.range) || (offset > 0 && NSLocationInRange(offset - 1, span.range))
            else {
                continue
            }
            switch span.kind {
            case .link(let destination), .url(let destination):
                if let action = LinkPolicy.action(for: destination) { return action }
            default:
                continue
            }
        }
        return nil
    }

    /// The rectangle of a range on one visual line, in text container coordinates, from its layout fragment.
    /// Lays out the viewport first: right after an edit, and for ranges laid out alone with `ensureLayout(for:)`,
    /// a fragment can report its position as if it were the first one in the container.
    /// The middle of the caret's line, in container coordinates. At the very end of the text no fragment starts
    /// at the caret, so the last line of the last fragment is used: the last line, or the empty one after a final
    /// line break.
    private func caretLineMiddle(_ selection: NSRange) -> CGFloat? {
        if let rect = containerRect(of: selection) { return rect.midY }
        guard selection.location >= storage.length else { return nil }
        var last: NSTextLayoutFragment?
        layoutManager.enumerateTextLayoutFragments(
            from: contentStorage.documentRange.endLocation, options: [.reverse, .ensuresLayout]
        ) { fragment in
            last = fragment
            return false
        }
        guard let last, let line = last.textLineFragments.last else { return nil }
        return last.layoutFragmentFrame.minY + line.typographicBounds.midY
    }

    func containerRect(of range: NSRange) -> CGRect? {
        let start = textRange(NSRange(location: range.location, length: 0)).location
        textView.layoutSubtreeIfNeeded()
        layoutManager.textViewportLayoutController.layoutViewport()
        guard let fragment = layoutManager.textLayoutFragment(for: start) else { return nil }
        let paragraphStart = contentStorage.offset(
            from: contentStorage.documentRange.location, to: fragment.rangeInElement.location)
        let local = range.location - paragraphStart
        guard
            let line = fragment.textLineFragments.first(where: {
                NSLocationInRange(local, $0.characterRange) || local == NSMaxRange($0.characterRange)
            })
        else { return nil }
        let startX = line.locationForCharacter(at: local).x
        let endX = line.locationForCharacter(at: min(local + range.length, NSMaxRange(line.characterRange))).x
        let bounds = line.typographicBounds
        let frame = fragment.layoutFragmentFrame
        return CGRect(
            x: frame.minX + bounds.minX + startX, y: frame.minY + bounds.minY, width: endX - startX,
            height: bounds.height)
    }

    private func textRange(_ range: NSRange) -> NSTextRange {
        let start = contentStorage.location(contentStorage.documentRange.location, offsetBy: range.location)!
        let end = contentStorage.location(start, offsetBy: range.length)!
        return NSTextRange(location: start, end: end)!
    }
}

/// A pasted or dropped picture, not yet read: a file, PNG bytes, or TIFF bytes to turn into PNG. Reading and
/// converting can take a while for a large picture, so the app does it off the main thread (audit CP-10).
public enum PastedPicture: Sendable, Equatable {
    case file(URL)
    case bytes(Data)
    case tiff(Data)

    /// The bytes to store. Call it off the main thread.
    public nonisolated func data() throws -> Data {
        switch self {
        case .file(let url): return try Data(contentsOf: url)
        case .bytes(let data): return data
        case .tiff(let data):
            guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return png
        }
    }
}
