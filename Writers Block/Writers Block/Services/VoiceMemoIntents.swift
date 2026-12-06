import AppIntents
import Foundation
import Observation

// Built into the app and the widget extension: the voice memo Live Activity names
// these, and the app runs them.

/// What the voice memo Live Activity asks the app to do.
enum VoiceMemoPendingAction: String, CaseIterable {
    /// Open the song the take records into (tapping the activity).
    case openRecording = "open"
    /// Stop the take and save it to its song (the activity's Stop).
    case stopRecording = "stop"

    static let urlHost = "voice-memo"

    /// `writersblock://voice-memo/open`; a bare `writersblock://voice-memo` opens too.
    init?(url: URL) {
        guard url.scheme?.lowercased() == OneLinerPendingAction.urlScheme, url.host?.lowercased() == Self.urlHost else { return nil }
        let route = url.pathComponents.dropFirst().first?.lowercased() ?? Self.openRecording.rawValue
        guard let action = Self(rawValue: route), action.url != nil else { return nil }
        self = action
    }

    /// Nil for `stopRecording`, which only the activity's intent asks for.
    var url: URL? {
        self == .stopRecording ? nil : URL(string: "\(OneLinerPendingAction.urlScheme)://\(Self.urlHost)/\(rawValue)")
    }
}

/// The hand-off from the Live Activity to the app. An open stays pending until the
/// root view takes it; a Stop runs at once, so it works from the Lock Screen with
/// the app in the background.
@Observable
final class VoiceMemoRouter {
    static let shared = VoiceMemoRouter()

    private(set) var pending: VoiceMemoPendingAction?
    /// Stops the take recording now and saves it to its song; false when none is.
    /// Set by the app once it can record.
    @ObservationIgnored var stopHandler: (() -> Bool)?

    /// False only for a Stop that found nothing recording.
    @discardableResult
    func request(_ action: VoiceMemoPendingAction) -> Bool {
        guard action == .stopRecording else {
            pending = action
            return true
        }
        return stopHandler?() ?? false
    }

    /// Clears and reports the pending action when it is `action`.
    func take(_ action: VoiceMemoPendingAction) -> Bool {
        guard pending == action else { return false }
        pending = nil
        return true
    }
}

#if os(iOS)
/// The Live Activity's Stop. Runs in the app: the take recording is stopped and
/// saved; with nothing recording (the app was not running) the activity just ends.
struct StopVoiceMemoIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Voice Memo"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        if !VoiceMemoRouter.shared.request(.stopRecording) {
            await VoiceMemoActivityAttributes.endAll()
        }
        return .result()
    }
}
#endif
