import CoreGraphics
import SwiftUI
import Testing
@testable import Writers_Block
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct RewriteGradientFloorTests {
    @Test
    func gradientFloorLoopEndpointsMatch() {
        let start = RewriteGradientFloorMotion.frame(progress: 0)
        let end = RewriteGradientFloorMotion.frame(progress: 1)

        #expect(abs(start.primary.centerX - end.primary.centerX) < 0.0001)
        #expect(abs(start.primary.radiusX - end.primary.radiusX) < 0.0001)
        #expect(abs(start.secondary.centerX - end.secondary.centerX) < 0.0001)
        #expect(abs(start.secondary.radiusY - end.secondary.radiusY) < 0.0001)
    }

    @Test
    func twoFloorLobesDriftAndMorphDistinctly() {
        let quarter = RewriteGradientFloorMotion.frame(progress: 0.25)
        let threeQuarter = RewriteGradientFloorMotion.frame(progress: 0.75)

        #expect(abs(quarter.primary.centerX - threeQuarter.primary.centerX) > 0.3)
        #expect(abs(quarter.primary.centerX - quarter.secondary.centerX) > 0.15)
        #expect(quarter.primary.centerY > 1.0 && quarter.secondary.centerY > 1.0)
    }

    @Test
    func wallClockElapsedTimeDrivesThreeSecondLoop() {
        let halfway = RewriteGradientFloorMotion.advancedProgress(from: 0, elapsed: 1.5)
        let looped = RewriteGradientFloorMotion.advancedProgress(from: halfway, elapsed: 1.5)

        #expect(abs(halfway - 0.5) < 0.0001)
        #expect(abs(looped) < 0.0001)
    }

    @Test
    func gradientFloorRendererPaintsBrighterAlongBottomFloorThanTop() throws {
        let width = 120
        let height = 32
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))

        // Flip to match UIKit / flipped NSView coordinates (y = 0 at top, y = height at bottom floor).
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        let clear = CGColor(colorSpace: colorSpace, components: [0, 0, 0, 0])!
        RewriteGradientFloorRenderer.draw(
            in: context,
            rects: [CGRect(x: 0, y: 0, width: width, height: height)],
            cornerRadius: 6,
            fill: clear,
            stroke: clear,
            isLoading: true,
            progress: RewriteGradientFloorMotion.stableProgress,
            intensity: RewriteGradientFloorMotion.lightIntensity
        )

        func rowAlphaMean(_ y: Int) -> Double {
            var sum = 0.0
            for x in 10..<(width - 10) {
                sum += Double(pixels[(y * width + x) * 4 + 3])
            }
            return sum / Double(width - 20)
        }

        let floorRow = rowAlphaMean(height - 3)
        let topRow = rowAlphaMean(2)
        #expect(floorRow > 40)
        #expect(floorRow > topRow * 2.0)
    }

    #if canImport(UIKit)
    @Test @MainActor
    func selectedPhraseGeometrySpansTheRequestedGlyphs() {
        let text = "[Verse]\nyellow music\nfollow music\nmellow music"
        let textStorage = NSTextStorage(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 16)
        ])
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: CGSize(width: 320, height: 1_000))
        textContainer.lineFragmentPadding = 0
        textStorage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(textContainer)

        let characterRange = (text as NSString).range(of: "yellow music")
        let rects = RewriteHighlightGeometry.enclosingRects(
            layoutManager: layoutManager,
            textContainer: textContainer,
            characterRange: characterRange,
            textContainerInset: .zero
        )

        #expect(rects.count == 1)
        #expect(rects[0].width > 80)
        #expect(rects[0].minY > 10)
    }

    @Test @MainActor
    func highlightOverlayFollowsTheTextViewBounds() {
        let textView = UITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        let overlay = UIView()

        RewriteHighlightOverlayLayout.install(overlay, in: textView)
        textView.bounds.size = CGSize(width: 360, height: 240)
        textView.layoutIfNeeded()

        #expect(overlay.frame == textView.bounds)
    }

    @Test @MainActor
    func loadingHighlightAnimatesFloorOnlyWhenLoadingWithoutReduceMotion() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 180))
        let textView = UITextView(frame: window.bounds)
        let overlay = RewriteHighlightOverlayView(frame: textView.bounds)
        var reduceMotion = false
        overlay.reduceMotionProvider = { reduceMotion }
        window.addSubview(textView)
        RewriteHighlightOverlayLayout.install(overlay, in: textView)

        let rect = [CGRect(x: 10, y: 10, width: 120, height: 24)]
        let colors = RewriteHighlightColors.pending(palette: AppAppearanceStyle.ink.palette)

        overlay.configure(rects: rect, isLoading: true, colors: colors)
        #expect(overlay.isAnimatingFloor)
        #expect(overlay.colors == colors)

        // Stopping loading stops the display link immediately.
        overlay.configure(rects: rect, isLoading: false, colors: colors)
        #expect(!overlay.isAnimatingFloor)

        // Reduce Motion holds the calm static frame with no display link.
        reduceMotion = true
        overlay.configure(rects: rect, isLoading: true, colors: colors)
        #expect(!overlay.isAnimatingFloor)
        #expect(overlay.progress == RewriteGradientFloorMotion.stableProgress)

        // Animated clear clears isLoading immediately so mid-fade window/accessibility
        // notifications cannot restart the display link.
        reduceMotion = false
        overlay.configure(rects: rect, isLoading: true, colors: colors)
        #expect(overlay.isAnimatingFloor)
        var heldCompletion: (() -> Void)?
        overlay.fadeDriver = { _, changes, completion in
            changes()
            heldCompletion = completion
        }
        overlay.clear(animation: .easeOut(duration: 0.2))
        #expect(!overlay.isLoading)
        #expect(!overlay.isAnimatingFloor)
        overlay.didMoveToWindow()
        #expect(!overlay.isAnimatingFloor)
        heldCompletion?()
    }

    @Test @MainActor
    func pendingRewriteUsesTheAppearanceSelectionAndOutline() {
        for style in [AppAppearanceStyle.ink, .paper, .graphite] {
            let palette = style.palette
            let pending = RewriteHighlightColors.pending(palette: palette)
            #expect(pending.fill == UIColor(palette.selectionTint).withAlphaComponent(RewriteHighlightColors.pendingFillOpacity))
            #expect(pending.stroke == UIColor(palette.outlineStrong).withAlphaComponent(RewriteHighlightColors.pendingStrokeOpacity))
            #expect(pending.isDark == (style == .graphite))

            let failed = RewriteHighlightColors.error(palette: palette)
            #expect(failed.fill == UIColor(palette.error).withAlphaComponent(RewriteHighlightColors.errorFillOpacity))
        }
    }

    @Test @MainActor
    func highlightKindPicksItsColours() {
        let palette = AppAppearanceStyle.ink.palette
        let loading = LyricsRewriteHighlight(range: NSRange(location: 0, length: 4), isLoading: true, isError: false, isInsertion: false)
        let failed = LyricsRewriteHighlight(range: NSRange(location: 0, length: 4), isLoading: false, isError: true, isInsertion: false)
        let inserted = LyricsRewriteHighlight(range: NSRange(location: 0, length: 4), isLoading: false, isError: false, isInsertion: true)

        #expect(RewriteHighlightColors.forHighlight(loading, palette: palette) == .pending(palette: palette))
        #expect(RewriteHighlightColors.forHighlight(failed, palette: palette) == .error(palette: palette))
        #expect(RewriteHighlightColors.forHighlight(inserted, palette: palette) == .insertion(palette: palette))
    }

    @Test @MainActor
    func malformedSelectionRangeDoesNotOverflow() {
        let textStorage = NSTextStorage(string: "short")
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: CGSize(width: 320, height: 180))
        textStorage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(textContainer)

        let rects = RewriteHighlightGeometry.enclosingRects(
            layoutManager: layoutManager,
            textContainer: textContainer,
            characterRange: NSRange(location: Int.max - 2, length: 10),
            textContainerInset: .zero
        )

        #expect(rects.isEmpty)
    }
    #elseif canImport(AppKit)
    @Test @MainActor
    func macOverlayStopsFloorTimerWhenIdleOrReducedMotion() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 180),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let overlay = RewriteHighlightOverlayView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))
        var reduceMotion = false
        overlay.reduceMotionProvider = { reduceMotion }
        window.contentView?.addSubview(overlay)

        let rect = [CGRect(x: 10, y: 10, width: 120, height: 24)]
        let colors = RewriteHighlightColors.pending(palette: AppAppearanceStyle.graphite.palette)

        overlay.configure(rects: rect, isLoading: true, colors: colors)
        #expect(overlay.isAnimatingFloor)

        overlay.configure(rects: rect, isLoading: false, colors: colors)
        #expect(!overlay.isAnimatingFloor)

        reduceMotion = true
        overlay.configure(rects: rect, isLoading: true, colors: colors)
        #expect(!overlay.isAnimatingFloor)
        #expect(overlay.progress == RewriteGradientFloorMotion.stableProgress)
    }
    #endif
}
