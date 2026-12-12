#if os(macOS)
import AppKit
import SwiftUI

/// The macOS lyrics editor: a non-scrolling TextKit 2 NSTextView sized to its
/// text inside the editor's SwiftUI ScrollView, as the UITextView is on iOS.
/// Plain text only (`isRichText = false`), so copy and cut put only the
/// lyric text on the pasteboard. Colours, span motion and the syllable
/// underline come from `LyricsTextAttributes.swift`, shared with iOS.
final class LyricsNSTextView: NSTextView {
    /// Set when this view replaces a focused one (the writing column is
    /// re-created per song open); it takes the focus as soon as it is on screen.
    var resumesEditingOnAttach = false
    var onFocusChange: ((Bool) -> Void)?
    /// A new width rewraps the lines, so drawn highlight rects and underlines go stale.
    var onWidthChange: (() -> Void)?
    private(set) var isUpdatingMarkedText = false

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        updateMarkedText { super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange) }
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        if hasMarkedText() {
            updateMarkedText { super.insertText(string, replacementRange: replacementRange) }
        } else {
            super.insertText(string, replacementRange: replacementRange)
        }
    }

    override func unmarkText() {
        if hasMarkedText() {
            updateMarkedText { super.unmarkText() }
        } else {
            super.unmarkText()
        }
    }

    private func updateMarkedText(_ update: () -> Void) {
        let wasUpdating = isUpdatingMarkedText
        isUpdatingMarkedText = true
        update()
        isUpdatingMarkedText = wasUpdating
        // AppKit can notify before its marked range reflects the completed operation.
        if !wasUpdating, let coordinator = delegate as? LyricsTextView.Coordinator {
            coordinator.markedTextDidUpdate(in: self)
        }
    }

    /// ⌘Z and ⇧⌘Z drive the app's one lyric history (the toolbar's undo and
    /// redo), so "Use line", rewrites and toolbar steps are undone in the
    /// same order. AppKit's own text undo is off (`allowsUndo = false`).
    var historyUndo: (() -> Void)?
    var historyRedo: (() -> Void)?
    var canUndoHistory: () -> Bool = { false }
    var canRedoHistory: () -> Bool = { false }

    /// Points ⌘Z and ⇧⌘Z at the view model's lyric history, while `isEditable`.
    func connectHistory(to viewModel: EditorViewModel, isEditable: @escaping () -> Bool) {
        historyUndo = { [weak viewModel] in viewModel?.undoLyrics() }
        historyRedo = { [weak viewModel] in viewModel?.redoLyrics() }
        canUndoHistory = { [weak viewModel] in isEditable() && viewModel?.canUndoLyrics == true }
        canRedoHistory = { [weak viewModel] in isEditable() && viewModel?.canRedoLyrics == true }
    }

    @objc func undo(_ sender: Any?) { historyUndo?() }
    @objc func redo(_ sender: Any?) { historyRedo?() }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): return canUndoHistory()
        case #selector(redo(_:)): return canRedoHistory()
        default: return super.validateUserInterfaceItem(item)
        }
    }

    // Menu items are validated here first (NSTextView adopts NSMenuItemValidation).
    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undo(_:)): return canUndoHistory()
        case #selector(redo(_:)): return canRedoHistory()
        default: return super.validateMenuItem(menuItem)
        }
    }

    /// Files dropped on the lyrics go to the window's drop target (song
    /// import, recordings) instead of being pasted in as a path.
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        super.acceptableDragTypes.filter { $0 != .fileURL && $0.rawValue != "NSFilenamesPboardType" }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = newSize.width != frame.width
        super.setFrameSize(newSize)
        if widthChanged { onWidthChange?() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, resumesEditingOnAttach else { return }
        resumesEditingOnAttach = false
        window.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange?(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange?(false) }
        return resigned
    }
}

struct LyricsTextView: NSViewRepresentable {
    @Environment(\.appAppearanceStyle) private var appearance
    @EnvironmentObject private var viewModel: EditorViewModel
    @AppStorage(MacEditorFontScale.storageKey) private var fontSize = Double(MacEditorFontScale.defaultSize)

    @Binding var text: String
    var selection: NSRange? = nil
    var displayText: String? = nil
    var rewriteHighlight: LyricsRewriteHighlight? = nil
    var insertionHighlight: NSRange? = nil
    var onCursorChange: (Int) -> Void
    var onSelectionChange: ((NSRange) -> Void)? = nil
    var onEditingChange: ((Bool) -> Void)? = nil
    var bottomOverlayHeight: CGFloat = 0
    var rhymeHighlightEnabled: Bool = false
    var syllableColoringEnabled: Bool = false
    var isEditable: Bool = true
    var placeholder: String = "Start writing your lyrics here\u{2026}"
    var resumesEditingOnCreate: Bool = false

