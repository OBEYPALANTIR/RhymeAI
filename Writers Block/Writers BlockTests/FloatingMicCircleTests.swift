import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import VoiceGlowKit
@testable import Writers_Block

/// The mic stays one 56 pt circle in every state: recording swaps its glyph for
/// the live timer instead of widening it into a pill.
@MainActor
struct FloatingMicCircleTests {
    @Test func micIsAFixedFiftySixPointCircle() {
        #expect(FloatingMicButton.diameter == RhymeAITokens.Touch.comfortable)
        #expect(FloatingMicButton.diameter == 56)
    }

    @Test func idleMicRendersAtItsFiftySixPointFootprint() throws {
        let service = VoiceMemoService(
            stagingRoot: FileManager.default.temporaryDirectory.appendingPathComponent("mic-circle-\(UUID().uuidString)")
        )
        let renderer = ImageRenderer(content: FloatingMicButton(service: service, projectId: "song", ensureProjectId: { "song" }))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == 56)
        #expect(image.height == 56)
    }

    @Test func glyphAndTimerCrossfadeWithoutBothShowing() {
        #expect(FloatingMicButton.glyphOpacity(progress: 0) == 1)
        #expect(FloatingMicButton.timerOpacity(progress: 0) == 0)
        #expect(FloatingMicButton.glyphOpacity(progress: 1) == 0)
        #expect(FloatingMicButton.timerOpacity(progress: 1) == 1)

        for step in 0...20 {
            let progress = CGFloat(step) / 20
            let glyph = FloatingMicButton.glyphOpacity(progress: progress)
            let timer = FloatingMicButton.timerOpacity(progress: progress)
            #expect(glyph + timer <= 1.0001, "glyph and timer overlap at progress \(progress)")
            #expect((0...1).contains(glyph) && (0...1).contains(timer))
        }
    }

    @Test func glyphAndTimerScaleStayInsideTheCircle() {
        #expect(FloatingMicButton.glyphScale(progress: 0) == 1)
        #expect(FloatingMicButton.glyphScale(progress: 1) >= 0.6)
        #expect(FloatingMicButton.timerScale(progress: 0) >= 0.6)
        #expect(FloatingMicButton.timerScale(progress: 1) == 1)
    }

    @Test func onlyATakeInThisSongShowsTheTimer() {
        #expect(FloatingMicButton.showsTimer(.recordingHere))
        #expect(!FloatingMicButton.showsTimer(.idle))
        #expect(!FloatingMicButton.showsTimer(.recordingElsewhere))
    }

    @Test func accessibilityLabelFollowsTheRecordingState() {
        #expect(FloatingMicButton.accessibilityLabel(for: .idle) == "Record voice memo")
        #expect(FloatingMicButton.accessibilityLabel(for: .recordingHere) == "Stop recording")
        #expect(FloatingMicButton.accessibilityLabel(for: .recordingElsewhere) == "Recording in another song")
    }

    @Test func timerTextFitsTenMinutesAndBeyond() {
        #expect(VoiceMemoRecordingBar.elapsedText(0) == "0:00")
        #expect(VoiceMemoRecordingBar.elapsedText(600) == "10:00")
        #expect(VoiceMemoRecordingBar.elapsedText(600).count <= 5)
    }

    @Test func glowStillUnmountsAfterItsFadeAndUnderReduceMotion() {
        #expect(FloatingMicButton.glowUnmountDelayNanoseconds(reduceMotion: false) == 600_000_000)
        #expect(FloatingMicButton.glowUnmountDelayNanoseconds(reduceMotion: true) == 0)
    }

    @Test func timerBackingKeepsDigitsLegibleWithoutCoveringTheGlow() {
        #expect(FloatingMicButton.timerBackingOpacity == 0.85)
    }

    /// Room noise and speech, as `VoiceMemoService` maps `averagePower` (-60...0 dB) to 0...1.
    private static func meteredLevel(dB: Double) -> Double { min(max((dB + 60) / 60, 0), 1) }

    private static func micGlowConfig(dark: Bool) -> VoiceGlowConfig {
        VoiceGlowConfig(
            type: FloatingMicButton.voiceGlowType,
            options: FloatingMicButton.voiceGlowOptions,
            dark: dark,
            colorVariant: .colorful,
            cornerRadius: Double(FloatingMicButton.diameter / 2),
            reducedMotion: true
        )
    }

    /// Two seconds of the service's 30 Hz metering at one level, through the real engine.
    private static func settle(_ config: VoiceGlowConfig, level: Double) -> VoiceGlowFrame {
        let engine = VoiceGlowEngine()
        let size = CGSize(width: FloatingMicButton.diameter, height: FloatingMicButton.diameter)
        var frame = VoiceGlowFrame()
        for step in 1...60 {
            frame = engine.step(
                time: Double(step) / 30,
                input: VoiceGlowInput(level: level, bands: nil, motion: .rest, active: true, mood: nil),
                config: config,
                size: size
            )
        }
        return frame
    }

    @Test func speechSwellsTheGlowPastTheTimerWhileRoomNoiseStaysCalmAtTheBottom() {
        let circle = Double(FloatingMicButton.diameter)
        for dark in [true, false] {
            let config = Self.micGlowConfig(dark: dark)
            let silent = Self.settle(config, level: Self.meteredLevel(dB: -47))
            let loud = Self.settle(config, level: Self.meteredLevel(dB: -15))
            // How far the glow's range ellipse climbs from the circle's bottom edge.
            let silentTop = 64 * config.g.rangeHeight * silent.h + silent.lift
            let loudTop = 64 * config.g.rangeHeight * loud.h + loud.lift

            #expect(silent.level == 0, "room noise is gated to silence")
            #expect(loud.level > 0.8)
            #expect(silentTop < circle / 3, "silent glow \(silentTop) pt should stay in the bottom third")
            #expect(loudTop > circle / 2, "speaking glow \(loudTop) pt should climb past the middle")
            #expect(loudTop > silentTop * 3)
            #expect(loud.glow > silent.glow * 3)
        }
    }

    @Test func allSevenRainbowLobesSitInsideTheCircle() {
        let radius = Double(FloatingMicButton.diameter / 2)
        for dark in [true, false] {
            let frame = Self.settle(Self.micGlowConfig(dark: dark), level: 0)
            for (i, x) in frame.lobeX.enumerated() {
                #expect(abs(x) < radius, "lobe \(i) at \(x) pt falls outside the circle")
            }
        }
    }

    @Test func recordingStateMatchesThisSongOnly() {
        #expect(FloatingMicButton.recordingState(isRecording: false, recordingProjectId: nil, projectId: "a") == .idle)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "a") == .recordingHere)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "b") == .recordingElsewhere)
    }
}
