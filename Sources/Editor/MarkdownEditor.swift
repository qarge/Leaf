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
public final class MarkdownEditor: NSObject {
    /// The table the caret is in, as the app's table button and menu need it.
    public struct TableAtCaret: Equatable, Sendable {
        /// The row of the caret's cell: 0 for the header (and the delimiter row under it), then 1, 2… for the rows.
        public let row: Int
        /// The column of the caret's cell.
        public let column: Int
        /// How that column is lined up.
        public let alignment: TableAlignment
        /// Whether a command can apply there: no row above the header, and a table keeps a column.
        public let available: Set<TableAction>
    }

    /// `CGImage` is immutable, so a background task may hand one back.
    private struct LoadedImage: @unchecked Sendable {
        let image: CGImage
        let pixels: CGSize
    }

    /// The room around the text, in points.
    static let textInset = NSSize(width: 16, height: 28)
    /// How much of a faded line shows in focus mode.
    nonisolated static let focusDimming: CGFloat = 0.3
    /// The room kept above a heading jumped to, in points.
    private static let roomAboveHeading: CGFloat = 6
    /// How far around a checkbox a click still ticks it, in points.
    private static let checkboxReach: CGFloat = 3
    /// How far around the copy label a click still copies, in points.
    private static let copyLabelReach = CGSize(width: 6, height: 4)
    /// How long a code block's button says "Copied".
    private static let copiedLabelDuration = Duration.seconds(1.5)
    /// How long to wait before looking again whether an input method is done (`compositionEnds`).
    private static let compositionPause = Duration.milliseconds(200)
    /// The width a table or a picture is given while the text view has no container, in points.
    private static let widthWithoutContainer: CGFloat = 400
    /// The narrowest a picture can be dragged to, in points. A picture that asks for no width is fitted to no less
    /// either, however narrow the text.
    private static let smallestPicture: CGFloat = 40
    /// The widest a picture can be dragged to, in points.
    private static let widestPicture: CGFloat = 4_000
    /// The height a picture that asks for no width is kept to, in points: about what a sheet shows at once.
    private static let tallestFittedPicture: CGFloat = 520
    /// The longer side a picture is decoded to, in pixels: enough for a wide window on a Retina screen.
    private nonisolated static let largestDecodedSide = 2_000
    /// The largest picture file read, in bytes: larger files are not pictures anyone pastes into a note, and reading
    /// one would only stall and eat memory.
    nonisolated static let largestPicture = Attachments.largestPicture

    /// The scroll view to put in a window; it holds `textView`.
    public let scrollView: NSScrollView
    /// The text view, the first responder while the note is written.
    public let textView: MarkdownTextView
    /// The parsed text, kept up to date with every edit.
    public private(set) var document = MarkdownDocument("")
    private let storage: NSTextStorage
    private let contentStorage: NSTextContentStorage
    private let layoutManager: NSTextLayoutManager
    private let undo = UndoManager()

    /// Called after every change of the text made by the user (typing, paste, undo, checkbox clicks).
    public var onTextChange: (() -> Void)?
    /// Follows a ⌘-clicked link, a `leaf:` link or a `[[wiki link]]`, as `LinkPolicy` decided. The app shows files
    /// in Finder, asks before other schemes and opens notes; alone, the editor opens only web and mail links.
    public var onOpenLink: (LinkAction) -> Void = { action in
        if case .open(let url) = action { NSWorkspace.shared.open(url) }
    }
    /// A ⌘-clicked `#tag`: the app searches the gallery for it.
    public var onOpenTag: (String) -> Void = { _ in }
    /// Claims a place for a pasted or dropped picture and answers at once with the path to write in the note,
    /// relative to the notes folder. The app writes the picture in the background and calls `pictureSaved(at:)`
    /// when it is there (audit CP-10). Returning `nil` leaves the paste to the text view.
    public var onStorePicture: (_ picture: PastedPicture, _ preferredName: String, _ fileExtension: String) -> String? =
        { _, _, _ in nil }

    /// Fonts and sizes. Setting it restyles the text that is already loaded.
    public var style = EditorStyle() {
        didSet {
            styler = ParagraphStyler(style: style)
            tableWidths.removeAll()
            applyBaseStyle()
        }
    }
    private lazy var styler = ParagraphStyler(style: style)
    /// Shows the raw Markdown with no styling.
    public var showsMarkdownSource = false {
        didSet {
            guard showsMarkdownSource != oldValue else { return }
            invalidateDisplay(fullRange)
            placeTableButtonSoon()
        }
    }
    /// Focus mode: every line but the ones being written fades, so the sentence at hand stands out.
    public var isFocusModeOn = false {
        didSet { if isFocusModeOn != oldValue { invalidateDisplay(fullRange) } }
    }
    /// Typewriter mode: the line being written stays in the middle of the view, and the text moves under it.
    public var isTypewriterModeOn = false {
        didSet {
            guard isTypewriterModeOn != oldValue else { return }
            fitTypewriterInset()
            centerCaretLineSoon()
        }
    }
    /// The scroll to the caret's line that waits for the layout.
    private var centering: Task<Void, Never>?

    /// The note in the editor is encrypted, locked or not: a picture pasted into it is sealed (ADR-0020). The app sets
    /// it with the note; a note's own window never shows an encrypted note.
    public var holdsEncryptedNote = false
    /// The new text of `load()` is going in: it is no edit of the person's.
    private var isLoading = false
    /// Character ranges (whole lines) whose syntax is currently shown.
    private var revealed: [NSRange] = []
    /// What is redrawn once the edit under way is over.
    private var pendingInvalidation: NSRange?

    /// Every match of the current find query.
    private(set) var matches: [NSRange] = []
    /// The place in `matches` of the one shown.
    private var currentMatch: Int?
    private var pattern = FindMatches.Pattern("", isRegularExpression: false)

    /// Whether `:shortcode` suggestions show and complete shortcodes turn into emoji.
    public var completesShortcodes = true {
        didSet { if !completesShortcodes { dismissCompletion() } }
    }
    /// Note titles suggested inside `[[`; the app keeps them up to date.
    public var noteTitles: [String] = []
    /// Tags suggested after `#`, gathered from the notes by the app.
    public var knownTags: [String] = []
    /// What VoiceOver calls the suggestion list; set a localized string from the app.
    public var suggestionsLabel = "Suggestions" {
        didSet { completionPanel.listLabel = suggestionsLabel }
    }
    /// Whether the editor's own floating windows (the suggestion list) may be captured by screen recording and
    /// sharing; the app sets it together with the sheet's (audit SEC-5).
    public var sharingType: NSWindow.SharingType = .readOnly {
        didSet { completionPanel.sharingType = sharingType }
    }
    /// The list of suggestions, a window of its own over the text.
    private(set) lazy var completionPanel: CompletionPanel = {
        let panel = CompletionPanel()
        panel.onPick = { [weak self] suggestion in self?.accept(suggestion) }
        panel.sharingType = sharingType
        panel.listLabel = suggestionsLabel
        return panel
    }()
    /// The text being completed while suggestions are shown.
    private var completionRange: NSRange?