    private var lyricsFont: NSFont {
        .systemFont(ofSize: MacEditorFontScale.clamped(CGFloat(fontSize)), weight: .regular)
    }

    /// The editor's text view with ⌘Z and ⇧⌘Z on the lyric history and AppKit's own undo off.
    static func makeTextView(history viewModel: EditorViewModel, isEditable: @escaping () -> Bool) -> LyricsNSTextView {
        let textView = LyricsNSTextView(usingTextLayoutManager: true)
        textView.connectHistory(to: viewModel, isEditable: isEditable)
        textView.allowsUndo = false
        return textView
    }

    func makeNSView(context: Context) -> LyricsNSTextView {
        let textView = Self.makeTextView(history: viewModel) { [weak coordinator = context.coordinator] in
            coordinator?.parent.isEditable == true
        }
        textView.delegate = context.coordinator
        textView.resumesEditingOnAttach = resumesEditingOnCreate
        textView.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.parent.onEditingChange?(focused)
        }
        textView.onWidthChange = { [weak coordinator = context.coordinator] in
            coordinator?.refreshRewriteHighlight()
            coordinator?.refreshUnderlines(animated: false)
        }
        textView.font = lyricsFont
        textView.isRichText = false
        textView.importsGraphics = false
        textView.drawsBackground = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = false
        textView.isHorizontallyResizable = false
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setAccessibilityIdentifier("lyricsEditor")
        textView.updateDragTypeRegistration()
        applyAppearance(to: textView)
        context.coordinator.attach(to: textView)
        context.coordinator.updatePlaceholder(textView, text: renderedText)
        return textView
    }

    func updateNSView(_ textView: LyricsNSTextView, context: Context) {
        context.coordinator.parent = self
        guard !textView.hasMarkedText(), !textView.isUpdatingMarkedText else { return }
        let fontChanged = context.coordinator.applyFont(to: textView)
        let currentRenderedText = renderedText
        let textChanged = context.coordinator.shouldApplyText(currentRenderedText) && textView.string != currentRenderedText
        if textChanged {
            context.coordinator.updateRenderedText(currentRenderedText, in: textView, selection: selection)
        }
        if context.coordinator.shouldApplySelection(selection),
           textView.string == currentRenderedText,
           let selection, selection.location >= 0, selection.length >= 0,
           selection.location <= currentRenderedText.utf16.count,
           selection.length <= currentRenderedText.utf16.count - selection.location,
           textView.selectedRange() != selection, !textView.hasMarkedText() {
            context.coordinator.isApplyingProgrammaticUpdate = true
            textView.setSelectedRange(selection)
            context.coordinator.isApplyingProgrammaticUpdate = false
        }
        if textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }
        if textView.isSelectable != isEditable {
            textView.isSelectable = isEditable
        }
        if context.coordinator.shouldApplyAppearance(appearance: appearance, isEditable: isEditable) {
            applyAppearance(to: textView)
        }
        context.coordinator.updateColors(textView)
        if context.coordinator.shouldUpdatePlaceholder(
            text: currentRenderedText,
            appearance: appearance,
            placeholder: placeholder
        ) {
            context.coordinator.updatePlaceholder(textView, text: currentRenderedText)
        }
        if context.coordinator.shouldUpdateRewriteHighlight(
            layoutChanged: textChanged || fontChanged, highlight: activeHighlight, appearance: appearance
        ) {
            context.coordinator.updateRewriteHighlight(
                textView,
                highlight: activeHighlight,
                animation: Self.highlightClearAnimation(for: context.transaction)
            )
        }
        if context.coordinator.shouldKeepCursorVisible(
            textChanged: textChanged || fontChanged,
            selection: selection,
            bottomOverlayHeight: bottomOverlayHeight
        ) {
            context.coordinator.scheduleKeepCursorVisible()
        }
    }

    /// Height of the laid-out text at the offered width, so the view grows
    /// with the lyrics and the surrounding ScrollView does the scrolling.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView textView: LyricsNSTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0,
              let container = textView.textContainer,
              let layout = textView.textLayoutManager else { return nil }
        let laidOutSize = container.size
        if laidOutSize.width != width {
            container.size = NSSize(width: width, height: .greatestFiniteMagnitude)
        }
        layout.ensureLayout(for: layout.documentRange)
        let usedHeight = layout.usageBoundsForTextContainer.height
        // A measuring pass at another width must not leave the lines wrapped
        // there: the container only re-tracks the view when its frame changes.
        if textView.frame.width > 0, textView.frame.width != width {
            container.size = laidOutSize
        }
        let lineHeight = (textView.font ?? lyricsFont).boundingRectForFont.height
        let placeholderHeight = context.coordinator.placeholderHeight(forWidth: width)
        // Fill an offered height, like the UITextView, so a click below the
        // last line still lands in the editor.
        let offered = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 0
        let height = max(usedHeight, lineHeight, placeholderHeight, offered)
        return CGSize(width: width, height: ceil(height))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    private func applyAppearance(to textView: NSTextView) {
        let foreground = NSColor(appearance.palette.primaryInk)
        textView.textColor = foreground
        textView.insertionPointColor = isEditable ? NSColor(appearance.palette.caret) : .clear
        textView.selectedTextAttributes = [.backgroundColor: NSColor(appearance.palette.lyricSelectionTint)]
        textView.typingAttributes[.foregroundColor] = foreground
        textView.appearance = NSAppearance(named: appearance == .graphite ? .darkAqua : .aqua)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        typealias ColorSpanProvider = @Sendable (
            _ text: String,
            _ rhymeEnabled: Bool,
            _ syllablesEnabled: Bool,
            _ isDark: Bool
        ) async -> [LyricsColorSpan]

        var parent: LyricsTextView
        private var placeholderLabel: NSTextField?
        private var rewriteHighlightView: RewriteHighlightOverlayView?
        /// Above the text, so the Punch Up plasma can consume the selected word.
        private(set) var punchUpPlasmaView: PunchUpPlasmaOverlayView?
        private weak var textView: NSTextView?
        private var lastAppearance: AppAppearanceStyle?
        private var lastIsEditable: Bool?
        private var lastPlaceholderText: String?
        private var lastPlaceholderAppearance: AppAppearanceStyle?
        private var lastPlaceholder: String?
        private var lastRewriteHighlight: LyricsRewriteHighlight?
        private var lastHighlightAppearance: AppAppearanceStyle?
        private var lastSelection: NSRange?
        private var lastRequestedText: String?
        private var lastPublishedText: String?
        private var lastRequestedSelection: NSRange?
        private var lastPublishedSelection: NSRange?
        private var lastBottomOverlayHeight: CGFloat?
        private var colorTask: Task<Void, Never>?
        private var colorRequest: ColorRequest?
        private(set) var underlineView: SyllableUnderlineView?
        /// The spans on screen. An edit moves them with the text at once and the
        /// next analysis replaces them, so a word never loses its colour in between.
        private(set) var appliedColorSpans: [LyricsColorSpan] = []
        private var appliedForeground: NSColor?
        private var appliedColorText: String?
        private var pendingColorEdit: (source: String, range: NSRange, replacement: String)?
        private let colorAnalysisDebounce: Duration
        private let colorSpanProvider: ColorSpanProvider
        private struct ColorRequest: Equatable {
            let text: String
            let rhyme: Bool
            let syllables: Bool
            let appearance: AppAppearanceStyle
        }
        var isApplyingProgrammaticUpdate = false
        /// The update in progress removes the "Use line" mark; only that mark fades.
        private var clearedInsertionHighlight = false

        init(
            _ parent: LyricsTextView,
            colorAnalysisDebounce: Duration = .milliseconds(120),
            colorSpanProvider: @escaping ColorSpanProvider = { text, rhyme, syllables, isDark in
                await LyricsHighlighting.spans(
                    text: text,
                    rhymeEnabled: rhyme,
                    syllablesEnabled: syllables,
                    isDark: isDark
                )
            }
        ) {
            self.parent = parent
            self.colorAnalysisDebounce = colorAnalysisDebounce
            self.colorSpanProvider = colorSpanProvider
        }

        deinit {
            colorTask?.cancel()
        }

        func attach(to textView: NSTextView) {
            self.textView = textView
            if underlineView == nil {
                let view = SyllableUnderlineView()
                pin(view, to: textView)
                underlineView = view
            }
            if rewriteHighlightView == nil {
                let view = RewriteHighlightOverlayView()
                pin(view, to: textView)
                rewriteHighlightView = view
            }
            if punchUpPlasmaView == nil {
                // Pinned last, so it sits above the highlight and the underline.
                let view = PunchUpPlasmaOverlayView()
                pin(view, to: textView)
                punchUpPlasmaView = view
            }
        }

        private func pin(_ view: NSView, to textView: NSTextView) {
            view.translatesAutoresizingMaskIntoConstraints = false
            textView.addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: textView.topAnchor),
                view.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                view.bottomAnchor.constraint(equalTo: textView.bottomAnchor)
            ])
        }

        func shouldApplyText(_ text: String) -> Bool {
            guard text != lastRequestedText else { return false }
            lastRequestedText = text
            defer { lastPublishedText = nil }
            // A binding echo may arrive between AppKit's edit and its delegate callback.
            return text != lastPublishedText
        }

        func updateRenderedText(_ renderedText: String, in textView: NSTextView, selection: NSRange? = nil) {
            guard !textView.hasMarkedText() else { return }
            isApplyingProgrammaticUpdate = true
            defer { isApplyingProgrammaticUpdate = false }
            let selectedRange = selection ?? textView.selectedRange()
            textView.string = renderedText
            if selectedRange.location >= 0,
               selectedRange.length >= 0,
               selectedRange.location <= renderedText.utf16.count,
               selectedRange.length <= renderedText.utf16.count - selectedRange.location {
                textView.setSelectedRange(selectedRange)
            }
            resetColorsAfterProgrammaticTextChange(textView)
            textView.invalidateIntrinsicContentSize()
        }

        func shouldApplySelection(_ selection: NSRange?) -> Bool {
            guard selection != lastRequestedSelection else { return false }
            lastRequestedSelection = selection
            defer { lastPublishedSelection = nil }
            return selection != lastPublishedSelection
        }

        func shouldApplyAppearance(appearance: AppAppearanceStyle, isEditable: Bool) -> Bool {
            let changed = lastAppearance != appearance || lastIsEditable != isEditable
            lastAppearance = appearance
            lastIsEditable = isEditable
            return changed
        }

        func shouldUpdatePlaceholder(text: String, appearance: AppAppearanceStyle, placeholder: String) -> Bool {
            let changed = lastPlaceholderText != text
                || lastPlaceholderAppearance != appearance
                || lastPlaceholder != placeholder
            lastPlaceholderText = text
            lastPlaceholderAppearance = appearance
            lastPlaceholder = placeholder
            return changed
        }

        func shouldUpdateRewriteHighlight(layoutChanged: Bool, highlight: LyricsRewriteHighlight?, appearance: AppAppearanceStyle) -> Bool {
            let changed = layoutChanged || lastRewriteHighlight != highlight
                || (highlight != nil && lastHighlightAppearance != appearance)
            clearedInsertionHighlight = LyricsTextView.fadesOnClear(previous: lastRewriteHighlight, next: highlight)
            lastRewriteHighlight = highlight
            lastHighlightAppearance = appearance
            return changed
        }

        @discardableResult
        func applyFont(to textView: NSTextView) -> Bool {
            let font = parent.lyricsFont
            guard textView.font != font else { return false }
            textView.font = font
            textView.typingAttributes[.font] = font
            placeholderLabel?.font = font
            // Changing storage font can invalidate TextKit 2's rendering attributes.
            if appliedColorText == textView.string, let appliedForeground {
                installColors(appliedColorSpans, for: textView.string, on: textView, foreground: appliedForeground, animated: false)
            }
            textView.invalidateIntrinsicContentSize()
            return true
        }

        func shouldKeepCursorVisible(textChanged: Bool, selection: NSRange?, bottomOverlayHeight: CGFloat) -> Bool {
            let changed = textChanged
                || lastSelection != selection
                || lastBottomOverlayHeight != bottomOverlayHeight
            lastSelection = selection
            lastBottomOverlayHeight = bottomOverlayHeight
            return changed
        }

        func updateColors(_ textView: NSTextView) {
            guard !textView.hasMarkedText() else { return }
            let request = ColorRequest(text: textView.string, rhyme: parent.rhymeHighlightEnabled,
                                       syllables: parent.syllableColoringEnabled, appearance: parent.appearance)
            guard colorRequest != request else { return }
            let previousRequest = colorRequest
            colorRequest = request
            colorTask?.cancel()
            let foreground = NSColor(request.appearance.palette.primaryInk)
            if !request.rhyme && !request.syllables {
                installColors([], for: request.text, on: textView, foreground: foreground)
                return
            }
            let shouldCoalesceTextChange = previousRequest.map {
                $0.text != request.text
                    && $0.rhyme == request.rhyme
                    && $0.syllables == request.syllables
                    && $0.appearance == request.appearance
            } ?? false
            colorTask = Task { [weak self, weak textView] in
                guard let self else { return }
                if shouldCoalesceTextChange {
                    do {
                        try await Task.sleep(for: colorAnalysisDebounce)
                    } catch {
                        return
                    }
                }
                guard !Task.isCancelled else { return }
                let spans = await colorSpanProvider(
                    request.text,
                    request.rhyme,
                    request.syllables,
                    request.appearance == .graphite
                )
                guard !Task.isCancelled, let textView,
                      self.colorRequest == request, textView.string == request.text,
                      !textView.hasMarkedText() else { return }
                self.isApplyingProgrammaticUpdate = true
                self.installColors(spans, for: request.text, on: textView, foreground: foreground)
                self.isApplyingProgrammaticUpdate = false
            }
        }

        /// `movedSpans` maps each previous span's start to its start after an
        /// edit, so its underline keeps its identity while the text shifts.
        func installColors(
            _ spans: [LyricsColorSpan],
            for text: String,
            on textView: NSTextView,
            foreground: NSColor,
            movedSpans: [Int: Int]? = nil,
            animated: Bool = true
        ) {
            appliedColorSpans = spans
            appliedForeground = foreground
            appliedColorText = text
            if let layout = textView.textLayoutManager {
                Self.applyRenderingColors(
                    spans,
                    text: textView.string,
                    storageLength: textView.textStorage?.length ?? 0,
                    layout: layout,
                    foreground: foreground,
                    sectionLabelForeground: NSColor(parent.appearance.palette.secondaryInk)
                )
            }
            textView.needsDisplay = true
            refreshUnderlines(movedSpans: movedSpans, animated: animated)
        }

        func refreshUnderlines(movedSpans: [Int: Int]? = nil, animated: Bool) {
            guard let textView else { return }
            // Measuring touches neither the storage nor the selection, so the
            // lines follow marked text too; the analysis waits for the commit.
            underlineView?.update(
                Self.underlineSegments(
                    for: appliedColorSpans,
                    layout: textView.textLayoutManager,
                    storage: textView.textStorage,
                    font: textView.font ?? parent.lyricsFont,
                    origin: textView.textContainerOrigin
                ),
                movedLocations: movedSpans,
                animated: animated
            )
        }

        private func resetColorsAfterProgrammaticTextChange(_ textView: NSTextView) {
            installColors([], for: textView.string, on: textView,
                          foreground: NSColor(parent.appearance.palette.primaryInk), animated: false)
        }

        /// Moves the spans with the user's edit before the debounced analysis
        /// replaces them, exactly as the iOS editor does (`spansAfterEdit`).
        private func reconcileColorsAfterEdit(_ textView: NSTextView) {
            defer { pendingColorEdit = nil }
            let text = textView.string
            guard let source = appliedColorText, let foreground = appliedForeground, source != text else { return }
            guard !Self.skipsEditReconciliation(
                appliedSpans: appliedColorSpans,
                rhymeEnabled: parent.rhymeHighlightEnabled,
                syllablesEnabled: parent.syllableColoringEnabled,
                hasMarkedText: textView.hasMarkedText()
            ) else { return }
            let moved = Self.spansAfterEdit(appliedColorSpans, source: source, pending: pendingColorEdit, text: text)
            installColors(moved.spans, for: text, on: textView, foreground: foreground, movedSpans: moved.locations)
        }

        func updatePlaceholder(_ textView: NSTextView, text: String) {
            if placeholderLabel == nil {
                let label = NSTextField(wrappingLabelWithString: parent.placeholder)
                label.font = textView.font
                label.isSelectable = false
                label.drawsBackground = false
                label.isBezeled = false
                label.translatesAutoresizingMaskIntoConstraints = false
                textView.addSubview(label)
                NSLayoutConstraint.activate([
                    label.topAnchor.constraint(equalTo: textView.topAnchor),
                    label.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                    label.widthAnchor.constraint(lessThanOrEqualTo: textView.widthAnchor)
                ])
                placeholderLabel = label
            }
            placeholderLabel?.stringValue = parent.placeholder
            placeholderLabel?.textColor = NSColor(parent.appearance.palette.placeholder)
            placeholderLabel?.isHidden = !text.isEmpty
        }

        func placeholderHeight(forWidth width: CGFloat) -> CGFloat {
            guard let placeholderLabel, !placeholderLabel.isHidden else { return 0 }
            placeholderLabel.preferredMaxLayoutWidth = width
            return placeholderLabel.fittingSize.height
        }

        // MARK: NSTextViewDelegate

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? LyricsNSTextView,
                  !isApplyingProgrammaticUpdate, !textView.hasMarkedText(), !textView.isUpdatingMarkedText else { return }
            publishEdit(in: textView)
        }

        func markedTextDidUpdate(in textView: LyricsNSTextView) {
            if textView.hasMarkedText() {
                colorTask?.cancel()
                colorRequest = nil
                updatePlaceholder(textView, text: textView.string)
                textView.invalidateIntrinsicContentSize()
                return
            }
            if textView.string == parent.text {
                pendingColorEdit = nil
            } else {
                publishEdit(in: textView)
            }
            if applyFont(to: textView) { scheduleKeepCursorVisible() }
            updateColors(textView)
            refreshRewriteHighlight()
        }

        private func publishEdit(in textView: NSTextView) {
            reconcileColorsAfterEdit(textView)
            let selectedRange = textView.selectedRange()
            lastPublishedSelection = selectedRange
            lastPublishedText = textView.string
            parent.text = textView.string
            parent.onCursorChange(selectedRange.location)
            parent.onSelectionChange?(selectedRange)
            updatePlaceholder(textView, text: textView.string)
            textView.invalidateIntrinsicContentSize()
            scheduleKeepCursorVisible()
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            pendingColorEdit = (textView.string, affectedCharRange, replacementString ?? "")
            return true
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            // AppKit also posts this for programmatic resets. Only the writer's
            // own moves may change the app-level cursor.
            guard let textView = notification.object as? LyricsNSTextView,
                  textView.window?.firstResponder === textView,
                  !isApplyingProgrammaticUpdate, !textView.hasMarkedText(), !textView.isUpdatingMarkedText else { return }
            let selectedRange = textView.selectedRange()
            lastPublishedSelection = selectedRange
            parent.onCursorChange(selectedRange.location)
            parent.onSelectionChange?(selectedRange)
            scheduleKeepCursorVisible()
        }

        // MARK: Context menu

        private var contextMenuItems: [LyricsContextMenuItem] = []

        /// Right-click: the Word Inspector and rewrites for what was clicked,
        /// then Cut, Copy and Paste (plain text, as this view is not rich text).
        func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
            let viewModel = parent.viewModel
            contextMenuItems = LyricsContextMenuItem.items(
                lyrics: viewModel.lyrics,
                selection: view.selectedRange(),
                clickedIndex: charIndex,
                rewriteActive: viewModel.hasActiveRewrite
            )
            let custom = NSMenu()
            for (index, item) in contextMenuItems.enumerated() {
                let menuItem = NSMenuItem(title: item.title, action: #selector(performContextItem(_:)), keyEquivalent: "")
                menuItem.target = self
                menuItem.tag = index
                custom.addItem(menuItem)
            }
            if !contextMenuItems.isEmpty { custom.addItem(.separator()) }
            custom.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: ""))
            custom.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: ""))
            custom.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: ""))
            return custom
        }

        @objc private func performContextItem(_ sender: NSMenuItem) {
            guard contextMenuItems.indices.contains(sender.tag) else { return }
            let viewModel = parent.viewModel
            switch contextMenuItems[sender.tag] {
            case .wordInspector(let word, let range):
                viewModel.selectedRange = range
                viewModel.openInspector(word: word, range: range)
            case .rewrite(let action, let range):
                viewModel.selectedRange = range
                viewModel.requestRewrite(action)
            }
        }

        // MARK: Highlight and scrolling

        func updateRewriteHighlight(_ textView: NSTextView, highlight: LyricsRewriteHighlight?, animation: Animation? = nil) {
            guard let rewriteHighlightView else { return }
            guard let highlight, highlight.range.length > 0 else {
                rewriteHighlightView.clear(animation: clearedInsertionHighlight ? animation : nil)
                punchUpPlasmaView?.clear()
                return
            }
            DispatchQueue.main.async { [weak textView, weak rewriteHighlightView] in
                guard let textView, let rewriteHighlightView, self.lastRewriteHighlight == highlight else { return }
                let rects = self.segmentRects(in: textView, range: highlight.range).map { $0.insetBy(dx: -3, dy: -2) }
                let palette = self.parent.appearance.palette
                rewriteHighlightView.configure(
                    rects: rects,
                    // Punch Up swaps Gradient Floor for the plasma above the text.
                    isLoading: highlight.isLoading && !highlight.isPunchUp,
                    colors: RewriteHighlightColors.forHighlight(highlight, palette: palette)
                )
                self.punchUpPlasmaView?.configure(
                    rects: rects,
                    isLoading: highlight.isLoading,
                    isPunchUp: highlight.isPunchUp,
                    isError: highlight.isError,
                    revealID: highlight.revealID,
                    isDark: palette.isDark
                )
            }
        }

        /// Redraws the shown highlight at the current wrap, after a width change.
        func refreshRewriteHighlight() {
            guard let textView, let highlight = lastRewriteHighlight, highlight.range.length > 0 else { return }
            updateRewriteHighlight(textView, highlight: highlight)
        }

        func scheduleKeepCursorVisible() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let textView = self.textView else { return }
                self.keepCursorVisible(textView)
            }
        }

        /// Keeps the caret or selection in view and clear of the rewrite bar
        /// that overlays the bottom of the editor; the enclosing ScrollView
        /// does the moving. A Mac has no keyboard to wait for, so this runs
        /// whenever the editor has focus.
        private func keepCursorVisible(_ textView: NSTextView) {
            guard textView.window?.firstResponder === textView else { return }
            // The editor grows in SwiftUI's next layout pass; settle it first so
            // the new last line is inside the scrollable content.
            textView.window?.contentView?.layoutSubtreeIfNeeded()
            let selected = textView.selectedRange()
            let caretRange = selected.length > 0 ? selected : NSRange(location: selected.location, length: 0)
            let rects = segmentRects(in: textView, range: caretRange, caretFallback: true)
            guard let first = rects.first else { return }
            let rect = rects.dropFirst().reduce(first) { $0.union($1) }
            let clearance: CGFloat = selected.length > 0 ? 20 : 12
            textView.scrollToVisible(CGRect(
                x: rect.minX,
                y: rect.minY,
                width: max(rect.width, 1),
                height: rect.height + parent.bottomOverlayHeight + clearance
            ))
        }

        /// Glyph rects for `range` in the text view's coordinates.
        private func segmentRects(in textView: NSTextView, range: NSRange, caretFallback: Bool = false) -> [CGRect] {
            let length = (textView.string as NSString).length
            guard range.location >= 0, range.location + range.length <= length,
                  let layout = textView.textLayoutManager,
                  let content = layout.textContentManager,
                  let start = content.location(content.documentRange.location, offsetBy: range.location),
                  let end = content.location(start, offsetBy: range.length),
                  let textRange = NSTextRange(location: start, end: end) else { return [] }
            layout.ensureLayout(for: textRange)
            let origin = textView.textContainerOrigin
            var rects: [CGRect] = []
            let type: NSTextLayoutManager.SegmentType = range.length == 0 && caretFallback ? .standard : .highlight
            layout.enumerateTextSegments(in: textRange, type: type, options: []) { _, frame, _, _ in
                rects.append(frame.offsetBy(dx: origin.x, dy: origin.y))
                return true
            }
            return rects
        }
    }
}

