import AVFoundation
import SwiftUI
import VoiceGlowKit
import VoicePositionBridge

// IDLE STATE  — circular mic icon (56 pt, the frosted chrome circle).
//
// ON RECORD PRESS — the button stays the same 56 pt circle; a single animatable
// `progress` (0 → 1) crossfades the glyph in one spring so nothing can desync:
//   • Glyph / timer: mic.fill scales and fades out while the live elapsed timer
//                    (monospaced, tabular) scales and fades in at the centre.
//   • Glow:          the colourful VoiceGlow blooms inside the circle, clipped to it.
//   • Tap:           stops and saves the take.
//
// ON STOP PRESS — progress reverses (1 → 0), the timer fades out, VoiceGlow fades
// out smoothly and unmounts, and the mic glyph returns.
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

    /// The library's `pill` host preset (tuned for a ~150×44 recording chip), so all
    /// seven rainbow lobes fit inside the 56 pt circle and the glow climbs from its
    /// bottom edge as the voice rises. Geometry and strength stay the preset's.
    static let voiceGlowType: VoiceGlowType = .pill

    /// Two documented knobs retuned for a mic level: a quick 0.095 s attack, and a
    /// 0.3 noise gate (about -42 dB on the -60…0 dB level both platforms feed in) so
    /// room noise reads as silence and speech clearly swells. Matches Android
    /// `MicPillVoiceBeamOptions`.
    static let voiceGlowOptions: VoiceGlowOptions = {
        var options = VoiceGlowOptions()
        options.attack = 0.095
        options.threshold = 0.3
        return options
    }()

    /// The live timer sits on a tight capsule behind its digits only, so the rainbow
    /// glow stays visible around it; 85% canvas keeps the digits above 4.5:1 over any
    /// glow colour. Matches Android `recordingTimerBackingAlpha`.
    static let timerBackingOpacity: Double = 0.85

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

    /// The mic is one fixed circle in every state; recording never widens it.
    static let diameter: CGFloat = RhymeAITokens.Touch.comfortable

    /// The mic glyph leaves first while the timer takes its place at the centre.
    static func glyphOpacity(progress: CGFloat) -> Double {
        Double(max(0, min(1, 1 - progress * 2.5)))
    }

    static func glyphScale(progress: CGFloat) -> Double {
        max(0.6, 1 - Double(progress) * 0.4)
    }

    static func timerOpacity(progress: CGFloat) -> Double {
        Double(max(0, min(1, progress * 2.5 - 1.5)))
    }

    static func timerScale(progress: CGFloat) -> Double {
        max(0.6, min(1, Double(progress) * 0.4 + 0.6))
    }

    /// Only a take recording into this song shows the live timer.
    static func showsTimer(_ state: RecordingState) -> Bool {
        state == .recordingHere
    }

    static func accessibilityLabel(for state: RecordingState) -> String {
        switch state {
        case .idle: "Record voice memo"
        case .recordingHere: "Stop recording"
        case .recordingElsewhere: "Recording in another song"
        }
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
    /// Called at record time to obtain (or lazily create) the project for this recording.
    let ensureProjectId: () -> String?
    /// A tap while another song's take records: the editor names that song and offers Open and Stop.
    var onRecordingElsewhereTap: () -> Void = {}

    // MARK: - Animation state

    // Single progress value: 0 = idle glyph, 1 = live timer.
    // Driven by `isRecordingHere` via onChange below.
    @State private var progress: CGFloat = 0
    // Mounts VoiceGlow only while recording or finishing its 0.5 s fade-out so
    // upstream VoiceGlow's TimelineView does not keep ticking on an idle editor.
    @State private var glowMounted = false

    // MARK: - Body

    var body: some View {
        stopButton
            .background {
                // Keep `.frostedChromePill` outside the glow overlay so its
                // `.background` shadow stays static while animated glow frames draw
                // above the frost fill and underneath the crisp hairline border.
                Color.clear
                    .overlay {
                        if glowMounted {
                            VoiceGlow(
                                type: Self.voiceGlowType,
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
                                cornerRadius: Double(Self.diameter / 2),
                                options: Self.voiceGlowOptions
                            ) {
                                Color.clear
                            }
                            .clipShape(Circle())
                        }
                    }
                    .frostedChromePill(isEnabled: !isRecordingElsewhere)
            }
            .frame(width: Self.diameter, height: Self.diameter)
            // Shown mid-take (the cluster reappearing), the circle starts where the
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
            // mid-take flips it too, so the timer folds back into the mic glyph.
            .onChange(of: isRecordingHere) { _, isRecording in
                withAnimation(reduceMotion ? nil : RhymeAITokens.Motion.recording) {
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

    /// The whole 56 pt circle is the control: the mic glyph while idle, the live
    /// timer while this song records. A press while recording stops and saves the take.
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

                // Live timer, centred in the circle; the press stops the take.
                if progress > 0 || isRecordingHere {
                    elapsedLabel
                        .opacity(Self.timerOpacity(progress: progress))
                        .scaleEffect(Self.timerScale(progress: progress))
                }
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
        // The timer is the button's value: VoiceOver reads it on focus without a
        // new announcement every second.
        .accessibilityValue(isRecordingHere ? formattedElapsed : elsewhereStatus)
        .accessibilityHint(isRecordingElsewhere ? "Shows options to open or stop that recording." : "")
        .accessibilityIdentifier("micButton")
    }

    /// Tabular monospaced digits keep the centred timer from jittering each
    /// second; it clamps Dynamic Type and shrinks slightly so `10:00` and longer
    /// still fit the fixed 56 pt circle on both iPhone and iPad, on a tight capsule
    /// behind the digits only so the colourful VoiceGlow shows around them.
    private var elapsedLabel: some View {
        Text(formattedElapsed)
            .font(.system(.footnote, design: .monospaced).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(appearance.palette.primaryInk)
            .lineLimit(1)
            .minimumScaleFactor(0.70)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .padding(.horizontal, RhymeAITokens.Spacing.xxs)
            .padding(.vertical, 2)
            .background(appearance.palette.canvas.opacity(Self.timerBackingOpacity), in: Capsule())
            .padding(.horizontal, RhymeAITokens.Spacing.xxs)
            .frame(width: Self.diameter, height: Self.diameter)
    }

    // MARK: - Time formatter

    private var formattedElapsed: String {
        VoiceMemoRecordingBar.elapsedText(service.recordingElapsed)
    }
}
