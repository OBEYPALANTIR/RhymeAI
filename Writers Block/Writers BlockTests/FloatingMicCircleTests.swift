import CoreGraphics
import Foundation
import SwiftUI
import Testing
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

    @Test func recordingStateMatchesThisSongOnly() {
        #expect(FloatingMicButton.recordingState(isRecording: false, recordingProjectId: nil, projectId: "a") == .idle)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "a") == .recordingHere)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "b") == .recordingElsewhere)
    }
}