/// Draws the rewrite and insertion highlight: a rounded tint and a 1pt border
/// around the affected glyph rects. It is static by design; the rewrite bar
/// at the bottom of the editor carries the loading state.
final class RewriteHighlightOverlayView: NSView {
    private(set) var rects: [CGRect] = []
    private(set) var isLoading = false
    private(set) var colors: RewriteHighlightColors?
    private(set) var progress: CGFloat = RewriteGradientFloorMotion.stableProgress

    var reduceMotionProvider: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var isAnimatingFloor: Bool { animationTimer != nil }

    private var animationTimer: Timer?
    private var lastTick: CFTimeInterval?
    private var reduceMotionObserver: NSObjectProtocol?
    private var rectsDirtyBounds: CGRect = .null

    /// Counts configurations so a fade's completion never erases a highlight
    /// that replaced it meanwhile.
    private var generation = 0

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(false)
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncTimer()
                self?.invalidateHighlightBounds()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        animationTimer?.invalidate()
        if let observer = reduceMotionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    // Clicks and drags reach the text view underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncTimer()
    }

    func configure(rects: [CGRect], isLoading: Bool, colors: RewriteHighlightColors?) {
        generation += 1
        alphaValue = 1
        let previousBounds = rectsDirtyBounds
        let wasLoading = self.isLoading
        self.rects = rects
        self.rectsDirtyBounds = rects.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -2, dy: -2)
        self.isLoading = isLoading
        self.colors = colors
        if !isLoading || !wasLoading {
            progress = RewriteGradientFloorMotion.stableProgress
        }
        syncTimer()
        let combined = previousBounds.union(rectsDirtyBounds)
        if combined.isNull {
            needsDisplay = true
        } else {
            setNeedsDisplay(combined)
        }
    }

    /// Clears the mark in one frame, or fades it on the transaction's
    /// animation (the "Use line" mark dries on `Motion.settle`).
    func clear(animation: Animation?) {
        guard let animation, !rects.isEmpty, alphaValue > 0 else {
            configure(rects: [], isLoading: false, colors: nil)
            return
        }
        isLoading = false
        stopTimer()
        generation += 1
        let fading = generation
        NSAnimationContext.animate(animation, changes: { [weak self] in
            self?.animator().alphaValue = 0
        }, completion: { [weak self] in
            guard let self, self.generation == fading else { return }
            self.configure(rects: [], isLoading: false, colors: nil)
        })
    }

    private func syncTimer() {
        let shouldAnimate = isLoading && !rects.isEmpty && window != nil && !reduceMotionProvider()
        if shouldAnimate {
            guard animationTimer == nil else { return }
            lastTick = CACurrentMediaTime()
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.stepTimer()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            animationTimer = timer
        } else {
            stopTimer()
            if isLoading {
                progress = RewriteGradientFloorMotion.stableProgress
            }
        }
    }

    private func stopTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
        lastTick = nil
    }

    private func invalidateHighlightBounds() {
        if !rectsDirtyBounds.isNull {
            setNeedsDisplay(rectsDirtyBounds)
        }
    }

    private func stepTimer() {
        let now = CACurrentMediaTime()
        if let last = lastTick {
            let dt = min(max(now - last, 0), 0.1)
            progress = RewriteGradientFloorMotion.advancedProgress(from: progress, elapsed: dt)
        }
        lastTick = now
        invalidateHighlightBounds()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let colors, !rects.isEmpty else { return }
        let intensity = RewriteGradientFloorMotion.intensity(isDark: colors.isDark, overlaysText: true)
        RewriteGradientFloorRenderer.draw(
            in: context,
            rects: rects,
            cornerRadius: RhymeAITokens.Radius.xs,
            fill: colors.fill.cgColor,
            stroke: colors.stroke.cgColor,
            isLoading: isLoading,
            progress: reduceMotionProvider() ? RewriteGradientFloorMotion.stableProgress : progress,
            intensity: intensity
        )
    }
}

