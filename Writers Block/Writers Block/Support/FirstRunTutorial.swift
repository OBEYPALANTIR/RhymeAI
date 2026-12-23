import Foundation

/// The first-run tutorial's pages, in order. Android's `TutorialPage` carries the same words.
enum TutorialPage: Int, CaseIterable {
    case welcome, startSong, oneLiners, unBlock, backup

    var title: String {
        switch self {
        case .welcome: "Welcome to Writers Block"
        case .startSong: "Start a song"
        case .oneLiners: "Catch a line before it goes"
        case .unBlock: "Stuck? UnBlock it"
        case .backup: "Keep your songs safe"
        }
    }

    var body: String {
        switch self {
        case .welcome:
            return "A space for your next song. Take a quick look around, or skip straight to writing."
        case .startSong:
            #if os(macOS)
            return "Click New Song in the sidebar, import one, or pick a template."
            #else
            return "Tap the feather to start a new song, import one, or pick a template."
            #endif
        case .oneLiners:
            return "Say it or type it in One Liners. Send it to a song when you’re ready."
        case .unBlock:
            return "UnBlock suggests your next line. With an on-device model, your lyrics stay on this device."
        case .backup:
            return "Turn on Backup in Settings to save your songs and recordings to your Google Drive."
        }
    }

    var primaryAction: String {
        switch self {
        case .welcome: "Show me around"
        case .backup: "Start writing"
        default: "Next"
        }
    }

    var next: TutorialPage? { TutorialPage(rawValue: rawValue + 1) }
    var previous: TutorialPage? { TutorialPage(rawValue: rawValue - 1) }
}

/// Whether this launch opens on the tutorial.
enum FirstRunTutorial {
    static let seenKey = "firstRunTutorialSeen"

    enum Decision: Equatable {
        case show
        /// Someone who already has work here is not new: never offer it by itself.
        case markSeen
        /// Something else has the screen, or the library cannot be read; ask again next launch.
        case leave
    }

    /// `libraryCount` is every song and One Liner, Trash included; nil when it cannot be read.
    static func decide(seen: Bool, libraryCount: Int?, busy: Bool) -> Decision {
        if seen { return .leave }
        guard let libraryCount else { return .leave }
        if libraryCount > 0 { return .markSeen }
        return busy ? .leave : .show
    }
}
