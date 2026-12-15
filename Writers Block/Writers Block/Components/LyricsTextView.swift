#if canImport(UIKit)
import SwiftUI
import UIKit

/// Lyrics leave the editor as plain text: the stock copy and cut would put the
/// storage's font and colour on the pasteboard as rich text.
final class LyricsUITextView: UITextView {
    /// Set when this view replaces a focused one (the writing column is
    /// re-created per song open); it takes the focus as soon as it is on screen.
    var resumesEditingOnAttach = false
    /// Called when a new width re-wraps the lines, so the syllable underline can follow.
    var onWidthChange: (() -> Void)?
    private var laidOutWidth: CGFloat?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard laidOutWidth != bounds.width else { return }
        laidOutWidth = bounds.width
        onWidthChange?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, resumesEditingOnAttach else { return }
        resumesEditingOnAttach = false
        becomeFirstResponder()
    }

    override func copy(_ sender: Any?) {
        let copied = selectedTextRange.flatMap(text(in:))
        super.copy(sender)
        if let copied, !copied.isEmpty { UIPasteboard.general.string = copied }
    }

    override func cut(_ sender: Any?) {
        let removed = selectedTextRange.flatMap(text(in:))
        super.cut(sender)
        if let removed, !removed.isEmpty { UIPasteboard.general.string = removed }
    }
}

struct LyricsTextView: UIViewRepresentable {
    @AppStorage(EditorFontScale.storageKey) private var fontSize = Double(EditorFontScale.defaultSize)
    @Environment(\.appAppearanceStyle) private var appearance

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
    /// The writing column is re-created for each song open (its cross-fade);
    /// a focused editor stays focused across it, as the one text view did before.
    var resumesEditingOnCreate: Bool = false