    /// The label of the copy button on code blocks; set a localized string from the app.
    public var copyLabel = "Copy"
    /// What the button says once its code is copied; set a localized string from the app.
    public var copiedLabel = "Copied"
    /// What VoiceOver offers as the action that copies the code block at the caret; set a localized string.
    public var copyCodeBlockLabel = "Copy Code Block"
    /// The pasteboard code blocks are copied to (tests use a private one).
    var pasteboard = NSPasteboard.general
    /// The start of the opening fence whose button shows `copiedLabel`.
    private var copiedFence: Int?
    /// Puts the button's own label back after a moment.
    private var copiedLabelReset: Task<Void, any Error>?

    /// Where relative picture paths point: the note's folder. Pictures are only shown once it is set.
    public var pictureFolder: URL? {
        didSet {
            pictures.removeAll()
            picturesBeingLoaded.removeAll()
            failedPictures.removeAll()
            invalidateDisplay(fullRange)
        }
    }
    /// The decoded pictures, by the source their links write.
    private var pictures: [String: Decorations.Picture] = [:]
    /// The pictures being read, each by its own read: only a read still named here keeps what it found. Another text,
    /// another folder or a picture saved since forgets the reads under way.
    private(set) var picturesBeingLoaded: [String: (id: UUID, read: Task<Void, Never>)] = [:]
    /// Sources that could not be read or decoded; tried again only when a note is loaded (audit CP-7).
    private(set) var failedPictures: Set<String> = []
    /// The picture under the pointer, by the start of its line: it shows its outline and the corner that resizes it.
    private var hoveredPicture: Int?
    /// The picture being resized, by the start of its line, and its width so far.
    private var resizedPicture: (key: Int, width: CGFloat)?
    /// Where the drag on a picture's corner started.
    private var resizeStart: (point: NSPoint, size: CGSize, line: Int)?

