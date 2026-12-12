import CoreGraphics
import Foundation
import Testing
@testable import VoiceGlowKit
@testable import Writers_Block

/// The UnBlock pill's recording rainbow, run through the real VoiceGlowKit engine
/// with the app's type and options.
struct RecordingVoiceGlowTests {
    /// The UnBlock pill while recording: its expanded width and the 56 pt touch height.
    private static let pillSize = CGSize(
        width: EditorViewConstants.UnBlockChrome.expandedButtonWidth,
        height: RhymeAITokens.Touch.comfortable
    )

    /// Room noise and speech, as `VoiceMemoService` maps `averagePower` (-60...0 dB) to 0...1.
    private static func meteredLevel(dB: Double) -> Double { min(max((dB + 60) / 60, 0), 1) }

    private static func config(dark: Bool, reducedMotion: Bool) -> VoiceGlowConfig {
        VoiceGlowConfig(
            type: RecordingVoiceGlow.type,
            options: VoiceGlowOptions(),
            dark: dark,
            colorVariant: .colorful,
            cornerRadius: RecordingVoiceGlow.cornerRadius,
            reducedMotion: reducedMotion
        )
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
