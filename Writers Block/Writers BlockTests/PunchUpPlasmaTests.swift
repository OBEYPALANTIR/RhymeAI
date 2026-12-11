import CoreGraphics
import Foundation
import Testing
@testable import Writers_Block
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct PunchUpPlasmaTests {
    typealias Motion = PunchUpPlasmaMotion

    private func loading(reduceMotion: Bool = false, revealID: Int = 0) -> Motion.Timeline {
        var timeline = Motion.Timeline()
        timeline.apply(isLoading: true, isPunchUp: true, revealID: revealID, reduceMotion: reduceMotion)
        return timeline
    }

    // MARK: Palette and loop

    @Test func paletteIsTheSixRainbowStops() {
        #expect(Motion.palette.map(\.hex) == [0x00D4FF, 0x2979FF, 0x9D4EDD, 0xFF006E, 0xFF7700, 0xFFD166])
    }

    @Test func timingsMatchTheSpec() {
        #expect(Motion.loopDuration == 2.4)
        #expect(Motion.consumeDuration == 0.38)
        #expect(Motion.emergeDuration == 0.48)
    }

    @Test func churnLoopEndpointsMatch() {
        let start = Motion.frame(coverage: 1, emerge: 0, loopProgress: 0)
        let end = Motion.frame(coverage: 1, emerge: 0, loopProgress: 1)
        for (a, b) in zip(start.lobes, end.lobes) {
            #expect(abs(a.centerX - b.centerX) < 0.0001)
            #expect(abs(a.centerY - b.centerY) < 0.0001)
            #expect(abs(a.radiusX - b.radiusX) < 0.0001)
        }
        #expect(start.lobes.count == Motion.lobeCount)
    }

    @Test func wallClockElapsedTimeDrivesTheLoop() {
        let halfway = Motion.advancedProgress(from: 0, elapsed: 1.2)
        #expect(abs(halfway - 0.5) < 0.0001)
        #expect(abs(Motion.advancedProgress(from: halfway, elapsed: 1.2)) < 0.0001)
    }

    @Test func lobesChurnAcrossTheLoop() {
        let a = Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.1)
        let b = Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.6)
        #expect(zip(a.lobes, b.lobes).contains { abs($0.centerX - $1.centerX) > 0.1 })
    }

    // MARK: Phase transitions

    @Test func idleThroughConsumeChurnEmergeToSettled() {
        var timeline = Motion.Timeline()
        #expect(timeline.phase == .idle)
        #expect(timeline.frame == nil)

        timeline.apply(isLoading: true, isPunchUp: true, revealID: 0, reduceMotion: false)
        #expect(timeline.phase == .consuming)
        #expect(timeline.coverage == 0)

        timeline.advance(by: 0.19)
        #expect(timeline.phase == .consuming)
        #expect(timeline.coverage > 0.5 && timeline.coverage < 1)

        timeline.advance(by: 0.2)
        #expect(timeline.phase == .churning)
        #expect(timeline.coverage == 1)

        // Churns for as long as the rewrite loads.
        timeline.advance(by: 5)
        #expect(timeline.phase == .churning)
        #expect(timeline.frame?.alpha == 1)

        timeline.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: false)
        #expect(timeline.phase == .emerging)
        #expect(timeline.emergeProgress == 0)

        timeline.advance(by: Motion.emergeDuration / 2)
        #expect(abs(timeline.emergeProgress - 0.5) < 0.001)
        #expect(timeline.isAnimating)

        timeline.advance(by: Motion.emergeDuration / 2 + 0.04)
        #expect(timeline.phase == .settled)
        #expect(timeline.frame == nil)
        #expect(!timeline.isAnimating)
    }

    @Test func consumeCoverageEasesOutAndNeverOvershoots() {
        var timeline = loading()
        var last: CGFloat = 0
        for _ in 0..<19 {
            timeline.advance(by: 0.02)
            if timeline.phase == .consuming {
                #expect(timeline.coverage >= last)
                #expect(timeline.coverage <= 1)
                last = timeline.coverage
            }
        }
        // Ease-out: more than half the coverage lands in the first half of the consume.
        #expect(Motion.easeOut(0.5) > 0.5)
        #expect(Motion.easeOut(1) == 1)
    }

    @Test func emergePeaksThenPartsAndDissipates() {
        let hold = Motion.frame(coverage: 1, emerge: 0.1, loopProgress: 0.3)
        let mid = Motion.frame(coverage: 1, emerge: 0.5, loopProgress: 0.3)
        let end = Motion.frame(coverage: 1, emerge: 1, loopProgress: 0.3)
        #expect(hold.alpha == 1)
        #expect(mid.alpha < hold.alpha && mid.alpha > 0)
        #expect(end.alpha == 0)
        #expect(mid.clipOutset > 0)
        #expect(mid.wisps.count == Motion.wispCount)
        #expect(Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.3).wisps.isEmpty)
        // The lobes spread outward while it parts.
        #expect(mid.lobes[0].radiusX > hold.lobes[0].radiusX)
    }

    @Test func retryReentersConsumeThenEmergesAgain() {
        var timeline = loading()
        timeline.advance(by: 1)
        timeline.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: false)
        timeline.advance(by: 0.2)
        #expect(timeline.phase == .emerging)

        timeline.apply(isLoading: true, isPunchUp: true, revealID: 1, reduceMotion: false)
        #expect(timeline.phase == .consuming)
        #expect(timeline.coverage == 0)

        timeline.advance(by: 1)
        timeline.apply(isLoading: false, isPunchUp: true, revealID: 2, reduceMotion: false)
        #expect(timeline.phase == .emerging)
    }

    @Test func errorCancelApplyAndFocusClearThePlasmaAtOnce() {
        // Error while loading.
        var failed = loading()
        failed.advance(by: 1)
        failed.apply(isLoading: false, isPunchUp: true, isError: true, revealID: 0, reduceMotion: false)
        #expect(failed.phase == .idle && !failed.isAnimating && failed.frame == nil)

        // Cancel: loading ends with no new word.
        var cancelled = loading()
        cancelled.advance(by: 1)
        cancelled.apply(isLoading: false, isPunchUp: true, revealID: 0, reduceMotion: false)
        #expect(cancelled.phase == .idle && !cancelled.isAnimating)

        // Apply or dismiss clears the highlight.
        var applied = loading()
        applied.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: false)
        applied.reset()
        #expect(applied.phase == .idle && applied.frame == nil)

        // Focus mode: the editor reports the rewrite as no longer loading.
        var focused = loading()
        focused.advance(by: 1)
        focused.apply(isLoading: false, isPunchUp: true, revealID: 0, reduceMotion: false)
        #expect(focused.phase == .idle)

        // A word that lands while idle (Focus mode) leaves nothing to emerge.
        focused.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: false)
        #expect(focused.phase == .idle)
    }

    @Test func rephraseAndHarderRhymeNeverStartPlasma() {
        var timeline = Motion.Timeline()
        timeline.apply(isLoading: true, isPunchUp: false, revealID: 0, reduceMotion: false)
        #expect(timeline.phase == .idle && timeline.frame == nil && !timeline.isAnimating)
        timeline.apply(isLoading: false, isPunchUp: false, revealID: 1, reduceMotion: false)
        #expect(timeline.phase == .idle)
    }

    @Test func switchingAwayFromPunchUpMidLoadClearsIt() {
        var timeline = loading()
        timeline.advance(by: 1)
        timeline.apply(isLoading: true, isPunchUp: false, revealID: 0, reduceMotion: false)
        #expect(timeline.phase == .idle)
    }

    // MARK: Reduce Motion

    @Test func reduceMotionShowsAStaticTintWhileLoadingAndNoTicking() {
        var timeline = loading(reduceMotion: true)
        #expect(timeline.phase == .churning)
        #expect(timeline.isVisible && !timeline.isAnimating)
        let before = timeline.frame
        timeline.advance(by: 1)
        #expect(timeline.frame == before)
        #expect(timeline.frame?.coverage == 1)
        #expect(timeline.frame?.emerge == 0)
        #expect(timeline.frame?.alpha == Motion.reduceMotionAlpha)
    }

    @Test func reduceMotionRevealsTheWordInstantly() {
        var timeline = loading(reduceMotion: true)
        timeline.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: true)
        #expect(timeline.phase == .settled)
        #expect(timeline.frame == nil)
    }

    @Test func reduceMotionTurnedOnMidEmergeSettlesAtOnce() {
        var timeline = loading()
        timeline.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: false)
        #expect(timeline.phase == .emerging)
        timeline.apply(isLoading: false, isPunchUp: true, revealID: 1, reduceMotion: true)
        #expect(timeline.phase == .settled)
    }

    // MARK: Highlight wiring

    @Test func highlightCarriesPunchUpAndRevealForEquality() {
        let range = NSRange(location: 0, length: 4)
        let base = LyricsRewriteHighlight(range: range, isLoading: true, isError: false)
        #expect(!base.isPunchUp && base.revealID == 0)
        let punchUp = LyricsRewriteHighlight(range: range, isLoading: true, isError: false, isPunchUp: true, revealID: 0)
        let revealed = LyricsRewriteHighlight(range: range, isLoading: false, isError: false, isPunchUp: true, revealID: 1)
        #expect(base != punchUp)
        #expect(punchUp != revealed)
    }

    // MARK: Renderer

    private struct Raster {
        let width: Int
        let height: Int
        var pixels: [UInt8]

        func alpha(_ x: Int, _ y: Int) -> Int { Int(pixels[(y * width + x) * 4 + 3]) }

        func rgb(_ x: Int, _ y: Int) -> (CGFloat, CGFloat, CGFloat) {
            let i = (y * width + x) * 4
            let a = max(CGFloat(pixels[i + 3]), 1)
            return (CGFloat(pixels[i]) * 255 / a / 255, CGFloat(pixels[i + 1]) * 255 / a / 255, CGFloat(pixels[i + 2]) * 255 / a / 255)
        }
    }

    private func render(_ frame: Motion.Frame?, isDark: Bool = false) throws -> Raster {
        let width = 160
        let height = 48
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let frame {
            PunchUpPlasmaRenderer.draw(
                in: context,
                rects: [CGRect(x: 40, y: 12, width: 80, height: 24)],
                cornerRadius: 6,
                frame: frame,
                isDark: isDark
            )
        }
        return Raster(width: width, height: height, pixels: pixels)
    }

    @Test func rendererPaintsNothingBeforeCoverage() throws {
        let raster = try render(Motion.frame(coverage: 0, emerge: 0, loopProgress: 0.3))
        #expect(raster.pixels.allSatisfy { $0 == 0 })
    }

    @Test func fullCoverageCoversTheWordRectAndStaysInsideIt() throws {
        let raster = try render(Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.3))
        #expect(raster.alpha(80, 24) > 200, "the word's centre is covered")
        #expect(raster.alpha(10, 24) == 0, "nothing paints outside the word rect while loading")
    }

    @Test func coverageGrowsFromTheCentreOutward() throws {
        let partial = try render(Motion.frame(coverage: 0.3, emerge: 0, loopProgress: 0.3))
        let full = try render(Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.3))
        let corner = (46, 15)
        #expect(partial.alpha(corner.0, corner.1) < full.alpha(corner.0, corner.1))
        #expect(partial.alpha(80, 24) < full.alpha(80, 24))
    }

    @Test(arguments: [false, true])
    func plasmaSpansTheRainbowOnLightAndDark(isDark: Bool) throws {
        let raster = try render(Motion.frame(coverage: 1, emerge: 0, loopProgress: 0.3), isDark: isDark)
        var hueBuckets = Set<Int>()
        for y in stride(from: 14, to: 34, by: 2) {
            for x in stride(from: 44, to: 118, by: 2) where raster.alpha(x, y) > 60 {
                let (r, g, b) = raster.rgb(x, y)
                var hue: CGFloat = 0
                var saturation: CGFloat = 0
                var brightness: CGFloat = 0
                #if canImport(UIKit)
                UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
                #else
                NSColor(red: r, green: g, blue: b, alpha: 1).usingColorSpace(.deviceRGB)?
                    .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
                #endif
                if saturation > 0.25 { hueBuckets.insert(Int(hue * 12)) }
            }
        }
        #expect(hueBuckets.count >= 4, "plasma showed \(hueBuckets.count) hue families")
    }

    @Test func emergeWispsReachPastTheWordRectThenFade() throws {
        let parting = try render(Motion.frame(coverage: 1, emerge: 0.5, loopProgress: 0.3))
        var outside = 0
        for y in 0..<parting.height {
            for x in 0..<parting.width where x < 40 || x >= 120 || y < 12 || y >= 36 {
                if parting.alpha(x, y) > 0 { outside += 1 }
            }
        }
        #expect(outside > 0, "wisps escape the word rect while the plasma parts")
        let gone = try render(Motion.frame(coverage: 1, emerge: 1, loopProgress: 0.3))
        #expect(gone.pixels.allSatisfy { $0 == 0 })
    }

    @Test func graphiteLiftsTheLightAppearance() {
        let light = Motion.appearance(isDark: false)
        let dark = Motion.appearance(isDark: true)
        #expect(dark.lift > light.lift)
        #expect(light.baseAlpha > 0 && dark.baseAlpha > 0)
    }
}
