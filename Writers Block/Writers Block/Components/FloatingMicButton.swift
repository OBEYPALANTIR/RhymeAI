import AVFoundation
import SwiftUI

// IDLE STATE  — circular mic icon (56 pt, the frosted chrome circle).
//
// ON RECORD PRESS — the button stays the same plain 56 pt circle; a single
// animatable `progress` (0 → 1) crossfades mic.fill into pause.fill in one spring.
// Tapping it stops and saves the take. The sound-reactive rainbow lives on the UnBlock pill beside it (`RecordingVoiceGlow`).
//
// ON STOP PRESS — progress reverses (1 → 0) and the mic glyph returns.
//
// `accessibilityReduceMotion` collapses all transitions to instant swaps.
//
// The circle shows a take only for the song it sits in. While a take records for
// another song, the mic stays a quiet circle with a recording dot; a tap asks the
// editor to name that song and offer Open and Stop (the take's Live Activity does
// the same off the editor).
//
enum RecordingElsewhereToastPolicy {
    /// Keep Open/Stop/Dismiss reachable when VoiceOver is speaking.
    static func shouldAutoDismiss(isVoiceOverRunning: Bool) -> Bool {
        !isVoiceOverRunning
    }

    static func matchesActiveRecording(
        toastProjectId: String,
        isRecording: Bool,
        activeProjectId: String?,
        currentProjectId: String?
    ) -> Bool {
        guard isRecording, let activeProjectId else { return false }
        return activeProjectId == toastProjectId && activeProjectId != currentProjectId
    }
}

struct FloatingMicButton: View {
    /// What the mic shows for the open song.
    enum RecordingState: Equatable {
        case idle
        /// A take is recording for this song: the plain circle shows Pause (a press stops).
        case recordingHere
        /// A take is recording for another song: a quiet circle with a recording dot.
        case recordingElsewhere
    }

    static func recordingState(isRecording: Bool, recordingProjectId: String?, projectId: String?) -> RecordingState {
        guard isRecording else { return .idle }
        if let projectId, recordingProjectId == projectId { return .recordingHere }
        return .recordingElsewhere
    }

    /// The mic is one fixed circle in every state; recording never widens it.
    static let diameter: CGFloat = RhymeAITokens.Touch.comfortable

    /// The mic glyph leaves first while the pause glyph takes its place at the centre.
    static func glyphOpacity(progress: CGFloat) -> Double {
        Double(max(0, min(1, 1 - progress * 2.5)))
    }

    static func glyphScale(progress: CGFloat) -> Double {
        max(0.6, 1 - Double(progress) * 0.4)
    }

    static func pauseOpacity(progress: CGFloat) -> Double {
        Double(max(0, min(1, progress * 2.5 - 1.5)))
    }

    static func pauseScale(progress: CGFloat) -> Double {
        max(0.6, min(1, Double(progress) * 0.4 + 0.6))
    }

    /// Only a take recording into this song shows the pause glyph (and lights UnBlock).
    static func showsPauseGlyph(_ state: RecordingState) -> Bool {
        state == .recordingHere
    }

    static func accessibilityLabel(for state: RecordingState) -> String {
        switch state {
        case .idle: "Record voice memo"
        case .recordingHere: "Stop recording"
        case .recordingElsewhere: "Recording in another song"
        }
    }