    func makeUIView(context: Context) -> UITextView {
        let textView = LyricsUITextView(usingTextLayoutManager: true)
        textView.delegate = context.coordinator
        textView.resumesEditingOnAttach = resumesEditingOnCreate
        Self.configureTypography(textView)
        textView.backgroundColor = .clear
        applyAppearance(to: textView)
        textView.autocorrectionType = .no
        textView.spellCheckingType = .no
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.accessibilityIdentifier = "lyricsEditor"
        context.coordinator.attach(to: textView)
        context.coordinator.updatePlaceholder(textView, text: renderedText)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastFontSize != fontSize {
            context.coordinator.lastFontSize = fontSize
            context.coordinator.updateTypography(textView)
        }
        let currentRenderedText = renderedText
        let textChanged = context.coordinator.shouldApplyText(currentRenderedText) && textView.text != currentRenderedText
        if textChanged {
            context.coordinator.updateRenderedText(currentRenderedText, in: textView, selection: selection)
        }
        if context.coordinator.shouldApplySelection(selection),
           textView.text == currentRenderedText,
           let selection, selection.location >= 0, selection.length >= 0,
           selection.location <= currentRenderedText.utf16.count,
           selection.length <= currentRenderedText.utf16.count - selection.location,
           textView.selectedRange != selection, textView.markedTextRange == nil {
            context.coordinator.isApplyingProgrammaticUpdate = true
            textView.selectedRange = selection
            context.coordinator.isApplyingProgrammaticUpdate = false
        }
        if textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }
        if textView.isSelectable != isEditable {
            textView.isSelectable = isEditable
        }
        if context.coordinator.shouldApplyAppearance(
            appearance: appearance,
            isEditable: isEditable
        ) {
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
            textChanged: textChanged,
            highlight: activeHighlight,
            appearance: appearance
        ) {
            context.coordinator.updateRewriteHighlight(
                textView,
                highlight: activeHighlight,
                animation: Self.highlightClearAnimation(for: context.transaction)
            )
        }
        if context.coordinator.shouldKeepCursorVisible(
            textChanged: textChanged,
            selection: selection,
            bottomOverlayHeight: bottomOverlayHeight
        ) {
            context.coordinator.scheduleKeepCursorVisible()
        }
    }

    /// Measured at the width SwiftUI offers. Without this SwiftUI reads the
    /// intrinsic size, which counts each line unwrapped, so the last wrapped
    /// lines fell below the frame and could not be scrolled to. A taller offer
    /// (the editor's minimum height) is still filled, so the whole area takes taps.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let offered = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return CGSize(width: width, height: max(fitting.height, offered))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    static func lyricsFont(for contentSizeCategory: UIContentSizeCategory) -> UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(
            for: UIFont.systemFont(ofSize: EditorFontScale.currentSize, weight: .regular),
            compatibleWith: UITraitCollection(preferredContentSizeCategory: contentSizeCategory)
        )
    }

    static func configureTypography(
        _ textView: UITextView,
        contentSizeCategory: UIContentSizeCategory? = nil
    ) {
        let category = contentSizeCategory ?? textView.traitCollection.preferredContentSizeCategory
        textView.adjustsFontForContentSizeCategory = true
        textView.font = lyricsFont(for: category == .unspecified ? .large : category)
    }

    private func applyAppearance(to textView: UITextView) {
        let foreground = UIColor(appearance.palette.primaryInk)
        textView.textColor = foreground
        textView.tintColor = isEditable ? UIColor(appearance.palette.caret) : .clear
        textView.keyboardAppearance = appearance == .graphite ? .dark : .light
        textView.typingAttributes[.foregroundColor] = foreground
    }

    class Coordinator: NSObject, UITextViewDelegate {
        typealias ColorSpanProvider = @Sendable (
            _ text: String,
            _ rhymeEnabled: Bool,
            _ syllablesEnabled: Bool,
            _ isDark: Bool
        ) async -> [LyricsColorSpan]

        var lastFontSize = Double(EditorFontScale.currentSize)
        var parent: LyricsTextView
        private var placeholderLabel: UILabel?
        private var rewriteHighlightView: RewriteHighlightOverlayView?
        /// Above the text, so the Punch Up plasma can consume the selected word.
        private(set) var punchUpPlasmaView: PunchUpPlasmaOverlayView?
        private weak var textView: UITextView?
        private var isObservingKeyboard = false
        private var keyboardFrameInScreen: CGRect = .zero
        private var isKeyboardVisible = false
        private var lastAppearance: AppAppearanceStyle?
        private var lastIsEditable: Bool?
        private var lastPlaceholderText: String?
        private var lastPlaceholderAppearance: AppAppearanceStyle?
        private var lastPlaceholder: String?
        private var lastRewriteHighlight: LyricsRewriteHighlight?
        private var lastRewriteHighlightAppearance: AppAppearanceStyle?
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
        private var appliedForeground: UIColor?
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
            NotificationCenter.default.removeObserver(self)
        }

        func attach(to textView: UITextView) {
            self.textView = textView
            if rewriteHighlightView == nil {
                let view = RewriteHighlightOverlayView()
                view.backgroundColor = .clear
                view.isUserInteractionEnabled = false
                view.translatesAutoresizingMaskIntoConstraints = false
                // Behind the text container so the Gradient Floor loading glow never
                // washes out the selected lyric glyphs.
                textView.insertSubview(view, at: 0)
                NSLayoutConstraint.activate([
                    view.topAnchor.constraint(equalTo: textView.topAnchor),
                    view.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                    view.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                    view.bottomAnchor.constraint(equalTo: textView.bottomAnchor)
                ])
                rewriteHighlightView = view
            }
            if punchUpPlasmaView == nil {
                let view = PunchUpPlasmaOverlayView()
                view.translatesAutoresizingMaskIntoConstraints = false
                // Above the text container: the plasma covers the word while it loads.
                textView.addSubview(view)
                NSLayoutConstraint.activate([
                    view.topAnchor.constraint(equalTo: textView.topAnchor),
                    view.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                    view.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                    view.bottomAnchor.constraint(equalTo: textView.bottomAnchor)
                ])
                punchUpPlasmaView = view
            }
            if underlineView == nil {
                let view = SyllableUnderlineView()
                view.translatesAutoresizingMaskIntoConstraints = false
                // Behind the text, so descenders and the selection draw over the line.
                textView.insertSubview(view, at: 0)
                NSLayoutConstraint.activate([
                    view.topAnchor.constraint(equalTo: textView.topAnchor),
                    view.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                    view.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
                    view.bottomAnchor.constraint(equalTo: textView.bottomAnchor)
                ])
                underlineView = view
                (textView as? LyricsUITextView)?.onWidthChange = { [weak self, weak textView] in
                    guard let self, let textView else { return }
                    self.refreshUnderlines(textView, animated: false)
                }
            }

            guard !isObservingKeyboard else { return }
            isObservingKeyboard = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(keyboardWillChangeFrame),
                name: UIResponder.keyboardWillChangeFrameNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(keyboardWillHide),
                name: UIResponder.keyboardWillHideNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(contentSizeCategoryDidChange),
                name: UIContentSizeCategory.didChangeNotification,
                object: nil
            )
        }

        func shouldApplyText(_ text: String) -> Bool {
            guard text != lastRequestedText else { return false }
            lastRequestedText = text
            defer { lastPublishedText = nil }
            // A binding echo may arrive between UIKit's edit and its delegate callback.
            return text != lastPublishedText
        }

        func updateRenderedText(_ renderedText: String, in textView: UITextView, selection: NSRange? = nil) {
            isApplyingProgrammaticUpdate = true
            defer { isApplyingProgrammaticUpdate = false }
            let selectedRange = selection ?? textView.selectedRange
            textView.text = renderedText
            // Restore the whole range only when it still fits the new text.
            if selectedRange.location >= 0,
               selectedRange.length >= 0,
               selectedRange.location <= renderedText.utf16.count,
               selectedRange.length <= renderedText.utf16.count - selectedRange.location {
                textView.selectedRange = selectedRange
            }
            resetColorsAfterProgrammaticTextChange(textView)
        }

        func shouldApplySelection(_ selection: NSRange?) -> Bool {
            guard selection != lastRequestedSelection else { return false }
            lastRequestedSelection = selection
            defer { lastPublishedSelection = nil }
            return selection != lastPublishedSelection
        }

        func shouldApplyAppearance(
            appearance: AppAppearanceStyle,
            isEditable: Bool
        ) -> Bool {
            let changed = lastAppearance != appearance
                || lastIsEditable != isEditable
            lastAppearance = appearance
            lastIsEditable = isEditable
            return changed
        }

        func shouldUpdatePlaceholder(
            text: String,
            appearance: AppAppearanceStyle,
            placeholder: String
        ) -> Bool {
            let changed = lastPlaceholderText != text
                || lastPlaceholderAppearance != appearance
                || lastPlaceholder != placeholder
            lastPlaceholderText = text
            lastPlaceholderAppearance = appearance
            lastPlaceholder = placeholder
            return changed
        }

        func shouldUpdateRewriteHighlight(
            textChanged: Bool,
            highlight: LyricsRewriteHighlight?,
            appearance: AppAppearanceStyle
        ) -> Bool {
            let changed = textChanged
                || lastRewriteHighlight != highlight
                || lastRewriteHighlightAppearance != appearance
            clearedInsertionHighlight = LyricsTextView.fadesOnClear(previous: lastRewriteHighlight, next: highlight)
            lastRewriteHighlight = highlight
            lastRewriteHighlightAppearance = appearance
            return changed
        }

        /// The update in progress removes the "Use line" mark; only that mark fades.
        private var clearedInsertionHighlight = false

        func shouldKeepCursorVisible(
            textChanged: Bool,
            selection: NSRange?,
            bottomOverlayHeight: CGFloat
        ) -> Bool {
            let changed = textChanged
                || lastSelection != selection
                || lastBottomOverlayHeight != bottomOverlayHeight
            lastSelection = selection
            lastBottomOverlayHeight = bottomOverlayHeight
            return changed
        }

        func updateColors(_ textView: UITextView) {
            guard textView.markedTextRange == nil else { return }
            let request = ColorRequest(text: textView.text, rhyme: parent.rhymeHighlightEnabled,
                                       syllables: parent.syllableColoringEnabled, appearance: parent.appearance)
            guard colorRequest != request else { return }
            let previousRequest = colorRequest
            colorRequest = request
            colorTask?.cancel()
            let foreground = UIColor(request.appearance.palette.primaryInk)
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
                      self.colorRequest == request, textView.text == request.text,
                      textView.markedTextRange == nil else { return }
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
            on textView: UITextView,
            foreground: UIColor,
            movedSpans: [Int: Int]? = nil,
            animated: Bool = true
        ) {
            appliedColorSpans = spans
            appliedForeground = foreground
            appliedColorText = text
            Self.applyColors(
                spans,
                to: textView,
                foreground: foreground,
                sectionLabelForeground: UIColor(parent.appearance.palette.secondaryInk)
            )
            refreshUnderlines(textView, movedSpans: movedSpans, animated: animated)
        }

        func refreshUnderlines(_ textView: UITextView, movedSpans: [Int: Int]? = nil, animated: Bool) {
            // Measuring touches neither the storage nor the selection, so the
            // lines follow marked text too; the analysis waits for the commit.
            underlineView?.update(
                Self.underlineSegments(for: appliedColorSpans, in: textView),
                movedLocations: movedSpans,
                animated: animated
            )
        }

        func resetColorsAfterProgrammaticTextChange(_ textView: UITextView) {
            let foreground = UIColor(parent.appearance.palette.primaryInk)
            installColors([], for: textView.text, on: textView, foreground: foreground, animated: false)
        }

        /// Moves the spans with the user's edit before the debounced analysis
        /// replaces them: a deletion shortens the span it touches, letters typed
        /// into or against a word lengthen it, and any other insertion splits it.
        private func reconcileColorsAfterEdit(_ textView: UITextView) {
            defer { pendingColorEdit = nil }
            let text: String = textView.text
            guard let source = appliedColorText, let foreground = appliedForeground, source != text else { return }
            guard !Self.skipsEditReconciliation(
                appliedSpans: appliedColorSpans,
                rhymeEnabled: parent.rhymeHighlightEnabled,
                syllablesEnabled: parent.syllableColoringEnabled,
                hasMarkedText: textView.markedTextRange != nil
            ) else { return }
            let moved = Self.spansAfterEdit(appliedColorSpans, source: source, pending: pendingColorEdit, text: text)
            installColors(moved.spans, for: text, on: textView, foreground: foreground, movedSpans: moved.locations)
        }

        /// Word colours and section header ink (`applyRenderingColors`), then a redraw.
        static func applyColors(
            _ spans: [LyricsColorSpan],
            to textView: UITextView,
            foreground: UIColor,
            sectionLabelForeground: UIColor? = nil
        ) {
            guard let layout = textView.textLayoutManager else { return }
            Self.applyRenderingColors(
                spans,
                text: textView.text ?? "",
                storageLength: textView.textStorage.length,
                layout: layout,
                foreground: foreground,
                sectionLabelForeground: sectionLabelForeground
            )
            textView.setNeedsDisplay()
        }

        /// One line per laid-out fragment of each underlined span, where the
        /// font's own underline would sit. Only the frames are measured here;
        /// the spans are not re-analysed.
        static func underlineSegments(for spans: [LyricsColorSpan], in textView: UITextView) -> [SyllableUnderlineView.Segment] {
            underlineSegments(
                for: spans,
                layout: textView.textLayoutManager,
                storage: textView.textStorage,
                font: textView.font ?? UIFont.systemFont(ofSize: UIFont.systemFontSize),
                origin: CGPoint(x: textView.textContainerInset.left, y: textView.textContainerInset.top)
            )
        }

        func updatePlaceholder(_ textView: UITextView, text: String) {
            if placeholderLabel == nil {
                let label = UILabel()
                label.text = parent.placeholder
                label.font = textView.font
                // The coordinator applies the same already-scaled font to both views.
                // Automatic label scaling would use its current trait collection and
                // can temporarily diverge from the notification's new category.
                label.adjustsFontForContentSizeCategory = false
                // Wrap rather than run off the trailing edge at larger text sizes.
                label.numberOfLines = 0
                label.translatesAutoresizingMaskIntoConstraints = false
                textView.addSubview(label)
                NSLayoutConstraint.activate([
                    label.topAnchor.constraint(equalTo: textView.topAnchor),
                    label.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                    label.widthAnchor.constraint(lessThanOrEqualTo: textView.widthAnchor)
                ])
                placeholderLabel = label
            }
            placeholderLabel?.text = parent.placeholder
            placeholderLabel?.textColor = UIColor(parent.appearance.palette.placeholder)
            placeholderLabel?.isHidden = !text.isEmpty
        }

        func updateTypography(
            _ textView: UITextView,
            contentSizeCategory: UIContentSizeCategory? = nil
        ) {
            LyricsTextView.configureTypography(textView, contentSizeCategory: contentSizeCategory)
            placeholderLabel?.adjustsFontForContentSizeCategory = false
            placeholderLabel?.font = textView.font
            textView.invalidateIntrinsicContentSize()
            refreshUnderlines(textView, animated: false)
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isApplyingProgrammaticUpdate else { return }
            reconcileColorsAfterEdit(textView)
            lastPublishedSelection = textView.selectedRange
            lastPublishedText = textView.text
            parent.text = textView.text
            parent.onCursorChange(textView.selectedRange.location)
            parent.onSelectionChange?(textView.selectedRange)
            updatePlaceholder(textView, text: textView.text)
            // Invalidate intrinsic content size so SwiftUI resizes
            textView.invalidateIntrinsicContentSize()
            scheduleKeepCursorVisible()
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            pendingColorEdit = (textView.text, range, text)
            return true
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            // UIKit also fires this for programmatic resets (e.g. assigning
            // .text clamps the selection to {0,0} before first focus). Only
            // user-driven changes may move the app-level cursor — otherwise a
            // background reset clobbers seeded or restored cursor state.
            guard textView.isFirstResponder, !isApplyingProgrammaticUpdate else { return }
            lastPublishedSelection = textView.selectedRange
            parent.onCursorChange(textView.selectedRange.location)
            parent.onSelectionChange?(textView.selectedRange)
            scheduleKeepCursorVisible()
        }

        func updateRewriteHighlight(_ textView: UITextView, highlight: LyricsRewriteHighlight?, animation: Animation? = nil) {
            guard let rewriteHighlightView else { return }
            guard let highlight, highlight.range.length > 0 else {
                rewriteHighlightView.clear(animation: clearedInsertionHighlight ? animation : nil)
                punchUpPlasmaView?.clear()
                return
            }

            DispatchQueue.main.async { [weak textView, weak rewriteHighlightView] in
                guard let textView, let rewriteHighlightView, self.lastRewriteHighlight == highlight else { return }
                let rects = self.highlightRects(in: textView, range: highlight.range)
                let palette = self.parent.appearance.palette
                rewriteHighlightView.configure(
                    rects: rects,
                    // Punch Up swaps Gradient Floor for the plasma above the text.
                    isLoading: highlight.isLoading && !highlight.isPunchUp,
                    colors: RewriteHighlightColors.forHighlight(highlight, palette: palette)
                )
                if let plasma = self.punchUpPlasmaView {
                    // The text view can add its own subviews later; keep the plasma on top.
                    textView.bringSubviewToFront(plasma)
                    plasma.configure(
                        rects: rects,
                        isLoading: highlight.isLoading,
                        isPunchUp: highlight.isPunchUp,
                        isError: highlight.isError,
                        revealID: highlight.revealID,
                        isDark: palette.isDark
                    )
                }
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.onEditingChange?(true)
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.onEditingChange?(false)
        }

        @objc private func keyboardWillChangeFrame(_ notification: Notification) {
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
                return
            }

            keyboardFrameInScreen = frame
            let screenHeight = textView?.window?.windowScene?.screen.bounds.height ?? frame.maxY
            isKeyboardVisible = frame.minY < screenHeight
            scheduleKeepCursorVisible(animated: true)
        }

        @objc private func keyboardWillHide(_ notification: Notification) {
            isKeyboardVisible = false
            keyboardFrameInScreen = .zero
        }

        @objc private func contentSizeCategoryDidChange(_ notification: Notification) {
            guard let textView else { return }
            let category = notification.userInfo?[UIContentSizeCategory.newValueUserInfoKey]
                as? UIContentSizeCategory
            updateTypography(textView, contentSizeCategory: category)
        }

        func scheduleKeepCursorVisible(animated: Bool = false) {
            guard let textView else { return }

            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView else { return }
                self.keepCursorVisible(textView, animated: animated)
            }
        }

        private func keepCursorVisible(_ textView: UITextView, animated: Bool) {
            guard textView.isFirstResponder else { return }
            guard isKeyboardVisible || parent.bottomOverlayHeight > 0 || textView.selectedRange.length > 0 else { return }
            guard let scrollView = parentScrollView(for: textView) else { return }
            guard let selectedTextRange = textView.selectedTextRange else { return }

            textView.layoutIfNeeded()
            scrollView.layoutIfNeeded()

            let selectedRectInTextView = selectedTextRect(in: textView, selectedTextRange: selectedTextRange)
            let selectedRectInScrollView = textView.convert(selectedRectInTextView, to: scrollView)
            let visibleHeight = visibleHeightAboveKeyboard(in: scrollView)
            let lineHeight = textView.font?.lineHeight ?? 24
            let isRangeSelection = textView.selectedRange.length > 0
            let minSelectionTop: CGFloat = isRangeSelection ? 104 : 64
            let selectionBottomClearance: CGFloat = isRangeSelection ? 20 : 12
            let maxSelectionBottom = max(
                minSelectionTop + lineHeight,
                visibleHeight - selectionBottomClearance
            )

            let minAllowedOffset = selectedRectInScrollView.maxY - maxSelectionBottom
            let maxAllowedOffset = selectedRectInScrollView.minY - minSelectionTop
            let allowedLowerOffset = min(minAllowedOffset, maxAllowedOffset)
            let allowedUpperOffset = max(minAllowedOffset, maxAllowedOffset)
            let clampedOffset = scrollView.contentOffset.y.clamped(to: allowedLowerOffset...allowedUpperOffset)
            let minContentOffset = -scrollView.adjustedContentInset.top
            let maxContentOffset = max(
                minContentOffset,
                scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
            )
            let boundedOffset = clampedOffset.clamped(to: minContentOffset...maxContentOffset)

            guard abs(boundedOffset - scrollView.contentOffset.y) > 0.5 else { return }
            scrollView.setContentOffset(
                CGPoint(x: scrollView.contentOffset.x, y: boundedOffset),
                animated: animated && !UIAccessibility.isReduceMotionEnabled
            )
        }

        private func selectedTextRect(in textView: UITextView, selectedTextRange: UITextRange) -> CGRect {
            guard textView.selectedRange.length > 0 else {
                return textView.caretRect(for: selectedTextRange.start)
            }

            let rects = textView.selectionRects(for: selectedTextRange)
                .map(\.rect)
                .filter { rect in
                    !rect.isNull &&
                        !rect.isEmpty &&
                        rect.origin.x.isFinite &&
                        rect.origin.y.isFinite &&
                        rect.size.width.isFinite &&
                        rect.size.height.isFinite
                }
            guard let first = rects.first else {
                return textView.caretRect(for: selectedTextRange.start)
            }

            return rects.dropFirst().reduce(first) { partial, rect in
                partial.union(rect)
            }
        }

        private func parentScrollView(for view: UIView) -> UIScrollView? {
            var superview = view.superview
            while let current = superview {
                if let scrollView = current as? UIScrollView {
                    return scrollView
                }
                superview = current.superview
            }

            return nil
        }

        private func visibleHeightAboveKeyboard(in scrollView: UIScrollView) -> CGFloat {
            let insetAdjustedHeight = scrollView.bounds.height
                - scrollView.adjustedContentInset.top
                - scrollView.adjustedContentInset.bottom

            guard isKeyboardVisible, let window = scrollView.window else {
                return max(0, insetAdjustedHeight - parent.bottomOverlayHeight)
            }

            let keyboardFrameInWindow = window.convert(keyboardFrameInScreen, from: nil)
            let scrollFrameInWindow = scrollView.convert(scrollView.bounds, to: window)
            let keyboardOverlap = max(0, scrollFrameInWindow.maxY - keyboardFrameInWindow.minY)

            return max(0, insetAdjustedHeight - keyboardOverlap - parent.bottomOverlayHeight)
        }

        private func highlightRects(in textView: UITextView, range: NSRange) -> [CGRect] {
            let nsText = textView.text as NSString
            guard range.location >= 0, range.location + range.length <= nsText.length else {
                return []
            }

            guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else { return [] }
            let rects = textView.selectionRects(for: textRange).map { $0.rect.insetBy(dx: -3, dy: -2) }
            return rects
        }
    }
}

