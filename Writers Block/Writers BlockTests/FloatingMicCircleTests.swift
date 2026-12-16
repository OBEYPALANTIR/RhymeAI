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

    @Test func theCapsuleSplitsIntoTwoSquaredPauseBars() {
        let mic = MicPauseMorph.barRects(progress: 0)
        // The mic capsule: both bars stacked into one 6 × 11.5 capsule with radius 3.
        #expect(mic.left == CGRect(x: 9, y: 2.5, width: 6, height: 11.5))
        #expect(mic.right == mic.left)
        #expect(mic.cornerRadius == 3)

        let pause = MicPauseMorph.barRects(progress: 1)
        #expect(pause.left == CGRect(x: 6, y: 5, width: 4, height: 14))
        #expect(pause.right == CGRect(x: 14, y: 5, width: 4, height: 14))
        #expect(abs(pause.cornerRadius - 1.2) < 0.0001)

        // Midway the bars are apart but still inside the 24-unit glyph box.
        for step in 0...20 {
            let rects = MicPauseMorph.barRects(progress: CGFloat(step) / 20)
            let box = CGRect(x: 0, y: 0, width: 24, height: 24)
            #expect(box.contains(rects.left) && box.contains(rects.right))
            #expect(rects.left.minX <= rects.right.minX)
        }
    }

    @Test func theMorphRunsInOneFrameUnderReduceMotion() {
        var stand: CGFloat = 1
        var bars: CGFloat = 0
        let standBinding = Binding(get: { stand }, set: { stand = $0 })
        let barsBinding = Binding(get: { bars }, set: { bars = $0 })
        MicPauseMorph.run(recording: true, reduceMotion: true, stand: standBinding, bars: barsBinding)
        #expect(stand == 0 && bars == 1)
        MicPauseMorph.run(recording: false, reduceMotion: true, stand: standBinding, bars: barsBinding)
        #expect(stand == 1 && bars == 0)
    }

    @Test func recordingAccentIsTheDesignCoralOnDarkAndTheRecordingRedOnLight() {
        #expect(MicPauseMorph.recordingAccent(AppAppearanceStyle.graphite.palette) == Color(hex: 0xFF6B5E))
        #expect(MicPauseMorph.recordingAccent(AppAppearanceStyle.ink.palette) == AppAppearanceStyle.ink.palette.recording)
        #expect(FloatingMicButton.recordingBorderWidth == 1.5)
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

    @Test func accessibilityValueStaysStaticWhileRecordingHere() {
        #expect(FloatingMicButton.accessibilityValue(for: .idle, elsewhereStatus: "") == "")
        #expect(FloatingMicButton.accessibilityValue(for: .recordingHere, elsewhereStatus: "") == "Recording")
        #expect(
            FloatingMicButton.accessibilityValue(for: .recordingElsewhere, elsewhereStatus: "Recording in Chorus")
                == "Recording in Chorus"
        )
    }

    @Test func recordingStateMatchesThisSongOnly() {
        #expect(FloatingMicButton.recordingState(isRecording: false, recordingProjectId: nil, projectId: "a") == .idle)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "a") == .recordingHere)
        #expect(FloatingMicButton.recordingState(isRecording: true, recordingProjectId: "a", projectId: "b") == .recordingElsewhere)
    }
}
