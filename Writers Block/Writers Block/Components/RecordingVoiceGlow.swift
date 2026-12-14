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
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The take's clock as m:ss, centred over the rainbow while the UnBlock pill records.
/// The visual text is hidden from accessibility because the UnBlock button exposes the
/// formatted elapsed time with `.updatesFrequently`.
struct RecordingElapsedTimer: View {
    static func accessibilityValue(isRecording: Bool, elapsed: TimeInterval) -> String {
        isRecording ? "Recording, \(VoiceMemoClock.text(elapsed))" : ""
    }

    @Environment(\.appAppearanceStyle) private var appearance
    @State private var displayedElapsed: TimeInterval = 0
    let service: VoiceMemoService
    var compact = false

    var body: some View {
        Text(VoiceMemoClock.text(displayedElapsed))
            .font(compact ? .footnote.weight(.semibold) : .body.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(appearance.palette.primaryInk)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                displayedElapsed = service.recordingElapsed
            }
            .onChange(of: service.recordingElapsed) { _, next in
                if service.isRecording {
                    displayedElapsed = next
                }
            }
    }
}
