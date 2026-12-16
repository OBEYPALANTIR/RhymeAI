import SwiftUI
import VoiceGlowKit

/// Keep the label mounted for the entire dissolve, but run the shader only during a take.
struct RecordingVoiceGlow: View {
    static let type: VoiceGlowType = .pill

    /// The Libraries.dev Studio Voice tune for the UnBlock pill (Type: Pill). The stock
    /// pill packs its lobes into the centre; scale 1 lays them across the whole pill,
    /// spread and flow carry the colours out to both ends and keep them drifting, and a
    /// low bend drops the centre hump. Android's `VoiceBeamEffect` mirrors these values.
    static let options: VoiceGlowOptions = {
        var options = VoiceGlowOptions()
        options.attack = 0.12
        options.release = 0.45
        options.scale = 1
        options.reach = 1.2
        options.spread = 1.5
        options.flow = 120
        options.bend = 8
        return options
    }()

    /// The shader's rounded-rect clip does not clamp its radius, so pass the capsule's own.
    static func cornerRadius(for size: CGSize) -> Double {
        Double(min(size.width, size.height)) / 2
    }

    let service: VoiceMemoService
    let active: Bool

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .overlay {
                    if active {
                        VoiceGlow(
                            type: Self.type,
                            levelProvider: { Double(service.averagePowerNormalized) },
                            cornerRadius: Self.cornerRadius(for: proxy.size),
                            options: Self.options
                        ) {
                            Color.clear
                        }
                        .transition(.opacity)
                        RecordingSpectrumRim(service: service)
                            .transition(.opacity)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A thin rainbow along the pill's bottom edge that brightens with the live level.
private struct RecordingSpectrumRim: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appAppearanceStyle) private var appearance
    let service: VoiceMemoService

    static let colors: [Color] = [
        Color(red: 200 / 255, green: 120 / 255, blue: 1).opacity(0),
        Color(hex: 0xD58CFF), Color(hex: 0xFF7AB8), Color(hex: 0xFFB36B), Color(hex: 0xFFE48A),
        Color(hex: 0x8FF0B8), Color(hex: 0x6FD3FF),
        Color(red: 111 / 255, green: 211 / 255, blue: 1).opacity(0)
    ]

    /// The rim's opacity for a 0...1 level: always faintly there, bright on a loud note.
    static func opacity(level: Double) -> Double { 0.12 + 0.7 * max(0, min(1, level)) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { _ in
            GeometryReader { proxy in
                LinearGradient(colors: Self.colors, startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 0.72, height: 3)
                    .blur(radius: 1)
                    .opacity(Self.opacity(level: reduceMotion ? 0.3 : Double(service.averagePowerNormalized)))
                    .blendMode(appearance.palette.isDark ? .screen : .normal)
                    .position(x: proxy.size.width / 2, y: proxy.size.height - 1.5)
            }
        }
    }
}

/// The UnBlock ⇄ timer odometer. Starting a take: the scribble un-writes right to
/// left, the letters roll up and out left to right, the pencil slides toward where
/// the colon lands, then the clock's digits roll up into place from the centre out.
/// Stopping runs it backwards. Reduce Motion keeps the fades and drops the travel.
enum UnBlockOdometer {
    /// How far a letter rolls up as it leaves.
    static let letterRise: CGFloat = -7
    /// How far below its place a clock digit starts.
    static let digitDrop: CGFloat = 8
    static let letterStagger: TimeInterval = 0.015
    /// The settle curve every incoming piece lands on.
    static func settle(duration: TimeInterval = 0.26) -> Animation { .timingCurve(0.2, 0.9, 0.3, 1.05, duration: duration) }
    static func exit(duration: TimeInterval) -> Animation { .timingCurve(0.4, 0, 1, 1, duration: duration) }

    /// Letters leave left to right at once; they return the same way after the clock clears.
    static func letterDelay(index: Int, recording: Bool) -> TimeInterval {
        (recording ? 0 : 0.1) + Double(index) * letterStagger
    }

    /// Digits land from the centre out: the colon at 160 ms, its neighbours at 200 ms,
    /// the outer digits at 240 ms. They leave together.
    static func digitDelay(index: Int, colonIndex: Int, recording: Bool) -> TimeInterval {
        guard recording else { return 0 }
        switch abs(index - colonIndex) {
        case 0: return 0.16
        case 1: return 0.2
        default: return 0.24
        }
    }

    /// The scribble un-writes over 140 ms at once, and draws back over 220 ms after 220 ms.
    static func scribble(recording: Bool) -> Animation {
        recording ? exit(duration: 0.14) : .timingCurve(0.4, 0, 0.2, 1, duration: 0.22).delay(0.22)
    }

    /// The pencil slides right and shrinks away over 200 ms; it returns 80 ms after stop.
    static func pencil(recording: Bool) -> Animation {
        recording ? .timingCurve(0.4, 0, 0.2, 1, duration: 0.2) : settle().delay(0.08)
    }
    static let pencilTravel: CGFloat = 40
    static let pencilScale: CGFloat = 0.3

    /// The clock as tabular MM:SS.
    static func clockText(_ elapsed: TimeInterval) -> String {
        let seconds = max(0, Int(elapsed.isFinite ? elapsed : 0))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

/// The take's clock as MM:SS, centred over the rainbow while the UnBlock pill records;
/// each character rolls in on the odometer. The visual text is hidden from
/// accessibility because the UnBlock button exposes the elapsed time with `.updatesFrequently`.
struct RecordingElapsedTimer: View {
    static func accessibilityValue(isRecording: Bool, elapsed: TimeInterval) -> String {
        isRecording ? "Recording, \(VoiceMemoClock.text(elapsed))" : ""
    }

    @Environment(\.appAppearanceStyle) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedElapsed: TimeInterval = 0
    @State private var digitsMounted = false
    @State private var digitsVisible = false
    let service: VoiceMemoService
    /// The take is recording into this song: the digits are in place.
    let showing: Bool
    var compact = false

    var body: some View {
        Group {
            if digitsMounted {
                let characters = Array(UnBlockOdometer.clockText(displayedElapsed))
                let colon = characters.firstIndex(of: ":") ?? characters.count / 2
                HStack(spacing: 0) {
                    ForEach(Array(characters.enumerated()), id: \.offset) { index, character in
                        Text(String(character))
                            .opacity(digitsVisible ? 1 : 0)
                            .offset(y: digitsVisible || reduceMotion ? 0 : UnBlockOdometer.digitDrop)
                            .animation(
                                (digitsVisible ? UnBlockOdometer.settle() : UnBlockOdometer.exit(duration: 0.16))
                                    .delay(UnBlockOdometer.digitDelay(index: index, colonIndex: colon, recording: digitsVisible)),
                                value: digitsVisible
                            )
                    }
                }
                .font(compact ? .footnote.weight(.semibold) : .body.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(appearance.palette.primaryInk)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .task(id: showing) {
            if showing {
                displayedElapsed = service.recordingElapsed
                digitsMounted = true
                await Task.yield()
                guard !Task.isCancelled else { return }
                digitsVisible = true
            } else {
                digitsVisible = false
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 50 : 240))
                if !Task.isCancelled && !showing { digitsMounted = false }
            }
        }
        // Holds its last tick while the digits leave, so stop never flashes 00:00.
        .onChange(of: service.recordingElapsed) { _, next in
            if service.isRecording {
                displayedElapsed = next
            }
        }
    }
}