/// Draws the rewrite and insertion highlight: a rounded tint and a 1pt border
/// around the affected glyph rects. It is static by design; the rewrite bar
/// at the bottom of the editor carries the loading state.
final class RewriteHighlightOverlayView: UIView {
    private(set) var rects: [CGRect] = []
    private(set) var isLoading = false
    private(set) var colors: RewriteHighlightColors?
    private(set) var progress: CGFloat = RewriteGradientFloorMotion.stableProgress

    /// Injectable for deterministic Reduce Motion tests.
    var reduceMotionProvider: () -> Bool = { UIAccessibility.isReduceMotionEnabled }

    /// True while a display link is actively advancing the Gradient Floor loop.
    var isAnimatingFloor: Bool { displayLink != nil }

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var reduceMotionObserver: NSObjectProtocol?
    private var rectsDirtyBounds: CGRect = .null

    /// Counts configurations so a fade's completion never erases a highlight
    /// that replaced it meanwhile.
    private var generation = 0

    /// Runs the fade. Tests inject a driver that hands the changes and the
    /// completion back, so the fade's states can be checked without a clock.
    typealias FadeDriver = (_ animation: Animation, _ changes: @escaping () -> Void, _ completion: @escaping () -> Void) -> Void
    var fadeDriver: FadeDriver = { animation, changes, completion in
        UIView.animate(animation, changes: changes, completion: completion)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        reduceMotionObserver = NotificationCenter.default.addObserver(
            forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncDisplayLink()
                self?.invalidateHighlightBounds()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        displayLink?.invalidate()
        if let observer = reduceMotionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        syncDisplayLink()
    }

    func configure(rects: [CGRect], isLoading: Bool, colors: RewriteHighlightColors?) {
        // A new highlight cancels a fade in progress.
        generation += 1
        layer.removeAllAnimations()
        alpha = 1
        let previousBounds = rectsDirtyBounds
        let wasLoading = self.isLoading
        self.rects = rects
        self.rectsDirtyBounds = rects.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -2, dy: -2)
        self.isLoading = isLoading
        self.colors = colors
        if !isLoading || !wasLoading {
            progress = RewriteGradientFloorMotion.stableProgress
        }
        syncDisplayLink()
        let combined = previousBounds.union(rectsDirtyBounds)
        if combined.isNull {
            setNeedsDisplay()
        } else {
            setNeedsDisplay(combined)
        }
    }