    static func accessibilityValue(
        for state: RecordingState,
        elapsed: TimeInterval,
        elsewhereStatus: String
    ) -> String {
        switch state {
        case .idle: ""
        case .recordingHere: "Recording, \(VoiceMemoClock.text(elapsed))"
        case .recordingElsewhere: elsewhereStatus
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance

    let service: VoiceMemoService
    /// The open song's id; nil before the song is first saved.
    let projectId: String?
    /// The title of the song a take is recording for, for the disabled mic's value.
    var recordingSongTitle: (String) -> String = { _ in "another song" }
    /// Called at record time to obtain (or lazily create) the project for this recording.
    let ensureProjectId: () -> String?
    /// A tap while another song's take records: the editor names that song and offers Open and Stop.
    var onRecordingElsewhereTap: () -> Void = {}

    // MARK: - Animation state

    // Single progress value: 0 = mic glyph, 1 = pause glyph.
    // Driven by `isRecordingHere` via onChange below.
    @State private var progress: CGFloat = 0

    // MARK: - Body

    var body: some View {
        stopButton
            .background {
                Color.clear
                    .frostedChromePill(isEnabled: !isRecordingElsewhere)
            }
            .frame(width: Self.diameter, height: Self.diameter)
            // Shown mid-take (the cluster reappearing), the circle starts where the
            // take is rather than animating from idle.
            .onAppear {
                progress = isRecordingHere ? 1 : 0
            }
            // React to this song's take with a spring animation. Switching songs
            // mid-take flips it too, so the pause glyph folds back into the mic glyph.
            .onChange(of: isRecordingHere) { _, isRecording in
                withAnimation(reduceMotion ? nil : RhymeAITokens.Motion.recording) {
                    progress = isRecording ? 1 : 0
                }
            }
            #if canImport(UIKit)
            // The Mac workspace handles denial for both the menu and the editor.
            .alert("Microphone Access Denied", isPresented: Bindable(service).permissionDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow microphone access in Settings to record voice memos.")
            }
            #endif
    }

    // MARK: - Recording state

    private var recordingState: RecordingState {
        Self.recordingState(
            isRecording: service.isRecording,
            recordingProjectId: service.recordingProjectId,
            projectId: projectId
        )
    }

    private var isRecordingHere: Bool { Self.showsPauseGlyph(recordingState) }

    private var isRecordingElsewhere: Bool { recordingState == .recordingElsewhere }

    /// "Recording in "<song>"", while another song's take records.
    private var elsewhereStatus: String {
        guard isRecordingElsewhere, let recordingProjectId = service.recordingProjectId else { return "" }
        return Self.recordingElsewhereMessage(songTitle: recordingSongTitle(recordingProjectId))
    }

    /// The toast and VoiceOver wording for a take recording into another song.
    static func recordingElsewhereMessage(songTitle: String) -> String {
        "Recording in \u{201C}\(songTitle)\u{201D}"
    }

    // MARK: - Pieces

    /// The whole 56 pt circle is the control: the mic glyph while idle, the pause
    /// glyph while this song records. A press while recording stops and saves the take.
    private var stopButton: some View {
        Button {
            if isRecordingHere {
                service.stopRecording()
            } else if isRecordingElsewhere {
                onRecordingElsewhereTap()
            } else if !service.isRecording {
                guard let projectId = ensureProjectId() else { return }
                Task { await service.startRecording(projectId: projectId) }
            }
        } label: {
            ZStack {
                // Idle mic glyph
                Image(systemName: "mic.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isRecordingElsewhere ? appearance.palette.secondaryInk : appearance.palette.primaryInk)
                    .opacity(Self.glyphOpacity(progress: progress))
                    .scaleEffect(Self.glyphScale(progress: progress))

                // Pause glyph while this song records; the press stops and saves the take.
                Image(systemName: "pause.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(appearance.palette.primaryInk)
                    .opacity(Self.pauseOpacity(progress: progress))
                    .scaleEffect(Self.pauseScale(progress: progress))
            }
            .frame(width: Self.diameter, height: Self.diameter)
            // Busy, not dead: a small recording dot says a take is running elsewhere.
            .overlay(alignment: .topTrailing) {
                if isRecordingElsewhere {
                    Circle()
                        .fill(appearance.palette.recording)
                        .frame(width: RhymeAITokens.Spacing.xs, height: RhymeAITokens.Spacing.xs)
                        .padding(RhymeAITokens.Spacing.xs)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(width: Self.diameter, height: Self.diameter)
        .accessibilityLabel(Self.accessibilityLabel(for: recordingState))
        // Read the live elapsed time on focus without spamming live announcements every second
        // (the visual timer sits on the UnBlock pill with `.accessibilityHidden(true)`).
        .accessibilityValue(
            Self.accessibilityValue(
                for: recordingState,
                elapsed: service.recordingElapsed,
                elsewhereStatus: elsewhereStatus
            )
        )
        #if os(macOS)
        .accessibilityHint(isRecordingElsewhere ? "Opens the song being recorded." : "")
        #else
        .accessibilityHint(isRecordingElsewhere ? "Shows options to open or stop that recording." : "")
        #endif
        .accessibilityIdentifier("micButton")
    }
}
