/// What opening One Liners starts at once: the keyboard up in a new line (default)
/// or a take already recording. Android mirror: `OneLinerInstantAction`.
/// Explicit Record and Type requests ignore this and open what they ask for.
enum OneLinerInstantAction: String, CaseIterable, Hashable, Identifiable {
    case keyboard
    case mic

    static let storageKey = "oneLinerInstantAction"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .keyboard: "Keyboard"
        case .mic: "Mic"
        }
    }

    var captureMode: OneLinerCaptureMode {
        switch self {
        case .keyboard: .type
        case .mic: .record
        }
    }

    static func resolve(_ rawValue: String?) -> Self {
        rawValue.flatMap(Self.init(rawValue:)) ?? .keyboard
    }
}
