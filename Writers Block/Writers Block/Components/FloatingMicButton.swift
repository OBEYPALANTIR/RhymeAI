import AVFoundation
import SwiftUI

// IDLE STATE  — circular mic icon (56 pt, the frosted chrome circle).
//
// ON RECORD PRESS — the button stays the same plain 56 pt circle and the mic glyph
// morphs into pause (`MicPauseMorphGlyph`): the stand's arc and stem retract
// (160 ms), then the capsule splits into two squared-off bars (80 ms later, on the
// 260 ms settle curve) while the ink turns to the recording accent and the circle
// gains a 1.5 pt accent border. Tapping it stops and saves the take. The
// sound-reactive rainbow lives on the UnBlock pill beside it (`RecordingVoiceGlow`).
//
// ON STOP PRESS — the bars merge back into the capsule, then the stand draws back in.
//
// `accessibilityReduceMotion` collapses the morph to an instant swap.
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

    /// The 1.5 pt accent ring the circle wears while this song records.
    static let recordingBorderWidth: CGFloat = 1.5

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

    /// Keep the focused mic button's value static while recording so VoiceOver never
    /// speaks ticks into a live take; the UnBlock pill carries the elapsed time instead.
    static func accessibilityValue(
        for state: RecordingState,
        elsewhereStatus: String
    ) -> String {
        switch state {
        case .idle: ""
        case .recordingHere: "Recording"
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

    // The morph's two clocks: the stand (1 = drawn) and the bars (0 = capsule,
    // 1 = pause bars). Driven by `isRecordingHere` via onChange below.
    @State private var stand: CGFloat = 1
    @State private var bars: CGFloat = 0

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
                stand = isRecordingHere ? 0 : 1
                bars = isRecordingHere ? 1 : 0
            }
            // React to this song's take. Switching songs mid-take flips it too, so
            // the pause bars fold back into the mic.
            .onChange(of: isRecordingHere) { _, isRecording in
                MicPauseMorph.run(recording: isRecording, reduceMotion: reduceMotion, stand: $stand, bars: $bars)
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

    private var glyphInk: Color {
        if isRecordingHere { return MicPauseMorph.recordingAccent(appearance.palette) }
        return isRecordingElsewhere ? appearance.palette.secondaryInk : appearance.palette.primaryInk
    }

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
            MicPauseMorphGlyph(stand: stand, bars: bars)
                .foregroundStyle(glyphInk)
                .rhymeAnimation(reduceMotion ? nil : MicPauseMorph.colorCurve, value: isRecordingHere)
                .frame(width: MicPauseMorph.glyphSize, height: MicPauseMorph.glyphSize)
            .frame(width: Self.diameter, height: Self.diameter)
            .overlay {
                Circle()
                    .strokeBorder(MicPauseMorph.recordingAccent(appearance.palette), lineWidth: Self.recordingBorderWidth)
                    .opacity(isRecordingHere ? 1 : 0)
                    .rhymeAnimation(reduceMotion ? nil : RhymeAITokens.Motion.feedback, value: isRecordingHere)
            }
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
        .accessibilityValue(
            Self.accessibilityValue(
                for: recordingState,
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

// MARK: - Mic to pause morph

/// The timings and geometry of the mic ⇄ pause morph, in the glyph's 24-unit box.
enum MicPauseMorph {
    static let glyphSize: CGFloat = 20

    /// The stand's arc and stem retract on the exit curve; drawing back in waits for the bars.
    static let standRetract: Animation = .timingCurve(0.4, 0, 1, 1, duration: 0.16)
    static let standDraw: Animation = .timingCurve(0.4, 0, 0.2, 1, duration: 0.16).delay(0.18)
    /// The capsule splits 80 ms after the press and settles with a slight overshoot.
    static let barsSplit: Animation = .timingCurve(0.2, 0.9, 0.3, 1.05, duration: 0.26).delay(0.08)
    static let barsMerge: Animation = .timingCurve(0.2, 0.9, 0.3, 1.05, duration: 0.26)
    static let colorCurve: Animation = .timingCurve(0.4, 0, 0.2, 1, duration: 0.26)

    /// The ink and ring while this song records: the design's coral on dark
    /// appearances, the palette's recording red on light ones.
    static func recordingAccent(_ palette: AppAppearancePalette) -> Color {
        palette.isDark ? Color(hex: 0xFF6B5E) : palette.recording
    }

    /// The capsule (x 9, y 2.5, 6 × 11.5, radius 3) splits into two 4 × 14 bars
    /// with 1.2 corners at x 6 and x 14.
    static func barRects(progress: CGFloat) -> (left: CGRect, right: CGRect, cornerRadius: CGFloat) {
        let t = progress
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
        let y = mix(2.5, 5), width = mix(6, 4), height = mix(11.5, 14)
        return (CGRect(x: mix(9, 6), y: y, width: width, height: height),
                CGRect(x: mix(9, 14), y: y, width: width, height: height),
                mix(3, 1.2))
    }

    /// Runs the morph toward `recording`; Reduce Motion swaps it in one frame.
    static func run(recording: Bool, reduceMotion: Bool, stand: Binding<CGFloat>, bars: Binding<CGFloat>) {
        guard !reduceMotion else {
            stand.wrappedValue = recording ? 0 : 1
            bars.wrappedValue = recording ? 1 : 0
            return
        }
        if recording {
            withAnimation(standRetract) { stand.wrappedValue = 0 }
            withAnimation(barsSplit) { bars.wrappedValue = 1 }
        } else {
            withAnimation(barsMerge) { bars.wrappedValue = 0 }
            withAnimation(standDraw) { stand.wrappedValue = 1 }
        }
    }
}

/// The mic drawn as vectors so it can become pause: the capsule is two stacked
/// bars, and the stand is a stroked arc and stem.
struct MicPauseMorphGlyph: View {
    var stand: CGFloat
    var bars: CGFloat

    var body: some View {
        ZStack {
            MicCapsuleBars(progress: bars)
            MicStandShape(part: .arc)
                .trim(from: 0, to: stand)
                .stroke(style: StrokeStyle(lineWidth: 2 * MicPauseMorph.glyphSize / 24, lineCap: .round))
                .opacity(Double(stand))
            MicStandShape(part: .stem)
                .trim(from: 0, to: stand)
                .stroke(style: StrokeStyle(lineWidth: 2 * MicPauseMorph.glyphSize / 24, lineCap: .round))
                .opacity(Double(stand))
        }
        .accessibilityHidden(true)
    }
}

private struct MicCapsuleBars: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let (left, right, radius) = MicPauseMorph.barRects(progress: progress)
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        var path = Path()
        path.addRoundedRect(in: left.applying(transform), cornerSize: CGSize(width: radius * scale, height: radius * scale))
        path.addRoundedRect(in: right.applying(transform), cornerSize: CGSize(width: radius * scale, height: radius * scale))
        return path
    }
}

private struct MicStandShape: Shape {
    enum Part { case arc, stem }
    let part: Part

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        var path = Path()
        switch part {
        case .arc:
            // M5.5 11 a6.5 6.5 0 0 0 13 0: the lower half circle around (12, 11).
            // From 180° back through 90° (straight down in this y-down space) to 0°.
            path.addRelativeArc(center: CGPoint(x: 12 * scale, y: 11 * scale), radius: 6.5 * scale,
                                startAngle: .degrees(180), delta: .degrees(-180))
        case .stem:
            path.move(to: CGPoint(x: 12 * scale, y: 17.5 * scale))
            path.addLine(to: CGPoint(x: 12 * scale, y: 21 * scale))
        }
        return path
    }
}