/// Draws the Punch Up rainbow plasma above the lyric text: it engulfs the
/// selected word while the rewrite loads and parts as the replacement emerges.
/// It never takes clicks, runs a timer only while the plasma moves, and clears
/// at once on error, cancel, apply, or Focus mode. Reduce Motion shows a static
/// tint while loading and reveals the word instantly.
final class PunchUpPlasmaOverlayView: NSView {
    private(set) var rects: [CGRect] = []
    private(set) var timeline = PunchUpPlasmaMotion.Timeline()
    private(set) var isDark = false

    var reduceMotionProvider: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// True while a timer is advancing the plasma.
    var isAnimating: Bool { animationTimer != nil }

    private var animationTimer: Timer?
    private var lastTick: CFTimeInterval?
    private var reduceMotionObserver: NSObjectProtocol?
    private var dirtyBounds: CGRect = .null
    private var lastApplied: (isLoading: Bool, isPunchUp: Bool, isError: Bool, revealID: Int)?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(false)
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reapply()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        animationTimer?.invalidate()
        if let observer = reduceMotionObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    // Clicks and drags reach the text view underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncTimer()
    }

    func configure(
        rects: [CGRect],
        isLoading: Bool,
        isPunchUp: Bool,
        isError: Bool,
        revealID: Int,
        isDark: Bool
    ) {
        let previousBounds = dirtyBounds
        self.rects = rects
        self.isDark = isDark
        dirtyBounds = Self.dirtyBounds(of: rects)
        lastApplied = (isLoading, isPunchUp, isError, revealID)
        timeline.apply(
            isLoading: isLoading,
            isPunchUp: isPunchUp,
            isError: isError,
            revealID: revealID,
            reduceMotion: reduceMotionProvider()
        )
        syncTimer()
        invalidate(previousBounds.union(dirtyBounds))
    }

    /// Drops the plasma in one frame and stops the timer.
    func clear() {
        let previousBounds = dirtyBounds
        rects = []
        dirtyBounds = .null
        lastApplied = nil
        timeline.reset()
        stopTimer()
        invalidate(previousBounds)
    }

    private static func dirtyBounds(of rects: [CGRect]) -> CGRect {
        let margin = PunchUpPlasmaMotion.wispOutset + 4
        return rects.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -margin, dy: -margin)
    }

    private func invalidate(_ bounds: CGRect) {
        if bounds.isNull {
            needsDisplay = true
        } else {
            setNeedsDisplay(bounds)
        }
    }

    private func reapply() {
        guard let applied = lastApplied else { return }
        timeline.apply(
            isLoading: applied.isLoading,
            isPunchUp: applied.isPunchUp,
            isError: applied.isError,
            revealID: applied.revealID,
            reduceMotion: reduceMotionProvider()
        )
        syncTimer()
        invalidate(dirtyBounds)
    }

    private func syncTimer() {
        if timeline.isAnimating, !rects.isEmpty, window != nil {
            guard animationTimer == nil else { return }
            lastTick = CACurrentMediaTime()
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.step()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            animationTimer = timer
        } else {
            stopTimer()
        }
    }

    private func stopTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
        lastTick = nil
    }

    private func step() {
        let now = CACurrentMediaTime()
        if let last = lastTick {
            timeline.advance(by: min(max(now - last, 0), 0.1))
        }
        lastTick = now
        if !timeline.isAnimating {
            // The emerge finished: draw the last (empty) frame and stop ticking.
            stopTimer()
        }
        invalidate(dirtyBounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, !rects.isEmpty, let frame = timeline.frame else { return }
        PunchUpPlasmaRenderer.draw(
            in: context,
            rects: rects,
            cornerRadius: RhymeAITokens.Radius.xs,
            frame: frame,
            isDark: isDark
        )
    }
}
#endif
