import AVFoundation
import SwiftUI
import VoiceGlowKit
import VoicePositionBridge

// IDLE STATE  — circular mic icon (56 pt, matches pill corner-radius family).
//
// ON RECORD PRESS — single animatable `progress` (0 → 1) drives everything
// in one spring so nothing can desync:
//   • Pill width:    comfortable (56) → recordingPillWidth (~220 pt)
//   • Glyph:        mic.fill crossfades to stop.fill (the press stops and saves the take)
//   • Glow / timer: VoiceGlow blooms along the bottom edge; timer fades in once progress > 0.55
//
// ON STOP PRESS — progress reverses (1 → 0), timer fades out first, VoiceGlow
// fades out smoothly, then pill contracts back to circle, glyph reverts.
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

    /// Hand-tuned Libraries.dev Studio VoiceBeam configuration kept exact.
    static let voiceGlowOptions: VoiceGlowOptions = {
        var options = VoiceGlowOptions()
        options.attack = 0.095
        options.strength = 0.39
        options.scale = 1.25
        return options
    }()

    /// Matches the VoiceGlow theme to the frosted mic pill's own background
    /// luminance (light frosted canvas on Ink/Paper, dark frosted canvas on Graphite).
    static func voiceGlowTheme(for appearance: AppAppearanceStyle) -> VoiceGlowTheme {
        appearance == .graphite ? .dark : .light
    }

    /// Delay before unmounting VoiceGlow after recording stops so its 0.5 s
    /// fade-out finishes without leaving its internal TimelineView ticking idle.
    static func glowUnmountDelayNanoseconds(reduceMotion: Bool) -> UInt64 {
        reduceMotion ? 0 : 600_000_000
    }

    /// Maps live VoicePosition readings (iPhone stereo pan + desk distance)
    /// into a `VoiceGlowMotion` so the recording beam leans toward the speaker
    /// and subtly gathers when the voice sounds far. Returns `.rest` when
    /// quiet, mono, unavailable, or under Reduce Motion.
    static func voiceGlowMotion(
        pan: Double?,
        soundsFar: Bool,
        distanceBelief: Double?,
        reduceMotion: Bool
    ) -> VoiceGlowMotion {
        guard !reduceMotion else { return .rest }
        let clampedPan = pan.map { min(max($0, -1), 1) } ?? 0
        let rawFar: Double = {
            if let belief = distanceBelief {
                return min(max(belief, 0), 1)
            }
            return soundsFar ? 0.65 : 0
        }()
        // Smoothstep avoids any discontinuity as distance belief crosses the far threshold.
        let farFactor = rawFar * rawFar * (3 - 2 * rawFar)
        guard abs(clampedPan) > 0.001 || farFactor > 0.001 else { return .rest }
        return VoiceGlowMotion(
            gather: farFactor * 0.35,
            offset: clampedPan * 0.42,
            stretch: farFactor * 0.25,
            heldLevel: farFactor * 0.22,
            cornerFollow: 0
        )
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance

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
    // Mounts VoiceGlow only while recording or finishing its 0.5 s fade-out so
    // upstream VoiceGlow's TimelineView does not keep ticking on an idle editor.
    @State private var glowMounted = false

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
            // Keep `.frostedChromePill` outside the glow overlay so its
            // `.background` shadow stays static while animated glow frames draw
            // above the frost fill and underneath the crisp hairline border.
            Color.clear
                .frame(width: interpolatedWidth, height: pillHeight)
                .overlay {
                    if glowMounted {
                        VoiceGlow(
                            type: .standard,
                            levelProvider: { Double(service.averagePowerNormalized) },
                            motion: {
                                Self.voiceGlowMotion(
                                    pan: service.voicePosition.pan,
                                    soundsFar: service.voicePosition.soundsFar,
                                    distanceBelief: service.voicePosition.distanceBelief,
                                    reduceMotion: reduceMotion
                                )
                            },
                            active: isRecordingHere,
                            colorVariant: .colorful,
                            theme: Self.voiceGlowTheme(for: appearance),
                            cornerRadius: Double(RhymeAITokens.Radius.pill),
                            options: Self.voiceGlowOptions
                        ) {
                            Color.clear
                        }
                        .clipShape(Capsule(style: .circular))
                    }
                }
                .frostedChromePill(isEnabled: !isRecordingElsewhere)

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
        .onAppear {
            progress = isRecordingHere ? 1 : 0
            glowMounted = isRecordingHere
        }
        // Unmount VoiceGlow after its 0.5 s fade-out completes so its internal
        // TimelineView pauses completely when idle.
        .task(id: isRecordingHere) {
            if isRecordingHere {
                glowMounted = true
            } else if glowMounted {
                let delay = Self.glowUnmountDelayNanoseconds(reduceMotion: reduceMotion)
                if delay > 0 {
                    try? await Task.sleep(nanoseconds: delay)
                }
                guard !Task.isCancelled, !isRecordingHere else { return }
                glowMounted = false
            }
        }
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
                    .foregroundStyle(isRecordingElsewhere ? appearance.palette.secondaryInk : appearance.palette.primaryInk)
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

    // Recording region — timer anchored away from the stop button so the
    // VoiceGlow beam has unobstructed breathing room across the pill centre.
    // Fades in once the pill is mostly stretched (progress > 0.55).
    @ViewBuilder
    private var recordingRegion: some View {
        if progress > 0.01 {
            HStack(spacing: 0) {
                if growsTowardTrailing { Spacer(minLength: 0) }
                elapsedLabel
                if !growsTowardTrailing { Spacer(minLength: 0) }
            }
            .padding(growsTowardTrailing ? .trailing : .leading, RhymeAITokens.Spacing.md)
            .opacity(recordingContentOpacity)
            .frame(width: max(0, interpolatedWidth - idleSize), alignment: growsTowardTrailing ? .trailing : .leading)
            .clipped()
            .transition(.opacity)
        }
    }

    private var elapsedLabel: some View {
        Text(formattedElapsed)
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            .foregroundStyle(appearance.palette.primaryInk)
            .monospacedDigit()
            .fixedSize()
            .frame(minWidth: RhymeAITokens.Touch.minimum, alignment: growsTowardTrailing ? .trailing : .leading)
    }

    // MARK: - Interpolated layout

    private var interpolatedWidth: CGFloat {
        idleSize + (recordingPillWidth - idleSize) * progress
    }

    // Recording content (timer) fades in after the pill is ~60% stretched.
    private var recordingContentOpacity: Double {
        let fadeStart = 0.55
        let fadeEnd   = 0.85
        return max(0, min(1, (Double(progress) - fadeStart) / (fadeEnd - fadeStart)))
    }

    // MARK: - Time formatter

    private var formattedElapsed: String {
        VoiceMemoRecordingBar.elapsedText(service.recordingElapsed)
    }
}