    /// Column widths of the table a line belongs to, measured once per table and kept until the text changes.
    private var tableWidths: [Int: [CGFloat]] = [:]
    /// The start of the table row an edit is about to leave blank; it goes once the edit is in.
    private var emptiedTableRow: Int?
    /// A button the app lays at the top right corner of the table the caret is in, for its menu; out of the text
    /// elsewhere, and while the Markdown source shows.
    public var tableButton: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            placeTableButtonSoon()
        }
    }
    /// The move of the table's button that waits for the layout.
    private var tableButtonPlacing: Task<Void, Never>?

    /// How far each table or picture wider than the text is scrolled sideways, by the first character of its block.
    private var sidewaysOffsets: [Int: CGFloat] = [:]
    /// The text's width the tables and pictures on screen were drawn for.
    private var drawnViewport: CGFloat = 0
    /// The tokens of the observers that follow the view's size, an undo and a redo. Only `init` and `deinit` touch
    /// them.
    private nonisolated(unsafe) var observers: [any NSObjectProtocol] = []

    public override init() {
        scrollView = MarkdownTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? MarkdownTextView, let storage = textView.textStorage,
            let contentStorage = textView.textContentStorage, let layoutManager = textView.textLayoutManager
        else { preconditionFailure("a new text view is a TextKit 2 MarkdownTextView") }
        self.textView = textView
        self.storage = storage
        self.contentStorage = contentStorage
        self.layoutManager = layoutManager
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
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: scrollView, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.viewResized() } })
        // With TextKit 2 an undo and a redo change the text without `textDidChange`.
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            observers.append(
                NotificationCenter.default.addObserver(
                    forName: name, object: undo, queue: .main
                ) { [weak self] _ in MainActor.assumeIsolated { self?.followChange() } })
        }
        textView.typingAttributes = style.baseAttributes
        textView.font = style.baseFont
        textView.delegate = self
        storage.delegate = self
        contentStorage.delegate = self
        layoutManager.delegate = self
        textView.editor = self
    }

    // Not `isolated`: built with Xcode 26, that one stops the program when the last reference goes off the main thread.
    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: Text

    /// The note's text, plain Markdown.
    public var text: String { storage.string }
    private var fullRange: NSRange { NSRange(location: 0, length: storage.length) }

    /// The headings of the text, for the outline.
    public var headings: [Heading] { document.headings }

    /// Ends what an input method is composing, its letters kept as an edit; it is told, so it does not go on with them.
    public func endComposition() {
        guard textView.hasMarkedText() else { return }
        textView.inputContext?.discardMarkedText()
        textView.unmarkText()
    }

    /// Returns once no input method is composing anything. One that gives its letters up tells nobody, so this looks
    /// again and again.
    public func compositionEnds() async {
        while textView.hasMarkedText() {
            // Cut short, the pause only looks sooner.
            try? await Task.sleep(for: Self.compositionPause)
        }
    }

    /// Replaces the whole text, clears undo and puts the caret at `selection` (default: the end).
    public func load(_ text: String, selection: NSRange? = nil) {
        // What was measured or clicked in the previous text means nothing in this one.
        tableWidths.removeAll()
        sidewaysOffsets.removeAll()
        hoveredPicture = nil
        resizedPicture = nil
        resizeStart = nil
        textView.dragAnchor = nil
        copiedFence = nil
        // Decoded pictures are large: keep only those this text still shows (audit CP-6).
        pictures = pictures.filter { text.contains($0.key) }
        picturesBeingLoaded.removeAll()
        failedPictures.removeAll()
        isLoading = true
        endComposition()  // or the input method goes on in the new text with the letters of the old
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
        // A rectangle the size of the viewport, starting at the line: scrolling the least to show all of it puts
        // the line at the top, and AppKit stops at the end of the text on its own.
        let top = rect.minY + textView.textContainerInset.height - Self.roomAboveHeading
        textView.scrollToVisible(NSRect(origin: NSPoint(x: 0, y: top), size: scrollView.contentView.bounds.size))
    }

    /// `range` limited to the text. Unlike `NSIntersectionRange`, keeps an empty range at the very end
    /// (which `NSIntersectionRange` turns into `{0, 0}`).
    private func clamped(_ range: NSRange) -> NSRange {
        let location = min(max(range.location, 0), storage.length)
        return NSRange(location: location, length: min(NSMaxRange(range), storage.length) - location)
    }

    /// A location kept inside the text.
    private func clamped(_ location: Int) -> Int { min(max(location, 0), storage.length) }

    /// Where a range recorded before an edit lies afterwards.
    private func shift(_ range: NSRange, by replaced: NSRange, delta: Int) -> NSRange {
        if range.location >= NSMaxRange(replaced) {
            return NSRange(location: range.location + delta, length: range.length)
        }
        if NSMaxRange(range) <= replaced.location { return range }
        return NSRange(location: min(range.location, replaced.location), length: max(0, range.length + delta))
    }

    // MARK: Look

    /// Re-applies the base font to the stored text and redraws everything.
    private func applyBaseStyle() {
        keepingPlace {
            textView.typingAttributes = style.baseAttributes
            textView.font = style.baseFont
            storage.setAttributes(style.baseAttributes, range: fullRange)
            invalidateDisplay(fullRange)
        }
    }

    /// Light turned dark or back: the colours a fragment draws are resolved when it is made, so all are made again.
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
            let first = document.lineIndex(containing: selection.location)
            return document.rangeWithBreaks(of: first...document.lineIndex(containing: NSMaxRange(selection)))
        }
    }

    private func isRevealed(_ line: MarkdownDocument.Line) -> Bool {
        // While loading, the selection still points into the previous text; the caret line is revealed afterwards.
        guard !isLoading else { return false }
        // A row laid out as a drag scrolls to it is drawn like the others.
        if textView.dragAnchor != nil { return showsSyntax(line) }
        return textView.selectedRanges.contains { value in
            let selection = clamped(value.rangeValue)
            return selection.location <= NSMaxRange(line.range) && NSMaxRange(selection) >= line.range.location
        }
    }

    /// Whether a line that is not empty is drawn with its syntax now: a drag selects lines that show it only once the
    /// button is up.
    private func showsSyntax(_ line: MarkdownDocument.Line) -> Bool {
        revealed.contains { NSLocationInRange(line.range.location, $0) }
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

    // MARK: Find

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
    public var isFindPatternBroken: Bool { pattern.isBroken }

    /// Replaces the match in view, then finds the matches again. `$1` works when the query is an expression.
    /// - Returns: whether something was replaced.
    @discardableResult
    public func replaceCurrentMatch(with replacement: String) -> Bool {
        guard let index = currentMatch, matches.indices.contains(index), NSMaxRange(matches[index]) <= storage.length
        else { return false }
        let edit = EditCommands.replace(
            matches[index], with: replacement, pattern: pattern, text: storage.mutableString)
        textView.breakUndoCoalescing()  // each replacement is its own undo step
        guard apply(edit) else { return false }
        textView.setSelectedRange(edit.selection)
        find(pattern.query, isRegularExpression: pattern.regularExpression != nil)
        return true
    }

    /// Replaces every match in one undoable edit.
    /// - Returns: how many were replaced.
    @discardableResult
    public func replaceAllMatches(with replacement: String) -> Int {
        let count = matches.count
        guard count > 0,
            let edit = EditCommands.replaceAll(with: replacement, pattern: pattern, text: storage.mutableString)
        else { return 0 }
        textView.breakUndoCoalescing()
        guard apply(edit) else { return 0 }
        textView.setSelectedRange(edit.selection)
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

    /// Forgets the query and its highlights; the selection stays.
    public func clearFind() {
        pattern = FindMatches.Pattern("", isRegularExpression: false)
        matches = []
        currentMatch = nil
        invalidateDisplay(fullRange)
    }

    /// Selects the current match, scrolls to it and draws the matches again.
    /// - Parameter redrawing: the ranges whose look changed; the whole text when the matches themselves changed.
    private func showCurrentMatch(redrawing: [NSRange]? = nil) {
        if let index = currentMatch, matches.indices.contains(index) {
            textView.setSelectedRange(matches[index])
            textView.scrollRangeToVisible(matches[index])
        }
        for range in redrawing ?? [fullRange] { invalidateDisplay(range) }
    }

    // MARK: Focus mode and matches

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

    // MARK: Typewriter mode

    /// Half a view of room above and below the text in typewriter mode, so the first and last lines can reach the
    /// middle too; the usual margin otherwise.
    private func fitTypewriterInset() {
        let height =
            isTypewriterModeOn
            ? max(Self.textInset.height, (scrollView.contentView.bounds.height / 2).rounded()) : Self.textInset.height
        guard textView.textContainerInset.height != height else { return }
        textView.textContainerInset = NSSize(width: Self.textInset.width, height: height)
    }

    /// Once the edit or the move that changed the selection is laid out; the newest one counts.
    private func centerCaretLineSoon() {
        guard isTypewriterModeOn else { return }
        centering?.cancel()
        centering = Task { [weak self] in if !Task.isCancelled { self?.centerCaretLine() } }
    }

    /// Scrolls so the caret's line sits in the middle of the view, as far as the text allows.
    func centerCaretLine() {
        guard isTypewriterModeOn, textView.window != nil else { return }
        let selection = clamped(textView.selectedRange())
        // A caret far from the view (⌘↓, a search hit) is on a line TextKit has not laid out yet.
        textView.scrollRangeToVisible(selection)
        guard let middle = caretLineMiddle(selection), let travel = DirectScrolling.travel(of: scrollView) else {
            return
        }
        let clip = scrollView.contentView
        let wanted = middle + textView.textContainerOrigin.y - clip.bounds.height / 2
        let y = min(max(wanted, travel.lowerBound), travel.upperBound)
        guard abs(y - clip.bounds.origin.y) > EditorLook.tolerance else { return }
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: Pictures

    /// The picture of an `![alt](source)` that stands on a line of its own, once it is loaded, as large as `requested`
    /// says or fitted to `width`. The file is read and decoded off the main thread, and the lines showing it are
    /// redrawn when it arrives.
    func picture(for source: String, width: CGFloat, requested: CGFloat? = nil) -> Decorations.Picture? {
        if let ready = pictures[source] { return fitted(ready, width: width, requested: requested) }
        guard picturesBeingLoaded[source] == nil, !failedPictures.contains(source),
            Self.pictureURL(for: source, in: pictureFolder) != nil
        else { return nil }
        let folder = pictureFolder
        let id = UUID()
        let read = Task { [weak self] in
            let loaded = await Self.load(source, in: folder, scale: NSScreen.main?.backingScaleFactor ?? 2)
            guard let self, picturesBeingLoaded[source]?.id == id else { return }
            picturesBeingLoaded[source] = nil
            guard let loaded else {
                failedPictures.insert(source)
                return
            }
            pictures[source] = Decorations.Picture(image: loaded.image, size: loaded.pixels)
            redrawLines(showing: source)
        }
        picturesBeingLoaded[source] = (id, read)
        return nil
    }

    /// As wide as the note asks, `![alt|300](file)`, in its own proportions, even wider than the text: it then
    /// scrolls sideways. Otherwise scaled to the text width, never enlarged, and never taller than the sheet is likely
    /// to be.
    private func fitted(_ picture: Decorations.Picture, width: CGFloat, requested: CGFloat?) -> Decorations.Picture {
        if let requested, picture.size.width > 0 {
            let height = (requested * picture.size.height / picture.size.width).rounded()
            return Decorations.Picture(image: picture.image, size: CGSize(width: requested.rounded(), height: height))
        }
        let available = max(Self.smallestPicture, width)
        var size = picture.size
        if size.width > available { size = CGSize(width: available, height: size.height * available / size.width) }
        let tallest = Self.tallestFittedPicture
        if size.height > tallest { size = CGSize(width: size.width * tallest / size.height, height: tallest) }
        return Decorations.Picture(
            image: picture.image, size: CGSize(width: size.width.rounded(), height: size.height.rounded()))
    }

    /// The file a picture's source names; the editor and the export find pictures by the same rule
    /// (`Attachments.pictureURL`).
    nonisolated static func pictureURL(for source: String, in folder: URL?) -> URL? {
        Attachments.pictureURL(for: source, in: folder)
    }

    /// Only a regular file of a sane size is read: a note can name `/dev/zero` or a pipe, whose read never ends
    /// (audit SEC-4). Looks at the file without reading it.
    nonisolated static func isReadablePicture(_ url: URL) -> Bool {
        // A file that cannot be looked at shows as missing.
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
            values.isRegularFile == true
        else { return false }
        return (values.fileSize ?? 0) <= largestPicture
    }

    /// The bytes and the file name (a sealed picture's own name) of the picture `source` names; nil when missing, not a
    /// regular file, over `largestPicture`, or sealed and not opened by the link's key. The one reader of the editor
    /// and the exports: a sealed picture is opened in memory, its plain bytes never reach the disk (ADR-0020).
    nonisolated static func pictureData(for source: String, in folder: URL?) -> (bytes: Data, name: String)? {
        guard let url = pictureURL(for: source, in: folder), isReadablePicture(url) else { return nil }
        let isSealed = url.pathExtension.lowercased() == SealedPicture.fileExtension
        let key = SealedPicture.parts(of: source).key
        // A sealed file its link holds no key for is not read: nothing could open it.
        guard !isSealed || key != nil,
            let file = try? Data(contentsOf: url, options: .mappedIfSafe)  // unreadable: shown as missing
        else { return nil }
        guard isSealed, let key else { return (file, url.lastPathComponent) }
        guard let opened = try? SealedPicture.open(file, with: key) else { return nil }  // another key, or changed
        return (opened.bytes, opened.name)
    }

    /// Reads and decodes a picture, off the main thread.
    @concurrent private nonisolated static func load(
        _ pictureSource: String, in folder: URL?, scale: CGFloat
    ) async -> LoadedImage? {
        guard let data = pictureData(for: pictureSource, in: folder)?.bytes,
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: largestDecodedSide,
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
                pictureSource(inLineAt: index) == source
            else { continue }
            let line = document.line(at: index)
            invalidateDisplay(line.rangeWithBreak)
        }
        flushInvalidation()
    }

    /// The file of a picture that stands alone on a line, with nothing else but spaces around it.
    func pictureSource(inLineAt index: Int) -> String? { picture(inLineAt: index)?.source }

    /// The file and the width written for a picture that stands alone on a line.
    private func picture(inLineAt index: Int) -> (source: String, width: Int?)? {
        let line = document.line(at: index)
        guard case .paragraph = line.info.block, line.info.listItem == nil else { return nil }
        let spans = document.spans(inLineAt: index)
        guard let picture = spans.first(where: \.kind.isImage),
            case .image(let source, let width) = picture.kind
        else { return nil }
        // Everything outside the picture's markup has to be blank for the picture to take the line.
        let markup = spans.filter { $0.kind == .syntax || $0.range == picture.range }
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
    private func shownPicture(inLineAt index: Int) -> Decorations.Picture? {
        guard let found = picture(inLineAt: index) else { return nil }
        let key = document.line(at: index).range.location
        let requested = resizedPicture?.key == key ? resizedPicture?.width : found.width.map { CGFloat($0) }
        return picture(for: found.source, width: viewportWidth, requested: requested)
    }

    /// Saves a picture from the pasteboard next to the notes and writes its Markdown. Answers `false` when there
    /// is no picture on it, so the text view pastes as usual.
    func insertPicture(from pasteboard: NSPasteboard) -> Bool {
        guard textView.isEditable, let found = Self.picture(on: pasteboard),
            let path = onStorePicture(found.picture, found.name, found.fileExtension)
        else { return false }
        return run {
            EditCommands.insertPicture(named: found.name, at: Self.markdownPath(path), selection: $1)
        }
    }

    /// Pastes `pasteboard` at the caret as ⌘V would: text, or a picture saved next to the notes.
    public func paste(from pasteboard: NSPasteboard) {
        guard textView.isEditable else { return }
        _ = textView.readSelection(from: pasteboard)
    }

    /// A relative path as it is written in the note: percent-encoded, parentheses included (audit ED-14).
    private static func markdownPath(_ path: String) -> String {
        Attachments.linkPath(path)
    }

    /// The picture at `relativePath` has been written: a load that found the file still empty is forgotten, and the
    /// lines showing it draw it now.
    public func pictureSaved(at relativePath: String) {
        let source = Self.markdownPath(relativePath)
        picturesBeingLoaded[source] = nil  // a read under way may have found the file still empty
        failedPictures.remove(source)
        pictures[source] = nil
        redrawLines(showing: source)
    }

    /// A picture's file on the pasteboard, or raw image data (a screenshot, a copied picture). Nothing is read from a
    /// file or converted here: that is the picture's own work, done off the main thread.
    static func picture(on pasteboard: NSPasteboard) -> (picture: PastedPicture, name: String, fileExtension: String)? {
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

    // MARK: Resizing pictures

    /// Where the picture of a line is drawn in the text view, and how far it shows: a picture wider than the text is
    /// cut at its edge. As laid out: right after an edit above it, until the viewport is laid out again, this is where
    /// it was. The hit tests find the line with `characterIndexForInsertion(at:)` first, which lays the viewport out;
    /// laying it out here as well (`containerRect(of:)`) would cost a pass on every pointer move.
    func pictureFrames(inLineAt index: Int) -> (picture: CGRect, visible: CGRect)? {
        guard picture(inLineAt: index) != nil,
            let start = textLocation(at: document.line(at: index).range.location),
            let fragment = layoutManager.textLayoutFragment(for: start) as? DecoratedLayoutFragment,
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
        let index = document.lineIndex(containing: clamped(textView.characterIndexForInsertion(at: point)))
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
            let line = document.line(containing: key)
            invalidateDisplay(line.rangeWithBreak)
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
        invalidateDisplay(line.rangeWithBreak)
    }

    /// The drag ends: the width goes into the note, `![alt|300](file)`, as one undoable edit.
    func endPictureResize() {
        guard let start = resizeStart else { return }
        resizeStart = nil
        guard let resized = resizedPicture else { return }
        _ = run(scrolls: false) {
            EditCommands.pictureWidth(
                Int(resized.width), inLineAt: start.line, text: $0, document: document, selection: $1)
        }
        resizedPicture = nil
        let line = document.line(at: start.line)
        invalidateDisplay(line.rangeWithBreak)
    }

    // MARK: Tables

    /// The characters of the whole table a line belongs to, when it is part of one.
    private func tableRange(inLineAt index: Int) -> NSRange? {
        document.tableLines(around: index).map(document.rangeWithBreaks)
    }

    /// The widths the cells of this row are laid out in, or nothing when the line is not part of a table.
    func tableColumns(inLineAt index: Int) -> [CGFloat] {
        guard case .table(let info) = document.line(at: index).info.block else { return [] }
        if let cached = tableWidths[index] { return cached }  // every row is cached, so no walk up (audit CP-9)
        guard let rows = document.tableLines(around: index) else { return [] }
        let text = storage.mutableString
        let bold = style.face(size: style.fontSize, bold: true)
        var widths = [CGFloat](repeating: 0, count: info.alignments.count)
        for row in rows {
            let line = document.line(at: row)
            guard case .table(let rowInfo) = line.info.block else { continue }
            let font = rowInfo.row == .header ? bold : style.baseFont
            let lineText = text.substring(with: line.range) as NSString
            let spans = document.spans(inLineAt: row)
            for (column, cell) in rowInfo.cells.enumerated() where column < widths.count {
                let cellText = ParagraphStyler.visibleText(of: cell, in: lineText, spans: spans)
                widths[column] = max(widths[column], (cellText as NSString).size(withAttributes: [.font: font]).width)
            }
        }
        let padded = widths.map { ($0 + 2 * style.tableCellInset).rounded(.up) }
        for row in rows { tableWidths[row] = padded }
        return padded
    }

    /// Whether the line is the last one of its table, which leaves room under it.
    private func isLastTableLine(_ index: Int) -> Bool {
        document.line(at: index).info.isTable && !document.tableContinues(after: index)
    }

    /// Runs in the same key press as the edit that emptied the row, so one Undo puts both back.
    private func removeEmptiedTableRow() {
        guard let start = emptiedTableRow else { return }
        emptiedTableRow = nil
        guard
            let edit = EditCommands.removeEmptiedTableRow(at: start, text: storage.mutableString, document: document),
            apply(edit)
        else { return }
        textView.setSelectedRange(edit.selection)
    }

    /// Where a click on a table row drawn in its grid puts the caret: into the cell under the pointer, found by the
    /// column's edges. The grid lines cells up by kerning the hidden pipe before each one, so that one character's
    /// advance spans most of a column, and the nearest character to a point in an empty or short cell lay across a
    /// pipe, in the cell beside it (the owner's report, 2026-10-06). Inside the cell, the nearest character within
    /// its text; an empty cell takes the caret between its pipes, after the first space. Nil off such a row.
    func tableCaret(at point: NSPoint) -> Int? {
        guard !showsMarkdownSource, storage.length > 0 else { return nil }
        let line = document.line(containing: clamped(textView.characterIndexForInsertion(at: point)))
        guard case .table(let info) = line.info.block, info.row != .delimiter, !showsSyntax(line) else { return nil }
        let columns = tableColumns(inLineAt: line.index)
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

    // MARK: The table at the caret

    /// The table the caret is in, or nil outside one.
    public var tableAtCaret: TableAtCaret? {
        guard storage.length > 0, textView.selectedRanges.count == 1 else { return nil }
        let selection = clamped(textView.selectedRange())
        let index = document.lineIndex(containing: selection.location)
        guard case .table(let info) = document.line(at: index).info.block,
            let table = document.tableLines(around: index),
            let column = EditCommands.tableColumnQuery(
                text: storage.mutableString, document: document, selection: selection)
        else { return nil }
        let available = Set(
            TableAction.all.filter {
                EditCommands.table($0, text: storage.mutableString, document: document, selection: selection) != nil
            })
        let row = info.row == .body ? index - table.lowerBound - 1 : 0
        return TableAtCaret(row: row, column: column, alignment: info.alignments[column], available: available)
    }

    /// Changes the table at the caret, as one undoable edit.
    public func perform(_ action: TableAction) {
        _ = run { EditCommands.table(action, text: $0, document: document, selection: $1) }
    }

    /// Once the edit or the move is laid out; the newest one counts.
    private func placeTableButtonSoon() {
        guard tableButton != nil else { return }
        tableButtonPlacing?.cancel()
        tableButtonPlacing = Task { [weak self] in if !Task.isCancelled { self?.placeTableButton() } }
    }

    private func placeTableButton() {
        guard let button = tableButton else { return }
        let selection = clamped(textView.selectedRange())
        guard textView.isEditable, !showsMarkdownSource, storage.length > 0, textView.selectedRanges.count == 1,
            let table = tableRange(inLineAt: document.lineIndex(containing: selection.location)),
            let top = containerRect(of: NSRange(location: table.location, length: 0))
        else { return button.removeFromSuperview() }
        let header = document.line(containing: table.location)
        let width = tableColumns(inLineAt: header.index).reduce(0, +)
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

    // MARK: Tasks and reminders

    /// Ticks or unticks the checkbox of a task line as an undoable edit.
    func toggleTask(inLineAt index: Int) {
        guard
            let edit = EditCommands.toggleTask(
                inLineAt: index, document: document, selection: textView.selectedRange())
        else { return }
        _ = apply(edit)
    }

    /// Remind Me on the checklist item at the caret: a preset's time, or no reminder (nil).
    public func remind(_ preset: ReminderPreset?) {
        let time = preset?.time(from: Date())
        guard preset == nil || time != nil else { return }
        _ = run { EditCommands.remind(time, text: $0, document: document, selection: $1) }
    }

    /// For Remind Me: whether the unticked checklist item at the caret has a reminder; nil outside such an item.
    var hasReminderAtCaret: Bool? {
        guard storage.length > 0, textView.selectedRanges.count == 1 else { return nil }
        let spans = document.spans(inLineAt: document.lineIndex(containing: clamped(textView.selectedRange()).location))
        guard spans.contains(where: \.kind.isUntickedTask) else { return nil }
        return spans.contains(where: \.kind.isReminder)
    }

    // MARK: Wide blocks and the width of the view

    /// The room the text leaves for a table or a picture: the container less its line padding.
    private var viewportWidth: CGFloat {
        guard let container = textView.textContainer else { return Self.widthWithoutContainer }
        return container.size.width - container.lineFragmentPadding * 2
    }

    private func sideways(key: Int, contentWidth: CGFloat, showsBar: Bool) -> Decorations.Sideways? {
        let viewport = viewportWidth
        guard contentWidth > viewport + EditorLook.tolerance else { return nil }
        let offset = min(max(0, sidewaysOffsets[key] ?? 0), contentWidth - viewport)
        return .init(offset: offset, contentWidth: contentWidth, viewport: viewport, showsBar: showsBar)
    }

    /// What a line shows that can be wider than the text, a table off the caret or a picture: the key its offset is
    /// kept under, and its width.
    private func sidewaysExtent(inLineAt index: Int) -> (key: Int, width: CGFloat)? {
        let line = document.line(at: index)
        if case .table = line.info.block {
            guard !isRevealed(line), let table = tableRange(inLineAt: index) else { return nil }
            return (table.location, tableColumns(inLineAt: index).reduce(0, +))
        }
        guard let picture = shownPicture(inLineAt: index) else { return nil }
        return (line.range.location, picture.size.width)
    }

    /// The table or the picture wider than the text under a point of the text view, by its key; nil where nothing
    /// can move sideways.
    func sidewaysBlock(at point: NSPoint) -> Int? {
        guard !showsMarkdownSource, storage.length > 0 else { return nil }
        let index = textView.characterIndexForInsertion(at: point)
        let line = document.lineIndex(containing: clamped(index))
        guard let block = sidewaysExtent(inLineAt: line), block.width > viewportWidth + EditorLook.tolerance else {
            return nil
        }
        return block.key
    }

    /// Moves a block sideways by a gesture's delta: a positive one shows more of its left.
    func scrollSideways(block key: Int, by delta: CGFloat) {
        guard key <= storage.length else { return }
        let index = document.lineIndex(containing: key)
        guard let extent = sidewaysExtent(inLineAt: index), extent.key == key else { return }
        let old = sidewaysOffsets[key] ?? 0
        let new = min(max(0, old - delta), max(0, extent.width - viewportWidth))
        guard new != old else { return }
        sidewaysOffsets[key] = new
        let line = document.line(at: index)
        invalidateDisplay(tableRange(inLineAt: index) ?? line.rangeWithBreak)
        placeTableButtonSoon()
    }

    /// How far the table under a point is scrolled sideways, so a click there lands on the text it shows.
    func sidewaysShift(at point: NSPoint) -> CGFloat {
        guard !showsMarkdownSource, storage.length > 0 else { return 0 }
        let line = document.line(containing: clamped(textView.characterIndexForInsertion(at: point)))
        guard case .table = line.info.block, !showsSyntax(line), let table = tableRange(inLineAt: line.index)
        else { return 0 }
        return sideways(
            key: table.location, contentWidth: tableColumns(inLineAt: line.index).reduce(0, +), showsBar: false)?
            .offset ?? 0
    }

    /// Tables and pictures are drawn for the text's width: after a resize, they are drawn again.
    private func redrawWideBlocks() {
        let text = storage.mutableString
        for index in 0..<document.lineCount {
            let line = document.line(at: index)
            guard line.info.isTable || text.range(of: "![", options: .literal, range: line.range).location != NSNotFound
            else { continue }
            invalidateDisplay(line.rangeWithBreak)
        }
    }

    private func viewResized() {
        if viewportWidth != drawnViewport {
            drawnViewport = viewportWidth
            redrawWideBlocks()
        }
        placeTableButtonSoon()
        guard isTypewriterModeOn else { return }
        fitTypewriterInset()
        centerCaretLineSoon()
    }

    // MARK: Commands

    /// What Esc does when the editor itself has nothing to close.
    public var onCancel: (() -> Void)? {
        get { textView.onCancel }
        set { textView.onCancel = newValue }
    }

    /// Return, or ⇧Return (`splitsTable`), which in a table puts an empty line under the row instead of going down.
    func handleNewline(splitsTable: Bool = false) -> Bool {
        (splitsTable && run { EditCommands.tableSplit(text: $0, document: document, selection: $1) })
            || run { EditCommands.tableRow(text: $0, document: document, selection: $1) }
            || run { EditCommands.newline(text: $0, document: document, selection: $1) }
    }

    /// ⌘⌫. Answers whether it changed the text.
    func handleDeleteToLineStart() -> Bool {
        run { EditCommands.deleteToLineStart(document: document, selection: $1) }
    }

    /// Tab, or ⇧Tab with `outdents`: to the next cell in a table, a list item in or out elsewhere. Answers whether the
    /// key was the editor's, also when nothing changed (⇧Tab on an item that is out already); if not, it is AppKit's.
    func handleTab(outdents: Bool) -> Bool {
        run { EditCommands.tableTab(text: $0, document: document, selection: $1, outdents: outdents) }
            || run { EditCommands.indent(text: $0, document: document, selection: $1, outdents: outdents) }
    }

    /// Format → Table: a small table where the caret is.
    func insertTable() {
        _ = run { EditCommands.insertTable(text: $0, selection: $1) }
    }

    /// Puts `marker` around the selection, or takes it away.
    func toggleWrap(_ marker: String) {
        _ = run { EditCommands.toggleWrap(marker, text: $0, document: document, selection: $1) }
    }

    /// Makes the selection a Markdown link.
    func insertLink() {
        _ = run { EditCommands.insertLink(text: $0, selection: $1) }
    }

    /// Applies a command as one undoable edit. Returns `false` when the command does not apply here, so the text
    /// view falls back to its default behaviour (also while an input method is composing text).
    private func run(scrolls: Bool = true, _ command: (NSString, NSRange) -> TextEdit?) -> Bool {
        guard textView.isEditable, !textView.hasMarkedText(), textView.selectedRanges.count == 1,
            let edit = command(storage.mutableString, clamped(textView.selectedRange()))
        else { return false }
        if storage.mutableString.substring(with: edit.range) != edit.replacement {
            textView.breakUndoCoalescing()
            guard apply(edit) else { return true }
            textView.breakUndoCoalescing()
        }
        textView.setSelectedRange(edit.selection)
        if scrolls { textView.scrollRangeToVisible(edit.selection) }
        return true
    }

    /// Makes an edit through the text view, so Undo takes it back; the selection is the caller's to set. Answers
    /// `false` when the text view refuses it.
    private func apply(_ edit: TextEdit) -> Bool {
        guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return false }
        storage.replaceCharacters(
            in: edit.range, with: NSAttributedString(string: edit.replacement, attributes: style.baseAttributes))
        textView.didChangeText()
        return true
    }

    // MARK: Clicks

    /// ⌘-click opens a link; a click on a drawn checkbox toggles it.
    func handleClick(at point: NSPoint, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard !showsMarkdownSource, storage.length > 0 else { return false }
        let index = textView.characterIndexForInsertion(at: point)
        let line = document.line(containing: clamped(index))
        let spans = document.spans(inLineAt: line.index)
        let offset = index - line.range.location

        if modifiers.contains(.command) {
            if let action = link(in: spans, near: offset) {
                onOpenLink(action)
                return true
            }
            switch kind(in: spans, near: offset) {
            case .wikiLink(let name):
                onOpenLink(.openNote(name))
                return true
            case .tag(let name):
                onOpenTag(name)
                return true
            default:
                break
            }
        }
        if case .fence(_, isOpening: true) = line.info.block, copyButtonContains(point, openingFenceAt: line.index) {
            copyCodeBlock(openingFenceAt: line.index)
            return true
        }
        guard !isRevealed(line), let box = spans.first(where: \.kind.isTaskMarker) else { return false }
        let boxRange = NSRange(location: line.range.location + box.range.location, length: box.range.length)
        let origin = textView.textContainerOrigin
        let isHit =
            containerRect(of: boxRange).map {
                $0.offsetBy(dx: origin.x, dy: origin.y)
                    .insetBy(dx: -Self.checkboxReach, dy: -Self.checkboxReach).contains(point)
            } ?? false
        guard isHit else { return false }
        toggleTask(inLineAt: line.index)
        return true
    }

    /// The kind of the wiki link or the tag at an offset in the line, if there is one. A click lands between two
    /// characters, so both sides count.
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

    /// What following the link or the bare URL at an offset in the line does; nil when there is none to follow. A
    /// click lands between two characters, so both sides count.
    func link(in spans: [Span], near offset: Int) -> LinkAction? {
        for span in spans {
            guard NSLocationInRange(offset, span.range) || (offset > 0 && NSLocationInRange(offset - 1, span.range))
            else {
                continue
            }
            switch span.kind {
            case .link(let destination):
                if let action = LinkPolicy.action(for: LinkScheme.unescaped(destination)) { return action }
            case .url(let destination):
                if let action = LinkPolicy.action(for: destination) { return action }
            default:
                continue
            }
        }
        return nil
    }

    // MARK: Suggestions

    /// Suggestions currently offered (empty when none are shown).
    var suggestions: [Suggestion] { completionRange == nil ? [] : completionPanel.entries }

    /// Hides the suggestions, for example when the sheet hides.
    public func dismissCompletion() {
        guard completionRange != nil else { return }
        completionRange = nil
        completionPanel.hide()
    }

    /// Offers suggestions for what was just typed. Only typing does: a caret that comes into a name by a click, an
    /// arrow or an undo leaves the arrows and Return to the text.
    func suggestCompletion() {
        if completionRange == nil { updateCompletion() }
    }

    /// Shows the suggestions for what is being typed; those shown already stay for the same name only.
    private func updateCompletion() {
        let selection = textView.selectedRange()
        guard textView.isEditable, !showsMarkdownSource, !textView.hasMarkedText(),
            textView.selectedRanges.count == 1, selection.length == 0, let window = textView.window,
            let found = completionQuery(at: clamped(selection).location), !found.suggestions.isEmpty,
            found.range.location == completionRange?.location ?? found.range.location,
            let anchor = screenRect(of: found.range)
        else { return dismissCompletion() }
        completionRange = found.range
        completionPanel.show(found.suggestions, near: anchor, parent: window)
    }

    /// What the caret is in the middle of typing: a `:shortcode`, a `[[note name` or a `#tag`.
    private func completionQuery(at caret: Int) -> (range: NSRange, suggestions: [Suggestion])? {
        let text = storage.mutableString
        if completesShortcodes, let found = EditCommands.shortcodeQuery(text: text, document: document, caret: caret) {
            let entries = EmojiShortcodes.suggestions(for: found.query)
            return (
                found.range, entries.map { Suggestion(label: "\($0.emoji)  :\($0.shortcode):", replacement: $0.emoji) }
            )
        }
        if let found = EditCommands.wikiLinkQuery(text: text, document: document, caret: caret) {
            let titles = Self.names(matching: found.query, in: noteTitles)
            return (found.range, titles.map { Suggestion(label: $0, replacement: "[[\($0)]]") })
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
                found.range,
                names.filter { $0 != found.query }.map { Suggestion(label: "#\($0)", replacement: "#\($0)") }
            )
        }
        return nil
    }

    /// Names that start with the query first, then names that contain it; ignoring case and without repeats.
    private static func names(matching query: String, in names: [String]) -> [String] {
        var seen: Set<String> = []
        return Suggestion.ranked(
            names.compactMap { name in
                guard seen.insert(name.lowercased()).inserted,
                    let found = name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive])
                else { return nil }
                return (name, found.lowerBound == name.startIndex ? .starts : .contains)
            })
    }

    /// Where `range` is on screen.
    private func screenRect(of range: NSRange) -> NSRect? {
        guard let bounds = containerRect(of: range), let window = textView.window else { return nil }
        let origin = textView.textContainerOrigin
        return window.convertToScreen(textView.convert(bounds.offsetBy(dx: origin.x, dy: origin.y), to: nil))
    }

    /// The arrows, Return, Tab and Esc while suggestions show. Answers whether the key was theirs.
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
        _ = run { text, _ in
            EditCommands.completing(
                EditCommands.wholeName(from: range, text: text, document: document), with: suggestion.replacement)
        }
    }

    /// Turns the shortcode a typed colon just closed into its emoji.
    func replaceCompletedShortcode() {
        guard completesShortcodes else { return }
        _ = run { EditCommands.completedShortcode(text: $0, document: document, caret: $1.location) }
    }

    // MARK: Code blocks

    /// The code between an opening fence and its closing fence (or the end of the text), without quote markers.
    func codeBlockText(openingFenceAt index: Int) -> String {
        var lines: [String] = []
        var next = index + 1
        while next < document.lineCount, case .code = document.line(at: next).info.block {
            let line = document.line(at: next)
            let code = document.spans(inLineAt: next).first(where: \.kind.isCodeBlock)
            let range = code.map { NSRange(location: line.range.location + $0.range.location, length: $0.range.length) }
            lines.append(storage.mutableString.substring(with: range ?? line.range))
            next += 1
        }
        return lines.joined(separator: "\n")
    }

    /// What the button of the code block that opens at this line says now.
    func currentCopyLabel(inLineAt index: Int) -> String {
        copiedFence == document.line(at: index).range.location ? copiedLabel : copyLabel
    }

    /// The opening fence of the code block the caret is in, its fences included; nil outside one. The copy button
    /// is drawn inside the text, so this is how the keyboard and VoiceOver reach it (audit A11Y-5).
    var codeBlockAtCaret: Int? {
        guard document.lineCount > 0 else { return nil }
        var index = document.lineIndex(containing: clamped(textView.selectedRange().location))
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
    func copyCodeBlockAtCaret() -> Bool {
        guard let fence = codeBlockAtCaret else { return false }
        copyCodeBlock(openingFenceAt: fence)
        return true
    }

    /// Copies a code block and shows "Copied" on its button for a moment.
    func copyCodeBlock(openingFenceAt index: Int) {
        pasteboard.markAsCopiedHere(declaring: [.string], isConcealed: holdsEncryptedNote)
        pasteboard.setString(codeBlockText(openingFenceAt: index), forType: .string)
        let previous = copiedFence
        let fence = document.line(at: index).range.location
        copiedFence = fence
        for start in [previous, fence].compactMap(\.self) { invalidateDisplay(NSRange(location: start, length: 1)) }
        copiedLabelReset?.cancel()
        copiedLabelReset = Task { [weak self] in
            try await Task.sleep(for: Self.copiedLabelDuration)
            // An edit or another note since then has forgotten the copy already.
            guard let self, copiedFence == fence else { return }
            copiedFence = nil
            invalidateDisplay(NSRange(location: fence, length: 1))
        }
    }

    /// Reads the fence's frame as laid out: `handleClick` found the line with `characterIndexForInsertion(at:)`, which
    /// lays the viewport out (see `pictureFrames`).
    private func copyButtonContains(_ point: NSPoint, openingFenceAt index: Int) -> Bool {
        guard let start = textLocation(at: document.line(at: index).range.location),
            let fragment = layoutManager.textLayoutFragment(for: start),
            let first = fragment.textLineFragments.first
        else { return false }
        let frame = fragment.layoutFragmentFrame
        let label = currentCopyLabel(inLineAt: index)
        let local = DecoratedLayoutFragment.copyLabelFrame(
            label, line: first.typographicBounds,
            containerWidth: layoutManager.textContainer?.size.width ?? frame.width, fragmentMinX: frame.minX)
        let origin = textView.textContainerOrigin
        return local.offsetBy(dx: frame.minX + origin.x, dy: frame.minY + origin.y)
            .insetBy(dx: -Self.copyLabelReach.width, dy: -Self.copyLabelReach.height).contains(point)
    }

    // MARK: Where the text is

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

    /// The rectangle of a range on one visual line, in text container coordinates, from its layout fragment.
    /// Lays out the viewport first: right after an edit, and for ranges laid out alone with `ensureLayout(for:)`,
    /// a fragment can report its position as if it were the first one in the container.
    func containerRect(of range: NSRange) -> CGRect? {
        textView.layoutSubtreeIfNeeded()
        layoutManager.textViewportLayoutController.layoutViewport()
        guard let start = textLocation(at: range.location), let fragment = layoutManager.textLayoutFragment(for: start)
        else { return nil }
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

    /// A character's place as TextKit names it; nil outside the text.
    private func textLocation(at offset: Int) -> (any NSTextLocation)? {
        contentStorage.location(contentStorage.documentRange.location, offsetBy: offset)
    }
}

// MARK: NSTextViewDelegate

extension MarkdownEditor: NSTextViewDelegate {
    /// Notes a table row the change is about to empty, which goes once the text has changed. An undo or a redo gives
    /// back the text as it was, blank rows too.
    public func textView(
        _ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?
    ) -> Bool {
        emptiedTableRow = nil
        guard let text, !isLoading, !undo.isUndoing, !undo.isRedoing, !textView.hasMarkedText(),
            NSMaxRange(range) <= storage.length
        else { return true }
        emptiedTableRow = EditCommands.emptiedTableRowQuery(
            byReplacing: range, with: text, text: storage.mutableString, document: document)
        return true
    }

    /// Follows an edit. An undo or a redo is followed once it is over (`observers`), whether AppKit calls this or not;
    /// the end of a composition as a note loads is no edit.
    public func textDidChange(_ notification: Notification) {
        guard !isLoading, !undo.isUndoing, !undo.isRedoing else { return }
        followChange()
    }

    /// The styling, the app's callback, the suggestions and the table's button follow the text.
    private func followChange() {
        removeEmptiedTableRow()
        flushInvalidation()
        onTextChange?()
        if completionRange != nil { updateCompletion() }
        placeTableButtonSoon()
    }

    /// Follows the caret: the line under it shows its Markdown.
    public func textViewDidChangeSelection(_ notification: Notification) {
        flushInvalidation()
        updateRevealedLines()
        if completionRange != nil { updateCompletion() }
        centerCaretLineSoon()
        placeTableButtonSoon()
    }

    /// The editor's own undo, emptied when a note loads. None while the note is not editable: AppKit undoes there too.
    public func undoManager(for view: NSTextView) -> UndoManager? { view.isEditable ? undo : nil }
}

// MARK: NSTextStorageDelegate

extension MarkdownEditor: NSTextStorageDelegate {
    /// Keeps the parsed document and what is measured from it in step with every change of characters.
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
        var affected = document.rangeWithBreaks(of: changedLines.lowerBound...changedLines.upperBound - 1)
        // Widening one cell re-aligns the whole table, so every row of it is redrawn, not just the edited line.
        for index in [changedLines.lowerBound, changedLines.upperBound - 1] {
            if let table = tableRange(inLineAt: index) { affected = NSUnionRange(affected, table) }
        }
        if let copied {  // its button said "Copied"; the edit forgot the copy, so it says Copy again
            let fence = shift(NSRange(location: copied, length: 0), by: replaced, delta: delta).location
            let line = document.line(containing: clamped(fence))
            affected = NSUnionRange(affected, line.range)
        }
        pendingInvalidation =
            pendingInvalidation.map { NSUnionRange(shift($0, by: replaced, delta: delta), affected) }
            ?? affected
        revealed = revealed.map { shift($0, by: replaced, delta: delta) }
    }
}

// MARK: NSTextContentStorageDelegate

extension MarkdownEditor: NSTextContentStorageDelegate {
    /// The paragraph as it is shown, its Markdown hidden off the caret line; the stored text stays plain.
    public func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange)
        -> NSTextParagraph?
    {
        guard !showsMarkdownSource, document.length == storage.length, NSMaxRange(range) <= storage.length else {
            return nil
        }
        let line = document.line(containing: range.location)
        guard line.range.location == range.location else { return nil }
        let paragraph = storage.mutableString.substring(with: range)
        let styled = styler.attributedParagraph(
            paragraph, line: line, spans: document.spans(inLineAt: line.index), isRevealed: isRevealed(line),
            tableColumns: tableColumns(inLineAt: line.index), isLastTableRow: isLastTableLine(line.index),
            showsPicture: !isRevealed(line) && pictureSource(inLineAt: line.index).flatMap { pictures[$0] } != nil,
            pictureRoom: shownPicture(inLineAt: line.index).map {
                DecoratedLayoutFragment.room(for: $0, in: viewportWidth)
            }
                ?? 0)
        highlightMatches(in: styled, paragraph: range)
        if isFocusModeOn, !isRevealed(line) { Self.dim(styled) }
        return NSTextParagraph(attributedString: styled)
    }
}

