import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Writers_Block

/// The mic stays one plain 56 pt circle in every state: recording swaps its glyph
/// for a pause glyph (a press still stops and saves the take). The
/// rainbow lives on the UnBlock pill.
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

    @Test func micAndPauseGlyphsCrossfadeWithoutBothShowing() {
        #expect(FloatingMicButton.glyphOpacity(progress: 0) == 1)
        #expect(FloatingMicButton.pauseOpacity(progress: 0) == 0)
        #expect(FloatingMicButton.glyphOpacity(progress: 1) == 0)
        #expect(FloatingMicButton.pauseOpacity(progress: 1) == 1)

        for step in 0...20 {
            let progress = CGFloat(step) / 20
            let glyph = FloatingMicButton.glyphOpacity(progress: progress)
            let pause = FloatingMicButton.pauseOpacity(progress: progress)
            #expect(glyph + pause <= 1.0001, "mic and pause glyphs overlap at progress \(progress)")
            #expect((0...1).contains(glyph) && (0...1).contains(pause))
        }
    }

    @Test func micAndPauseGlyphScaleStayInsideTheCircle() {
        #expect(FloatingMicButton.glyphScale(progress: 0) == 1)
        #expect(FloatingMicButton.glyphScale(progress: 1) >= 0.6)
        #expect(FloatingMicButton.pauseScale(progress: 0) >= 0.6)
        #expect(FloatingMicButton.pauseScale(progress: 1) == 1)
    }

    @Test func onlyATakeInThisSongShowsThePauseGlyph() {
        #expect(FloatingMicButton.showsPauseGlyph(.recordingHere))
        #expect(!FloatingMicButton.showsPauseGlyph(.idle))
        #expect(!FloatingMicButton.showsPauseGlyph(.recordingElsewhere))
    }

    @Test func accessibilityLabelFollowsTheRecordingState() {
        #expect(FloatingMicButton.accessibilityLabel(for: .idle) == "Record voice memo")
        #expect(FloatingMicButton.accessibilityLabel(for: .recordingHere) == "Stop recording")
        #expect(FloatingMicButton.accessibilityLabel(for: .recordingElsewhere) == "Recording in another song")
    }

    @Test func accessibilityValueIncludesElapsedTimeWhileRecordingHere() {
        #expect(FloatingMicButton.accessibilityValue(for: .idle, elapsed: 3, elsewhereStatus: "") == "")
        #expect(FloatingMicButton.accessibilityValue(for: .recordingHere, elapsed: 3.4, elsewhereStatus: "") == "Recording, 0:03")
        #expect(FloatingMicButton.accessibilityValue(for: .recordingHere, elapsed: 65, elsewhereStatus: "") == "Recording, 1:05")
        #expect(
            FloatingMicButton.accessibilityValue(for: .recordingElsewhere, elapsed: 3, elsewhereStatus: "Recording in Chorus")
                == "Recording in Chorus"
        )
    }

    @Test func recordingStateMatchesThisSongOnly() {
        #expect(FloatingMicButton.recordingState(isRecording: false, recordingProjectId: nil, projectId: "a") == .idle)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "a") == .recordingHere)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "b") == .recordingElsewhere)
    }
}
