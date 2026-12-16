import Foundation
import SwiftData

@Model
final class SongProject {
    // NOTE: id is unique application-side. CloudKit-backed SwiftData stores
    // reject @Attribute(.unique), so uniqueness is enforced by the upsert
    // logic in EditorViewModel rather than the schema. Property defaults
    // are also required by CloudKit so that historical records sync cleanly.
    var id: String = ""
    var title: String = ""
    var lyrics: String = ""
    var theme: String = ""
    // Keep the CloudKit column primitive even when tags contain punctuation.
    private var tagData: Data = Data()
    var tags: [String] {
        get { tagData.isEmpty ? [] : (try? JSONDecoder().decode([String].self, from: tagData)) ?? [] }
        set { tagData = newValue.isEmpty ? Data() : (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
    var noteColor: String? = nil
    var updatedAt: Date = Date()
    /// A37: a time here was established for a missing one (A32), not by an edit.
    /// Of two repairs the smaller time wins; an edit beats a repair and clears it.
    var precedenceRepaired: Bool = false

    init(
        id: String = UUID().uuidString,
        title: String = "",
        lyrics: String = "",
        theme: String = "",
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.lyrics = lyrics
        self.theme = theme
        self.updatedAt = updatedAt
    }
}

enum SongSwatch: String, CaseIterable {
    case butter = "#fde7b6", sage = "#d2e5c5", sky = "#cddcee"
    case apricot = "#fbcdab", lilac = "#e4d3f2", rose = "#f6d0d8"

    var name: String {
        switch self {
        case .butter: "Butter"
        case .sage: "Sage"
        case .sky: "Sky"
        case .apricot: "Apricot"
        case .lilac: "Lilac"
        case .rose: "Rose"
        }
    }
}

extension SongProject {
    var swatch: SongSwatch {
        if let noteColor, let color = SongSwatch(rawValue: noteColor.lowercased()) { return color }
        // Swift's hashValue is randomized between launches.
        let seed = id.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return SongSwatch.allCases[Int(seed.magnitude % UInt(SongSwatch.allCases.count))]
    }

    var libraryTitle: String { title.isEmpty ? "Untitled Song" : title }

    static let maxTagLength = 32

    static func normalizedTag(_ input: String) -> String {
        let stripped = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .drop(while: { $0 == "#" })
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" }
        let trimmed = stripped.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return String(trimmed.prefix(maxTagLength))
    }

    static func sortedTags(_ songs: [SongProject]) -> [String] {
        var counts: [String: Int] = [:]
        for song in songs {
            for tag in Set(song.tags) { counts[tag, default: 0] += 1 }
        }
        return counts.keys.sorted {
            counts[$0] == counts[$1] ? $0 < $1 : counts[$0, default: 0] > counts[$1, default: 0]
        }
    }

    enum TagState { case off, mixed, full }

    static func tagState(_ tag: String, in songs: [SongProject]) -> TagState {
        let count = songs.count(where: { $0.tags.contains(tag) })
        return count == 0 ? .off : count == songs.count ? .full : .mixed
    }
}
