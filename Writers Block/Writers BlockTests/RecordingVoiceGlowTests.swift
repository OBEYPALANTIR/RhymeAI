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

    private static func config(dark: Bool) -> VoiceGlowConfig {
        VoiceGlowConfig(
            type: RecordingVoiceGlow.type,
            options: RecordingVoiceGlow.options,
            dark: dark,
            colorVariant: .colorful,
            cornerRadius: Double(pillSize.height / 2),
            reducedMotion: true
        )
    }

    /// Two seconds of the service's 30 Hz metering at one level.
    private static func settle(_ config: VoiceGlowConfig, level: Double) -> VoiceGlowFrame {
        let engine = VoiceGlowEngine()
        var frame = VoiceGlowFrame()
        for step in 1...60 {
            frame = engine.step(
                time: Double(step) / 30,
                input: VoiceGlowInput(level: level, bands: nil, motion: .rest, active: true, mood: nil),
                config: config,
                size: pillSize
            )
        }
        return frame
    }

    @Test func timerBackingKeepsDigitsLegibleWithoutCoveringTheGlow() {
        #expect(RecordingVoiceGlow.timerBackingOpacity == 0.85)
    }

    @Test func speechSwellsTheUnBlockGlowWhileRoomNoiseStaysCalmAtTheBottom() {
        let height = Double(Self.pillSize.height)
        for dark in [true, false] {
            let config = Self.config(dark: dark)
            let silent = Self.settle(config, level: Self.meteredLevel(dB: -47))
            let loud = Self.settle(config, level: Self.meteredLevel(dB: -15))
            // How far the glow's range ellipse climbs from the pill's bottom edge.
            let silentTop = 64 * config.g.rangeHeight * silent.h + silent.lift
            let loudTop = 64 * config.g.rangeHeight * loud.h + loud.lift

            #expect(silent.level == 0, "room noise is gated to silence")
            #expect(loud.level > 0.8)
            #expect(silentTop < height / 3, "silent glow \(silentTop) pt should stay in the bottom third")
            #expect(loudTop > height / 2, "speaking glow \(loudTop) pt should climb past the middle")
            #expect(loudTop > silentTop * 2.5)
            #expect(loud.glow > silent.glow * 3)
        }
    }

    @Test func allSevenRainbowLobesSitInsideThePill() {
        // Half the pill's straight run: the lobe centres stay clear of its rounded ends.
        let halfRun = Double(Self.pillSize.width - Self.pillSize.height) / 2
        for dark in [true, false] {
            let frame = Self.settle(Self.config(dark: dark), level: 0)
            for (i, x) in frame.lobeX.enumerated() {
                #expect(abs(x) < halfRun, "lobe \(i) at \(x) pt falls outside the pill's straight run")
            }
        }
    }
}