// MARK: NSTextLayoutManagerDelegate

extension MarkdownEditor: NSTextLayoutManagerDelegate {
    /// The fragment that draws what a line shows beside its text: a table's grid, a picture, bars and boxes.
    public func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let range = textElement.elementRange
        guard !showsMarkdownSource, let range, document.length == storage.length else {
            return NSTextLayoutFragment(textElement: textElement, range: range)
        }
        let start = contentStorage.offset(from: contentStorage.documentRange.location, to: range.location)
        let line = document.line(containing: start)
        var decorations = styler.decorations(
            line: line, spans: document.spans(inLineAt: line.index), isRevealed: isRevealed(line),
            appearance: textView.effectiveAppearance,
            copyLabel: currentCopyLabel(inLineAt: line.index))
        decorations.isDimmed = isFocusModeOn && !isRevealed(line)
        if case .table(let info) = line.info.block, info.row != .delimiter, !isRevealed(line),
            let table = tableRange(inLineAt: line.index), case let columns = tableColumns(inLineAt: line.index),
            !columns.isEmpty
        {
            // The delimiter row is drawn as a row of its own only while it shows its Markdown.
            let next = document.tableRow(from: line.index, countsDelimiter: isRevealed)
            decorations.table = styler.tableGrid(
                columns: columns, isHeader: info.row == .header, isLast: next == nil,
                closesBottom: next.map { isRevealed(document.line(at: $0)) } ?? true,
                appearance: textView.effectiveAppearance)
            decorations.sideways = sideways(
                key: table.location, contentWidth: columns.reduce(0, +), showsBar: next == nil)
        } else if let picture = shownPicture(inLineAt: line.index) {
            decorations.picture = picture
            decorations.sideways = sideways(key: line.range.location, contentWidth: picture.size.width, showsBar: true)
            decorations.isPictureHovered = hoveredPicture == line.range.location
        }
        guard !decorations.isEmpty else { return NSTextLayoutFragment(textElement: textElement, range: range) }
        return DecoratedLayoutFragment(
            textElement: textElement, range: range, decorations: decorations, quoteIndent: style.quoteIndent)
    }
}
