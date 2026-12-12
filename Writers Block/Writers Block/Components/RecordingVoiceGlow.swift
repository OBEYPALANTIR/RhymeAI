import SwiftUI
import VoiceGlowKit

/// Keep the label mounted for the entire dissolve, but run the shader only during a take.
struct RecordingVoiceGlow: View {
    let service: VoiceMemoService
    let active: Bool

    var body: some View {
        Color.clear
            .overlay {
                if active {
                    VoiceGlow(
                        type: .standard,
                        levelProvider: { Double(service.averagePowerNormalized) },
                        cornerRadius: 20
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
