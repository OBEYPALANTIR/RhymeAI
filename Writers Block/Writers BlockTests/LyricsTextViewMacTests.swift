#if os(macOS)
import AppKit
import Combine
import SwiftUI
import Testing
@testable import Writers_Block

@MainActor
struct LyricsTextViewMacTests {
    @Test(arguments: [false, true])
    func liveAppearanceRecolorsTheExistingHighlight(insertion: Bool) async throws {
        let fixture = Fixture(text: "city lights")
        let range = NSRange(location: 0, length: 4)
        let highlight = LyricsRewriteHighlight(range: range, isLoading: !insertion, isError: false, isInsertion: insertion)
        let host = try HostedEditor(fixture, highlight: highlight)
        let overlay = try #require(host.textView.subviews.compactMap { $0 as? RewriteHighlightOverlayView }.first)
        for appearance in [AppAppearanceStyle.paper, .graphite, .ink] {
            fixture.appearance = appearance
            let expected = RewriteHighlightColors.forHighlight(highlight, palette: appearance.palette)
            #expect(await waitFor { host.layout(); return overlay.colors == expected && !overlay.rects.isEmpty })
            #expect(overlay.isLoading == !insertion)
        }
    }

    @Test func textSizeControlsUpdateTheLiveEditorAndItsLayout() async throws {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: MacEditorFontScale.storageKey)
        defer { defaults.set(previous, forKey: MacEditorFontScale.storageKey) }
        MacEditorFontScale.reset()
        let host = try HostedEditor(Fixture(text: "first line\nsecond line\nthird line"))
        #expect(MacEditorFontScale.isDefault)
        #expect(host.textView.font?.pointSize == 16)
        let layout = try #require(host.textView.textLayoutManager)
        layout.ensureLayout(for: layout.documentRange)
        let defaultHeight = layout.usageBoundsForTextContainer.height

        MacEditorFontScale.zoomIn()
        #expect(MacEditorFontScale.currentSize == 18)
        #expect(await waitFor { host.layout(); return host.textView.font?.pointSize == 18 })
        #expect((host.textView.typingAttributes[.font] as? NSFont)?.pointSize == 18)
        let storedFont = host.textView.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(storedFont?.pointSize == 18)
        layout.ensureLayout(for: layout.documentRange)
        #expect(layout.usageBoundsForTextContainer.height > defaultHeight)

