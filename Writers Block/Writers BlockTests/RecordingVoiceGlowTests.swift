import CoreGraphics
import Foundation
import Testing
@testable import VoiceGlowKit
@testable import Writers_Block

/// The UnBlock pill's recording rainbow, run through the real VoiceGlowKit engine
/// with the app's Studio-tuned type and options.
struct RecordingVoiceGlowTests {
    /// The UnBlock pill while recording: its expanded width and the 56 pt touch height.
    private static let pillSize = CGSize(
        width: EditorViewConstants.UnBlockChrome.expandedButtonWidth,
        height: RhymeAITokens.Touch.comfortable
    )

    /// Room noise and speech, as `VoiceMemoService` maps `averagePower` (-60...0 dB) to 0...1.
    private static func meteredLevel(dB: Double) -> Double { min(max((dB + 60) / 60, 0), 1) }

    private static func config(
        dark: Bool,
        reducedMotion: Bool,
        options: VoiceGlowOptions = RecordingVoiceGlow.options
    ) -> VoiceGlowConfig {
        VoiceGlowConfig(
            type: RecordingVoiceGlow.type,
            options: options,
            dark: dark,
            colorVariant: .colorful,
            cornerRadius: RecordingVoiceGlow.cornerRadius(for: pillSize),
            reducedMotion: reducedMotion
        )
    }

    /// Feeds speech for `frames` frames and returns every frame.
    private static func speak(_ config: VoiceGlowConfig, frames: Int, size: CGSize = pillSize) -> [VoiceGlowFrame] {
        let engine = VoiceGlowEngine()
        let input = VoiceGlowInput(level: meteredLevel(dB: -15), bands: nil, motion: .rest, active: true, mood: nil)
        return (1...frames).map { tick in
            engine.step(time: Double(tick) / 30, input: input, config: config, size: size)
        }
    }

    /// Where each visibly lit lobe sits, in pt from the pill's centre (as `VoiceGlowLayers` places them).
    private static func litLobeOffsets(_ frame: VoiceGlowFrame) -> [Double] {
        frame.lobeX.indices
            .filter { frame.lobeL[$0] > 0.3 }
            .map { (frame.cx + frame.lobeX[$0]) * frame.w }
    }

    @Test func usesTheStudioPillTune() {
        let options = RecordingVoiceGlow.options
        #expect(RecordingVoiceGlow.type == .pill)
        #expect(options.attack == 0.12)
        #expect(options.release == 0.45)
        #expect(options.scale == 1)
        #expect(options.reach == 1.2)
        #expect(options.spread == 1.5)
        #expect(options.flow == 120)
        #expect(options.bend == 8)
        // Untuned knobs stay on the Studio pill defaults.
        #expect(options.sensitivity == 3.1)
        #expect(options.threshold == 0.015)
        #expect(options.idle == nil)
        #expect(options.bands)
    }

    @Test func cornerRadiusIsTheCapsulesOwn() {
        #expect(RecordingVoiceGlow.cornerRadius(for: Self.pillSize) == 28)
        #expect(RecordingVoiceGlow.cornerRadius(for: CGSize(width: 56, height: 56)) == 28)
    }

    @Test(arguments: [true, false])
    func speechLightsBothEndsOfThePillNotJustTheCentre(dark: Bool) {
        let edge = Double(Self.pillSize.width) * 0.35
        let tuned = Self.speak(Self.config(dark: dark, reducedMotion: false), frames: 150).suffix(90)
        for frame in tuned {
            let offsets = Self.litLobeOffsets(frame)
            #expect(offsets.contains { $0 < -edge }, "no lit lobe near the left end")
            #expect(offsets.contains { $0 > edge }, "no lit lobe near the right end")
        }

        // The stock pill keeps every lobe inside the middle of the pill.
        let stock = Self.speak(Self.config(dark: dark, reducedMotion: false, options: VoiceGlowOptions()), frames: 150).last!
        let stockOffsets = Self.litLobeOffsets(stock)
        #expect(!stockOffsets.isEmpty, "stock pill should light at least one lobe during speech")
        #expect(stockOffsets.allSatisfy { abs($0) < edge })
    }

    @Test func speechKeepsTheColoursDriftingUnlessReduceMotionIsOn() {
        let moving = Self.speak(Self.config(dark: true, reducedMotion: false), frames: 120)
        #expect(moving[90].lobeX != moving[119].lobeX)

        let still = Self.speak(Self.config(dark: true, reducedMotion: true), frames: 120)
        #expect(still[90].lobeX == still[119].lobeX)
    }

    @Test func elapsedTimerReadsAsUniformMinutesAndSeconds() {
        #expect(VoiceMemoClock.text(0) == "0:00")
        #expect(VoiceMemoClock.text(4.7) == "0:04")
        #expect(VoiceMemoClock.text(59.99) == "0:59")
        #expect(VoiceMemoClock.text(60) == "1:00")
        #expect(VoiceMemoClock.text(605) == "10:05")
        #expect(RecordingElapsedTimer.accessibilityValue(isRecording: false, elapsed: 3) == "")
        #expect(RecordingElapsedTimer.accessibilityValue(isRecording: true, elapsed: 3.4) == "Recording, 0:03")
        #expect(RecordingElapsedTimer.accessibilityValue(isRecording: true, elapsed: 65) == "Recording, 1:05")
    }

    @Test(arguments: [true, false])
    func speechLiftsTheRainbowAndSilenceLetsItRecede(dark: Bool) {
        for reducedMotion in [true, false] {
            let config = Self.config(dark: dark, reducedMotion: reducedMotion)
            let engine = VoiceGlowEngine()
            var tick = 0
            func feed(_ dB: Double, frames: Int) -> VoiceGlowFrame {
                var frame = VoiceGlowFrame()
                let input = VoiceGlowInput(level: Self.meteredLevel(dB: dB), bands: nil, motion: .rest, active: true, mood: nil)
                for _ in 0..<frames {
                    tick += 1
                    frame = engine.step(time: Double(tick) / 30, input: input, config: config, size: Self.pillSize)
                }
                return frame
            }

            let quiet = feed(-60, frames: 60)
            let room = feed(-47, frames: 60)
            let speech = feed(-15, frames: 60)
            let released = feed(-60, frames: 120)
            #expect(quiet.level == 0)
            #expect(speech.level > 0.8)
            #expect(speech.h > room.h)
            #expect(speech.glow > room.glow)
            #expect(speech.h > quiet.h * 2)
            #expect(released.level < 0.02)
            #expect(released.glow < speech.glow)
            #expect(Set(speech.colors).count == 7)
        }
    }
}
