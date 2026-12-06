import Foundation

/// A voice memo's clock as m:ss, as the mic pill, the bar and the Live Activity show it.
nonisolated enum VoiceMemoClock {
    static func text(_ elapsed: TimeInterval) -> String {
        let total = max(0, Int(elapsed))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#if os(iOS)
import ActivityKit

/// The Live Activity while a song's voice memo records. Off the song's editor the
/// take has no pill on screen, so the Lock Screen, Notification Center and the
/// Dynamic Island carry it: the song, the clock, and Stop.
// Encoded and read off the main actor by ActivityKit.
nonisolated struct VoiceMemoActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable {
            case recording
            /// A call, Siri or another app holds the microphone; the clock stands still.
            case paused
            /// Recording stopped; waiting for the audio file to finish and publish.
            case stopped
            /// The take finished and was published to its song.
            case saved
            /// Finishing or saving the take failed; its audio stays on the device.
            case failed
        }

        var songTitle: String
        var phase: Phase
        /// When a clock started from zero would read the audio captured now, so a
        /// system timer counting up from it stays right across a pause and resume.
        var timerAnchor: Date
        /// The audio captured when the take paused or ended; 0 while recording.
        var elapsedWhenPaused: TimeInterval

        /// The still clock for a take that is not recording.
        var pausedClockText: String { VoiceMemoClock.text(elapsedWhenPaused) }
    }

    /// The song the take is saved to.
    var projectId: String
    var startedAt: Date
    /// The app's `AppAppearanceStyle` raw value when the take started.
    var appearance: String

    /// Ends every voice memo activity at once: one left by an ended process, or a
    /// Stop with nothing recording.
    static func endAll() async {
        for activity in Activity<Self>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
