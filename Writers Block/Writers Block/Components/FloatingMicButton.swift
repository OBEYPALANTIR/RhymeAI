import AVFoundation
import SwiftUI

// IDLE STATE  — circular mic icon (56 pt, matches pill corner-radius family).
//
// ON RECORD PRESS — single animatable `progress` (0 → 1) drives everything
// in one spring so nothing can desync:
//   • Pill width:    comfortable (56) → recordingPillWidth (~220 pt)
//   • Glyph:        mic.fill crossfades to stop.fill (the press stops and saves the take)
//   • Bars / timer: stagger-fade in once progress > 0.6
//
// ON STOP PRESS — progress reverses (1 → 0), bars/timer stagger out first,
// then pill contracts back to circle, glyph reverts.
//
// `accessibilityReduceMotion` collapses all transitions to instant swaps.
//
// The pill shows only a take recording for the song it sits in. While a take
// records for another song, the mic stays a quiet circle with a recording dot;
// a tap asks the editor to name that song and offer Open and Stop (the take's
// Live Activity does the same off the editor).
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
        /// A take is recording for this song: the full pill with Stop.
        case recordingHere
        /// A take is recording for another song: a quiet circle with a recording dot.
        case recordingElsewhere
    }

    static func recordingState(isRecording: Bool, recordingProjectId: String?, projectId: String?) -> RecordingState {
        guard isRecording else { return .idle }
        if let projectId, recordingProjectId == projectId { return .recordingHere }
        return .recordingElsewhere
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.layoutDirection) private var layoutDirection

    let service: VoiceMemoService
    /// The open song's id; nil before the song is first saved.
    let projectId: String?
    /// The title of the song a take is recording for, for the disabled mic's value.
    var recordingSongTitle: (String) -> String = { _ in "another song" }
    /// The cluster sits on the leading edge (left hand in a left-to-right
    /// layout, right hand in a right-to-left one): the stop button stays at the
    /// leading edge and the pill grows toward the trailing side, the centre.
    var growsTowardTrailing = false
    /// Called at record time to obtain (or lazily create) the project for this recording.
    let ensureProjectId: () -> String?
    /// A tap while another song's take records: the editor names that song and offers Open and Stop.
    var onRecordingElsewhereTap: () -> Void = {}

    // MARK: - Animation state

    // Single progress value: 0 = fully idle, 1 = fully recording.
    // Driven by `isRecordingHere` via onChange below.
    @State private var progress: CGFloat = 0

    // Bar history is a scrolling level meter: newest sample lives at the right edge.
    private static let barCount = 22
    @State private var barHistory: [Float] = Array(
        repeating: 0,
        count: FloatingMicButton.barCount
    )
    @State private var barCursor = 0

    // MARK: - Layout constants

    // Idle circle diameter — matches Touch.comfortable token.
    private let idleSize: CGFloat = RhymeAITokens.Touch.comfortable          // 56
    private let recordingPillWidth: CGFloat = 220
    // Height stays constant — same as the idle circle.
    private let pillHeight: CGFloat = RhymeAITokens.Touch.comfortable         // 56

    // MARK: - Body

    var body: some View {
        ZStack(alignment: growsTowardTrailing ? .leading : .trailing) {
            // Background pill / circle — width interpolates with progress.
            Color.clear
                .frame(width: interpolatedWidth, height: pillHeight)
                .appearanceActionSurface(cornerRadius: RhymeAITokens.Radius.pill, isEnabled: !isRecordingElsewhere)
                .chromeShadow()

            // Content layer: idle glyph on the outer edge, recording controls
            // growing inward. Both are pinned to that edge so the pill expands
            // toward the centre while the stop button stays where it always was.
            HStack(spacing: 0) {
                if growsTowardTrailing {
                    stopButton
                    Spacer(minLength: 0)
                    recordingRegion
                } else {
                    recordingRegion
                    Spacer(minLength: 0)
                    stopButton
                }
            }
            .frame(width: interpolatedWidth, height: pillHeight)
            .clipShape(Capsule())
        }
        .frame(width: interpolatedWidth, height: pillHeight)
        // Shown mid-take (the cluster reappearing), the pill starts where the
        // take is rather than animating from idle.
        .onAppear { progress = isRecordingHere ? 1 : 0 }
        // React to this song's take with a spring animation. Switching songs
        // mid-take flips it too, so the pill folds back into the idle circle.
        .onChange(of: isRecordingHere) { _, isRecording in
            // Starting, the pill waits out UnBlock's wordmark fade (EditorView),
            // so UnBlock narrows as the pill widens and the pair never outgrows
            // the row; stopping, both springs already run together.
            let spring = RhymeAITokens.Motion.recording
            withAnimation(reduceMotion ? nil : (isRecording ? spring.delay(RhymeAITokens.Motion.feedbackDuration) : spring)) {
                progress = isRecording ? 1 : 0
            }
        }
        .task(id: isRecordingHere) {
            guard isRecordingHere else {
                barHistory = Array(repeating: 0, count: Self.barCount)
                barCursor = 0
                return
            }

            while isRecordingHere && !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 100_000_000)
                } catch {
                    break
                }

                guard isRecordingHere && !Task.isCancelled else { break }
                barHistory[barCursor] = service.averagePowerNormalized
                barCursor = (barCursor + 1) % Self.barCount
            }
        }
        // Permission denied alert lives here so the mic button is self-contained.
        .alert("Microphone Access Denied", isPresented: Bindable(service).permissionDenied) {
            Button("Open Settings") {
                #if canImport(UIKit)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
                #else
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                    NSWorkspace.shared.open(url)
                }
                #endif
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow microphone access in Settings to record voice memos.")
        }
    }

    // MARK: - Recording state

    private var recordingState: RecordingState {
        Self.recordingState(
            isRecording: service.isRecording,
            recordingProjectId: service.recordingProjectId,
            projectId: projectId
        )
    }

    private var isRecordingHere: Bool { recordingState == .recordingHere }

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

    /// The 44-point control stays centred in the fixed outer slot while the
    /// recording content expands beside it.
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
                    .foregroundStyle(isRecordingElsewhere ? appearance.palette.secondaryInk : appearance.palette.onAction)
                    .opacity(Double(max(0, 1 - progress * 2.5)))
                    .scaleEffect(max(0.6, 1 - Double(progress) * 0.4))

                // Stop glyph: the press stops the take and saves it, like every other stop control.
                Image(systemName: "stop.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(appearance.palette.onAction)
                    .opacity(Double(max(0, progress * 2.5 - 1.5)))
                    .scaleEffect(max(0.6, Double(progress) * 0.9 + 0.1))
                    .background(
                        Circle()
                            .fill(appearance.palette.recording.opacity(min(0.85, Double(progress))))
                            .frame(
                                width: RhymeAITokens.Touch.minimum,
                                height: RhymeAITokens.Touch.minimum
                            )
                    )
            }
            .frame(
                width: RhymeAITokens.Touch.minimum,
                height: RhymeAITokens.Touch.minimum
            )
            // Busy, not dead: a small recording dot says a take is running elsewhere.
            .overlay(alignment: .topTrailing) {
                if isRecordingElsewhere {
                    Circle()
                        .fill(appearance.palette.recording)
                        .frame(width: RhymeAITokens.Spacing.xs, height: RhymeAITokens.Spacing.xs)
                        .padding(RhymeAITokens.Spacing.xs)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: idleSize, height: pillHeight)
        .accessibilityLabel(isRecordingHere ? "Stop recording" : isRecordingElsewhere ? "Recording in another song" : "Record voice memo")
        .accessibilityValue(elsewhereStatus)
        .accessibilityHint(isRecordingElsewhere ? "Shows options to open or stop that recording." : "")
        .accessibilityIdentifier("micButton")
    }

    // Recording region — spectralizer + timer, beside the stop button.
    // Fades in once the pill is mostly stretched (progress > 0.55).
    @ViewBuilder
    private var recordingRegion: some View {
        if progress > 0.01 {
            HStack(spacing: 0) {
                if growsTowardTrailing { elapsedLabel }
                spectralBars
                if !growsTowardTrailing { elapsedLabel }
            }
            .padding(growsTowardTrailing ? .trailing : .leading, RhymeAITokens.Spacing.sm)
            .opacity(recordingContentOpacity)
            .frame(width: max(0, interpolatedWidth - idleSize), alignment: growsTowardTrailing ? .trailing : .leading)
            .clipped()
            .transition(.opacity)
        }
    }

    private var elapsedLabel: some View {
        Text(formattedElapsed)
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            .foregroundStyle(appearance.palette.onAction)
            .monospacedDigit()
            .fixedSize()
            .frame(width: RhymeAITokens.Touch.minimum, alignment: .center)
    }

    // MARK: - Interpolated layout

    private var interpolatedWidth: CGFloat {
        idleSize + (recordingPillWidth - idleSize) * progress
    }

    // Recording content (bars + timer) fades in after the pill is ~60% stretched.
    private var recordingContentOpacity: Double {
        let fadeStart = 0.55
        let fadeEnd   = 0.85
        return max(0, min(1, (Double(progress) - fadeStart) / (fadeEnd - fadeStart)))
    }

    // MARK: - Spectral bars

    private var spectralBars: some View {
        Canvas { ctx, size in
            let n = barHistory.count
            guard n > 0, size.width > 0 else { return }

            let pitch = size.width / CGFloat(n)
            let barW = pitch * 0.6

            for i in barHistory.indices {
                let sample = barHistory[(barCursor + i) % n]
                let h = max(2, CGFloat(sample) * size.height)
                let x = CGFloat(i) * pitch + (pitch - barW) / 2
                let rect = CGRect(
                    x: x,
                    y: (size.height - h) / 2,
                    width: barW,
                    height: h
                )
                ctx.fill(
                    Path(roundedRect: rect, cornerRadius: barW / 2),
                    with: .color(appearance.palette.onAction.opacity(0.9))
                )
            }
        }
        .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24)
        // Canvas draws unmirrored, so flip it when the stop button is physically
        // left: the newest bar then sits beside the time and Stop (Android: scaleX -1).
        .scaleEffect(x: stopOnPhysicalLeft ? -1 : 1, y: 1)
    }

    /// Stop sits at the physical left edge (left hand, in either layout direction).
    private var stopOnPhysicalLeft: Bool {
        growsTowardTrailing != (layoutDirection == .rightToLeft)
    }

    // MARK: - Time formatter

    private var formattedElapsed: String {
        VoiceMemoRecordingBar.elapsedText(service.recordingElapsed)
    }
}