    /// Clears the mark: in one frame, or, with the transaction's animation
    /// (the "Use line" mark dries on `Motion.settle`), by fading its alpha on
    /// that very animation and removing the rects when the fade completes.
    func clear(animation: Animation?) {
        guard let animation, !rects.isEmpty, alpha > 0 else {
            configure(rects: [], isLoading: false, colors: nil)
            return
        }
        isLoading = false
        stopDisplayLink()
        generation += 1
        let fading = generation
        fadeDriver(animation, { [weak self] in
            self?.alpha = 0
        }, { [weak self] in
            guard let self, self.generation == fading else { return }
            self.configure(rects: [], isLoading: false, colors: nil)
        })
    }

    private func syncDisplayLink() {
        let shouldAnimate = isLoading && !rects.isEmpty && window != nil && !reduceMotionProvider()
        if shouldAnimate {
            guard displayLink == nil else { return }
            lastTimestamp = nil
            let proxy = WeakDisplayLinkProxy { [weak self] link in
                self?.stepDisplayLink(link)
            }
            let link = CADisplayLink(target: proxy, selector: #selector(WeakDisplayLinkProxy.tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else {
            stopDisplayLink()
            if isLoading {
                progress = RewriteGradientFloorMotion.stableProgress
            }
        }
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = nil
    }

    private func invalidateHighlightBounds() {
        if !rectsDirtyBounds.isNull {
            setNeedsDisplay(rectsDirtyBounds)
        }
    }

    private func stepDisplayLink(_ link: CADisplayLink) {
        if let last = lastTimestamp {
            let dt = min(max(link.timestamp - last, 0), 0.1)
            progress = RewriteGradientFloorMotion.advancedProgress(from: progress, elapsed: dt)
        }
        lastTimestamp = link.timestamp
        invalidateHighlightBounds()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let colors, !rects.isEmpty else { return }
        let intensity = RewriteGradientFloorMotion.intensity(isDark: colors.isDark, overlaysText: false)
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
/// It never takes touches, runs a display link only while the plasma moves, and
/// clears at once on error, cancel, apply, or Focus mode. Reduce Motion shows a
/// static tint while loading and reveals the word instantly.
final class PunchUpPlasmaOverlayView: UIView {
    private(set) var rects: [CGRect] = []
    private(set) var timeline = PunchUpPlasmaMotion.Timeline()
    private(set) var isDark = false

    /// Injectable for deterministic Reduce Motion tests.
    var reduceMotionProvider: () -> Bool = { UIAccessibility.isReduceMotionEnabled }

    /// True while a display link is advancing the plasma.
    var isAnimating: Bool { displayLink != nil }

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var reduceMotionObserver: NSObjectProtocol?
    private var dirtyBounds: CGRect = .null
    private var lastApplied: (isLoading: Bool, isPunchUp: Bool, isError: Bool, revealID: Int)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        reduceMotionObserver = NotificationCenter.default.addObserver(
            forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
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
        displayLink?.invalidate()
        if let observer = reduceMotionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        syncDisplayLink()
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
        syncDisplayLink()
        invalidate(previousBounds.union(dirtyBounds))
    }

    /// Drops the plasma in one frame and stops the display link.
    func clear() {
        let previousBounds = dirtyBounds
        rects = []
        dirtyBounds = .null
        lastApplied = nil
        timeline.reset()
        stopDisplayLink()
        invalidate(previousBounds)
    }

    private static func dirtyBounds(of rects: [CGRect]) -> CGRect {
        let margin = PunchUpPlasmaMotion.wispOutset + 4
        return rects.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -margin, dy: -margin)
    }

    private func invalidate(_ bounds: CGRect) {
        if bounds.isNull {
            setNeedsDisplay()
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
        syncDisplayLink()
        invalidate(dirtyBounds)
    }

    private func syncDisplayLink() {
        if timeline.isAnimating, !rects.isEmpty, window != nil {
            guard displayLink == nil else { return }
            lastTimestamp = nil
            let proxy = WeakDisplayLinkProxy { [weak self] link in
                self?.step(link)
            }
            let link = CADisplayLink(target: proxy, selector: #selector(WeakDisplayLinkProxy.tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else {
            stopDisplayLink()
        }
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = nil
    }

    private func step(_ link: CADisplayLink) {
        if let last = lastTimestamp {
            timeline.advance(by: min(max(link.timestamp - last, 0), 0.1))
        }
        lastTimestamp = link.timestamp
        if !timeline.isAnimating {
            // The emerge finished: draw the last (empty) frame and stop ticking.
            stopDisplayLink()
        }
        invalidate(dirtyBounds)
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), !rects.isEmpty, let frame = timeline.frame else { return }
        PunchUpPlasmaRenderer.draw(
            in: context,
            rects: rects,
            cornerRadius: RhymeAITokens.Radius.xs,
            frame: frame,
            isDark: isDark
        )
    }
}

private final class WeakDisplayLinkProxy: NSObject {
    private let handler: @MainActor (CADisplayLink) -> Void

    init(handler: @escaping @MainActor (CADisplayLink) -> Void) {
        self.handler = handler
    }

    @objc @MainActor func tick(_ link: CADisplayLink) {
        handler(link)
    }
}

private extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}
#endif
