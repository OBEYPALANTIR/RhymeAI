import SwiftUI
import VoiceGlowKit

/// Keep the label mounted for the entire dissolve, but run the shader only during a take.
struct RecordingVoiceGlow: View {
    static let type: VoiceGlowType = .standard
    static let cornerRadius: Double = 20

    let service: VoiceMemoService
    let active: Bool

    var body: some View {
        Color.clear
            .overlay {
                if active {
                    VoiceGlow(
                        type: Self.type,
                        levelProvider: { Double(service.averagePowerNormalized) },
                        cornerRadius: Self.cornerRadius
                    ) {
                        Color.clear
                    }
                    .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
