import SwiftUI
import VoiceGlowKit
import VoicePositionBridge

/// The sound-reactive rainbow that fills the UnBlock pill while a take records into
/// the open song, driven by the live mic level. It mounts only while recording or
/// finishing its 0.5 s fade-out, so VoiceGlow's TimelineView never ticks on an idle
/// editor. The caller clips it to the pill.
struct RecordingVoiceGlow: View {
    /// The library's `pill` host preset, tuned for a ~150×44 recording chip, close to
    /// the 56 pt-tall UnBlock pill. Geometry and strength stay the preset's.
    static let type: VoiceGlowType = .pill

    /// Three documented knobs retuned for a mic level: a quick 0.095 s attack, a 0.3
    /// noise gate (about -42 dB on the -60…0 dB level both platforms feed in) so room
    /// noise reads as silence and speech clearly swells, and a 0.3 idle so the silent
    /// glow still breathes faintly. Matches Android `RecordingVoiceBeamOptions`.
    static let options: VoiceGlowOptions = {
        var options = VoiceGlowOptions()
        options.attack = 0.095
        options.threshold = 0.3
        options.idle = 0.3
        return options
    }()

    /// The live timer sits on a tight capsule behind its digits only, so the rainbow
    /// stays visible around it; 85% canvas keeps the digits above 4.5:1 over any glow
    /// colour. Matches Android `recordingTimerBackingAlpha`.
    static let timerBackingOpacity: Double = 0.85

    /// The dark-theme preset on every appearance: its saturated palette reads as a
    /// rainbow on the light frosted pill too, where the light theme's pastel lobes and
    /// white epicentre wash read as a faint tint. Matches Android
    /// `RecordingVoiceBeamDarkGlow`.
    static let theme: VoiceGlowTheme = .dark

    /// Delay before unmounting VoiceGlow after recording stops so its 0.5 s
    /// fade-out finishes without leaving its internal TimelineView ticking idle.
    static func unmountDelayNanoseconds(reduceMotion: Bool) -> UInt64 {
        reduceMotion ? 0 : 600_000_000
    }

    /// Maps live VoicePosition readings (iPhone stereo pan + desk distance)
    /// into a `VoiceGlowMotion` so the recording beam leans toward the speaker
    /// and subtly gathers when the voice sounds far. Returns `.rest` when
    /// quiet, mono, unavailable, or under Reduce Motion.
    static func motion(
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

    let service: VoiceMemoService
    /// A take is recording into the open song.
    let active: Bool
    let cornerRadius: Double

    @State private var mounted = false

    var body: some View {
        Color.clear
            .overlay {
                if mounted {
                    VoiceGlow(
                        type: Self.type,
                        levelProvider: { Double(service.averagePowerNormalized) },
                        motion: {
                            Self.motion(
                                pan: service.voicePosition.pan,
                                soundsFar: service.voicePosition.soundsFar,
                                distanceBelief: service.voicePosition.distanceBelief,
                                reduceMotion: reduceMotion
                            )
                        },
                        active: active,
                        colorVariant: .colorful,
                        theme: Self.theme,
                        cornerRadius: cornerRadius,
                        options: Self.options
                    ) {
                        Color.clear
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Shown mid-take (the cluster reappearing), the glow starts lit.
            .onAppear { mounted = active }
            .task(id: active) {
                if active {
                    mounted = true
                } else if mounted {
                    let delay = Self.unmountDelayNanoseconds(reduceMotion: reduceMotion)
                    if delay > 0 {
                        try? await Task.sleep(nanoseconds: delay)
                    }
                    guard !Task.isCancelled, !active else { return }
                    mounted = false
                }
            }
    }
}

/// The live elapsed timer that takes the UnBlock wordmark's place while recording:
/// tabular monospaced digits on a tight capsule behind the digits only.
struct RecordingTimerLabel: View {
    @Environment(\.appAppearanceStyle) private var appearance
    let elapsed: TimeInterval

    var body: some View {
        Text(VoiceMemoRecordingBar.elapsedText(elapsed))
            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(appearance.palette.primaryInk)
            .lineLimit(1)
            .minimumScaleFactor(0.70)
            .padding(.horizontal, RhymeAITokens.Spacing.xxs)
            .padding(.vertical, 2)
            .background(appearance.palette.canvas.opacity(RecordingVoiceGlow.timerBackingOpacity), in: Capsule())
    }
}