        MacEditorFontScale.currentSize = 60
        MacEditorFontScale.zoomIn()
        #expect(MacEditorFontScale.currentSize == 32)
        #expect(!MacEditorFontScale.canZoomIn)
        MacEditorFontScale.currentSize = 1
        MacEditorFontScale.zoomOut()
        #expect(MacEditorFontScale.currentSize == 12)
        #expect(!MacEditorFontScale.canZoomOut)
        MacEditorFontScale.reset()
        #expect(MacEditorFontScale.isDefault)
        #expect(await waitFor { host.layout(); return host.textView.font?.pointSize == 16 })
    }

    @Test func markedTextStaysLocalUntilTheCommitPublishesOneHistoryEdit() async throws {
        let fixture = Fixture(text: "the ")
        let host = try HostedEditor(fixture)
        let textView = host.textView
        let automaticRange = NSRange(location: NSNotFound, length: 0)
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        textView.setMarkedText("n", selectedRange: NSRange(location: 1, length: 0), replacementRange: automaticRange)
        try #require(textView.hasMarkedText())
        #expect(textView.string == "the n")

        fixture.displayText = "programmatic preview"
        fixture.appearance = .graphite
        // Let the changed representable reach the text view during composition.
        try await Task.sleep(for: .milliseconds(50))
        host.layout()
        #expect(textView.string == "the n")
        fixture.displayText = nil
        textView.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: automaticRange)
        #expect(fixture.model.lyrics == "the ")
        #expect(!fixture.model.canUndoLyrics)
        #expect(fixture.publications.isEmpty)

        textView.insertText("你", replacementRange: automaticRange)
        #expect(!textView.hasMarkedText())
        #expect(textView.string == "the 你")
        #expect(fixture.publications == ["the 你"])
        #expect(fixture.model.canUndoLyrics)
        fixture.model.undoLyrics()
        #expect(fixture.model.lyrics == "the ")
    }

    @Test func replacingEditorTextReappliesRhymeColorsAndSyllableUnderlines() async throws {
        let fixture = Fixture(text: "I write tonight\nUnder the light")
        let host = try HostedEditor(fixture, guides: true)
        let view = host.textView
        let coordinator = try #require(view.delegate as? LyricsTextView.Coordinator)
        let original = (fixture.model.lyrics as NSString).range(of: "tonight")
        #expect(await waitFor {
            host.layout()
            return coordinator.underlineView?.segments.contains { $0.location == original.location } == true
        })
        fixture.displayText = "Far from tonight\nUnder the light"
        let updated = try #require(fixture.displayText)
        let word = (updated as NSString).range(of: "tonight")
        #expect(await waitFor {
            host.layout()
            return view.string == updated && coordinator.underlineView?.segments.contains { $0.location == word.location } == true
        })

        let span = try #require(coordinator.appliedColorSpans.first { $0.range == word })
        let layout = try #require(view.textLayoutManager)
        let content = try #require(layout.textContentManager)
        let location = try #require(content.location(content.documentRange.location, offsetBy: word.location))
        var renderedColor: NSColor?
        layout.enumerateRenderingAttributes(from: location, reverse: false) { _, attributes, _ in
            renderedColor = attributes[.foregroundColor] as? NSColor
            return false
        }
        #expect(renderedColor == NSColor(try #require(span.foreground)))
        #expect(renderedColor != NSColor(fixture.appearance.palette.primaryInk))
        #expect(fixture.publications.isEmpty)
    }

    @Test(arguments: [false, true])
    func deletingCustomGGUFRemovesOnlyThatInstall(selected: Bool) async throws {
        let suite = "gguf-custom-delete-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let source = root.appendingPathComponent("Fixture.gguf")
        let header = Data([0x47, 0x47, 0x55, 0x46, 3] + Array(repeating: 0, count: 19))
        try header.write(to: source)
        let directory = root.appendingPathComponent("models")
        let manager = GGUFDownloadManager(configuration: .ephemeral, modelsRoot: directory, defaults: defaults)
        try #require(await waitFor { !manager.isRestoringDownloads })
        try #require(await manager.importCustomModel(from: source))
        let kept = try #require(GGUFCustomModelRegistry.models(defaults: defaults).first)
        try #require(await manager.importCustomModel(from: source))
        let removed = try #require(GGUFCustomModelRegistry.models(defaults: defaults).first { $0 != kept })
        if !selected { try #require(manager.selectCustom(kept)) }
        let staging = directory.appendingPathComponent("\(removed.fileName).import")
        try header.write(to: staging)
        #expect(manager.installedModelFiles == [kept.fileName, removed.fileName])

        await manager.deleteCustom(removed)

        #expect(manager.errorMessage == nil)
        #expect(manager.deletingModelFileName == nil)
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(removed.fileName).path))
        #expect(GGUFCustomModelRegistry.models(defaults: defaults) == [kept])
        #expect(manager.installedModelFiles == [kept.fileName])
        #expect(manager.selectedModelFileName == (selected ? nil : kept.fileName))
        #expect(GGUFModelSelection.currentFileName(defaults: defaults) == (selected ? nil : kept.fileName))
    }

    private func waitFor(_ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() {
            guard ContinuousClock.now < deadline, !Task.isCancelled else { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    private final class Fixture: ObservableObject {
        @Published var appearance = AppAppearanceStyle.paper
        @Published var displayText: String?
        let model = EditorViewModel(keychainStore: InMemoryKeychainStore())
        var publications: [String] = []

        init(text: String) { model.lyrics = text }
    }

    private struct Editor: View {
        @ObservedObject var fixture: Fixture
        @ObservedObject var model: EditorViewModel
        var highlight: LyricsRewriteHighlight?
        var guides: Bool

        var body: some View {
            LyricsTextView(
                text: Binding(get: { model.lyrics }, set: {
                    fixture.publications.append($0)
                    model.onLyricsChanged($0)
                }),
                displayText: fixture.displayText,
                rewriteHighlight: highlight?.isInsertion == false ? highlight : nil,
                insertionHighlight: highlight?.isInsertion == true ? highlight?.range : nil,
                onCursorChange: { _ in },
                rhymeHighlightEnabled: guides,
                syllableColoringEnabled: guides
            )
            .environment(\.appAppearanceStyle, fixture.appearance)
            .environmentObject(model)
        }
    }

    private final class HostedEditor {
        let textView: LyricsNSTextView
        private let window: NSWindow

        init(_ fixture: Fixture, highlight: LyricsRewriteHighlight? = nil, guides: Bool = false) throws {
            let host = NSHostingView(rootView: Editor(fixture: fixture, model: fixture.model, highlight: highlight, guides: guides))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 240), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            self.window = window
            textView = try #require(Self.findEditor(in: host))
        }

        func layout() { window.contentView?.layoutSubtreeIfNeeded() }

        private static func findEditor(in view: NSView) -> LyricsNSTextView? {
            if let editor = view as? LyricsNSTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
    }
}
#endif
