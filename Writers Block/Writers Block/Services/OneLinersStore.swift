import Foundation
import SwiftData

/// A save that failed after its take was adopted. `takeNowAt` is where the take
/// really is now (back in pending, or still in place when the move back failed),
/// so a retry adopts it from there.
struct OneLinerSaveFailure: Error {
    let underlying: Error
    let takeNowAt: URL?
}

enum OneLinersStoreError: LocalizedError, Equatable {
    /// An audio-only line has no words to put into a song.
    case noWords
    /// The open song could not be saved with the line, so nothing changed.
    case songNotSaved

    var errorDescription: String? {
        switch self {
        case .noWords: "Transcribe or type the words first."
        case .songNotSaved: "Couldn't add the line to the open song. Try again in a moment."
        }
    }
}

/// Reads and writes the One Liners pool. The views keep their own `@Query`
/// lists; this owns every change so trash, restore and send behave the same
/// from any screen. Audio lives in `audioRoot` (one file per line, named in
/// the row); takes being recorded stay in `pendingRoot` until a save adopts them.
struct OneLinersStore {
    let context: ModelContext
    var audioRoot: URL = OneLinersStore.defaultAudioRoot
    /// Tests swap these to make a save or a file move fail.
    var saveContext: (ModelContext) throws -> Void = { try $0.save() }
    var moveItem: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }
    /// Called after a line goes to Trash, so its expiry gets scheduled.
    var onTrashed: () -> Void = {}
    /// Where the widgets' snapshot is written after every saved change; nil writes none.
    var snapshotURL: URL? = OneLinersSnapshot.defaultURL
    var defaults: UserDefaults = .standard

    /// Beside the voice-memos root, outside any song's folder.
    nonisolated static var defaultAudioRoot: URL {
        RecordingFiles.memosRoot().deletingLastPathComponent().appendingPathComponent("one-liners", isDirectory: true)
    }

    static let pendingFolderName = "pending"
    static let deletingFolderName = "deleting"
    /// A take older than this in `pendingRoot` was left by an app that closed mid-capture.
    static let abandonedTakeAge: TimeInterval = 24 * 60 * 60
    /// A set-aside file no row names is removed once it is this old.
    static let orphanAudioAge: TimeInterval = 7 * 24 * 60 * 60

    var pendingRoot: URL {
        audioRoot.appendingPathComponent(Self.pendingFolderName, isDirectory: true)
    }

    /// Audio set aside by a delete until the row's removal is saved.
    var deletingRoot: URL {
        audioRoot.appendingPathComponent(Self.deletingFolderName, isDirectory: true)
    }

    func audioURL(fileName: String) -> URL {
        audioRoot.appendingPathComponent(fileName, isDirectory: false)
    }

    /// Newest first.
    func all() throws -> [OneLiner] {
        try context.fetch(FetchDescriptor<OneLiner>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
    }

    func search(_ query: String) throws -> [OneLiner] {
        Self.filter(try all(), query: query)
    }

    /// Case-insensitive substring match; a blank query keeps everything.
    static func filter(_ lines: [OneLiner], query: String) -> [OneLiner] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return lines }
        return lines.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    /// Saves a new line. A take is moved from its pending place into `audioRoot`
    /// first; if the save fails it is moved back and the failure says where the take
    /// is, so the caller still holds it.
    @discardableResult
    func add(text: String, take: URL? = nil, audioDuration: Double = 0, now: Date = Date()) throws -> OneLiner {
        var fileName: String?
        if let take {
            let name = take.lastPathComponent
            let destination = audioURL(fileName: name)
            try FileManager.default.createDirectory(at: audioRoot, withIntermediateDirectories: true)
            // A retry after a failed move back finds the take already in place.
            if take.standardizedFileURL != destination.standardizedFileURL {
                try moveItem(take, destination)
            }
            fileName = name
        }
        let line = OneLiner(
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now,
            audioFileName: fileName,
            audioDuration: audioDuration
        )
        context.insert(line)
        do {
            try save()
        } catch {
            guard let take, let fileName else { throw error }
            let adopted = audioURL(fileName: fileName)
            guard take.standardizedFileURL != adopted.standardizedFileURL else {
                throw OneLinerSaveFailure(underlying: error, takeNowAt: adopted)
            }
            let takeNowAt: URL
            do {
                try moveItem(adopted, take)
                takeNowAt = take
            } catch {
                takeNowAt = adopted  // still in place; a retry adopts it from here
            }
            throw OneLinerSaveFailure(underlying: error, takeNowAt: takeNowAt)
        }
        return line
    }

    /// New words for a line (typed after an audio-only capture, or a fix); the prosody follows.
    func updateText(_ line: OneLiner, to text: String) throws {
        let previous = line.text
        line.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        line.refreshProsody()
        do {
            try save()
        } catch {
            // A rollback does not put back values already set on a loaded model.
            line.text = previous
            line.refreshProsody()
            throw error
        }
        remember(.active, id: line.id)
    }

    @discardableResult
    func trash(_ line: OneLiner, now: Date = Date()) throws -> TrashedOneLiner {
        let trashed = TrashedOneLiner(oneLiner: line, deletedAt: now)
        let id = line.id
        // Ids are unique by this code, not the schema (CloudKit): one Trash copy per line.
        try context.fetch(FetchDescriptor<TrashedOneLiner>(predicate: #Predicate { $0.id == id })).forEach(context.delete)
        context.insert(trashed)
        context.delete(line)
        try save()
        onTrashed()
        return trashed
    }

    /// Restores the line and drops every Trash copy of it, including ones another
    /// device made, so no leftover copy can later expire the line's audio.
    @discardableResult
    func restore(_ trashed: TrashedOneLiner) throws -> OneLiner {
        let line = trashed.restoredOneLiner()
        let id = line.id
        try context.fetch(FetchDescriptor<OneLiner>(predicate: #Predicate { $0.id == id })).forEach(context.delete)
        try context.fetch(FetchDescriptor<TrashedOneLiner>(predicate: #Predicate { $0.id == id })).forEach(context.delete)
        context.insert(line)
        try save()
        remember(.active, id: id)
        return line
    }

    /// The audio is set aside first (unless another row still uses it), the row is
    /// removed, and only once that is saved does the set-aside file go. A failed save
    /// puts the file back beside the row it still belongs to.
    func permanentlyDelete(_ trashed: TrashedOneLiner) throws {
        var staged: (original: URL, aside: URL)?
        if let fileName = trashed.audioFileName, try !isAudioReferenced(fileName, besides: trashed) {
            let original = audioURL(fileName: fileName)
            if FileManager.default.fileExists(atPath: original.path) {
                let aside = deletingRoot.appendingPathComponent(fileName, isDirectory: false)
                try FileManager.default.createDirectory(at: deletingRoot, withIntermediateDirectories: true)
                try removeIfPresent(aside)
                try moveItem(original, aside)
                staged = (original, aside)
            }
        }
        let id = trashed.id
        context.delete(trashed)
        do {
            try save()
        } catch {
            if let staged { try? moveItem(staged.aside, staged.original) }
            throw error
        }
        remember(.deleted, id: id)
        // A leftover here is removed by the next reconcile.
        if let staged { try? FileManager.default.removeItem(at: staged.aside) }
    }

    func purgeExpired(now: Date = Date()) throws {
        let expired = try context.fetch(FetchDescriptor<TrashedOneLiner>(predicate: #Predicate { $0.deleteAfter <= now }))
        for trashed in expired { try permanentlyDelete(trashed) }
    }

    /// The next time a Trash copy expires, for the editor's Trash scheduler.
    func nextExpiry(after now: Date = Date()) -> Date? {
        var descriptor = FetchDescriptor<TrashedOneLiner>(
            predicate: #Predicate { $0.deleteAfter > now },
            sortBy: [SortDescriptor(\.deleteAfter, order: .forward)]
        )
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor).first)?.deleteAfter
    }

    /// Run at launch. Never deletes from the main folder: a take no row names may
    /// belong to a line iCloud has not delivered yet, so only delete forever and the
    /// Trash purge remove takes. A set-aside file a row still names (a delete that
    /// stopped before its save) goes back; other set-aside files go after a week, and
    /// pending takes an app left behind after a day.
    func reconcileAudioFiles(now: Date = Date()) throws {
        let lines = try context.fetch(FetchDescriptor<OneLiner>())
        let trashed = try context.fetch(FetchDescriptor<TrashedOneLiner>())
        let referenced = Set(lines.compactMap(\.audioFileName) + trashed.compactMap(\.audioFileName))
        for file in Self.files(in: deletingRoot) {
            let home = audioURL(fileName: file.lastPathComponent)
            if referenced.contains(file.lastPathComponent) {
                if !FileManager.default.fileExists(atPath: home.path) { try? moveItem(file, home) }
            } else {
                Self.remove(file, ifOlderThan: Self.orphanAudioAge, now: now)
            }
        }
        for take in Self.files(in: pendingRoot) {
            Self.remove(take, ifOlderThan: Self.abandonedTakeAge, now: now)
        }
    }

    private static func files(in folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles
        )) ?? []
    }

    private static func remove(_ file: URL, ifOlderThan age: TimeInterval, now: Date) {
        guard let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
              now.timeIntervalSince(modified) > age else { return }
        try? FileManager.default.removeItem(at: file)
    }

    func markUsed(_ line: OneLiner, projectId: String) throws {
        let previous = line.usedInProjectId
        line.usedInProjectId = projectId
        do {
            try save()
        } catch {
            line.usedInProjectId = previous
            throw error
        }
    }

    /// Puts the line into the song: at the editor's cursor when that song is the
    /// open one (one undoable edit, saved right away), otherwise as a new last line.
    /// Either the song and the used marker are both saved, or neither changes.
    func sendToSong(_ line: OneLiner, project: SongProject, editor: EditorViewModel?) throws {
        let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw OneLinersStoreError.noWords }
        let previousMarker = line.usedInProjectId
        let previous = (project.lyrics, project.updatedAt, project.precedenceRepaired)
        if let editor, editor.currentProjectId == project.id {
            // The marker is saved first: if that fails, nothing went into the song.
            try markUsed(line, projectId: project.id)
            editor.insertSuggestion(text)
            guard editor.flushCurrentDraft() else {
                // The failed draft save already wrote the song's loaded values, so the
                // song and the marker are put back explicitly before saving again.
                editor.undoLyrics()
                (project.lyrics, project.updatedAt, project.precedenceRepaired) = previous
                line.usedInProjectId = previousMarker
                try save()
                throw OneLinersStoreError.songNotSaved
            }
        } else {
            line.usedInProjectId = project.id
            project.lyrics = Self.appendingLine(text, to: project.lyrics)
            project.updatedAt = Date()
            project.precedenceRepaired = false  // an edit beats a repair (A37)
            do {
                try save()  // one save for the song and the marker
            } catch {
                // A rollback does not put back values already set on a loaded model.
                (project.lyrics, project.updatedAt, project.precedenceRepaired) = previous
                line.usedInProjectId = previousMarker
                throw error
            }
        }
    }

    static func appendingLine(_ line: String, to lyrics: String) -> String {
        if lyrics.isEmpty { return line }
        return lyrics.hasSuffix("\n") ? lyrics + line : lyrics + "\n" + line
    }

    private func isAudioReferenced(_ fileName: String, besides trashed: TrashedOneLiner) throws -> Bool {
        let name: String? = fileName
        if try context.fetchCount(FetchDescriptor<OneLiner>(predicate: #Predicate { $0.audioFileName == name })) > 0 {
            return true
        }
        return try context.fetch(FetchDescriptor<TrashedOneLiner>(predicate: #Predicate { $0.audioFileName == name }))
            .contains { $0.persistentModelID != trashed.persistentModelID }
    }

    private func removeIfPresent(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }

    /// The count, the newest lines and the appearance, as the widgets show them.
    func snapshot() throws -> OneLinersSnapshot {
        var newest = FetchDescriptor<OneLiner>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        newest.fetchLimit = OneLinersSnapshot.lineLimit
        return OneLinersSnapshot(
            count: try context.fetchCount(FetchDescriptor<OneLiner>()),
            lines: try context.fetch(newest).map {
                OneLinersSnapshot.Line(id: $0.id, text: $0.text, createdAt: $0.createdAt, hasAudio: $0.audioFileName != nil)
            },
            appearance: AppAppearanceStyle.resolve(UserDefaults.standard.string(forKey: AppAppearanceStyle.storageKey)).rawValue
        )
    }

    /// Keeps the widgets current. A failure here never fails the change that called it.
    func publishSnapshot() {
        guard let snapshotURL, let snapshot = try? snapshot() else { return }
        try? snapshot.publish(to: snapshotURL)
    }

    // v4 has no edit clock or permanent-deletion field for lines. Keep these
    // decisions local for the lifetime of a competing Trash copy.
    private enum Decision: String {
        case active, deleted
        var key: String { "oneLiners." + rawValue }
    }

    private func times(_ decision: Decision) -> [String: Date] {
        let cutoff = Date().addingTimeInterval(-trashRetentionInterval)
        return (defaults.dictionary(forKey: decision.key) as? [String: Date] ?? [:]).filter { $0.value > cutoff }
    }

    private func remember(_ decision: Decision, id: String) {
        var entries = times(decision)
        entries[id] = Date()
        defaults.set(entries, forKey: decision.key)
    }

    func eligibleInputs(_ inputs: [SyncBlob], local: [SyncOneLiner]) -> [SyncBlob] {
        let active = times(.active)
        let deleted = times(.deleted)
        let held = Set(local.filter { $0.trashedAt != nil }.map(\.id))
        let cutoff = Date().addingTimeInterval(-trashRetentionInterval).epochMilliseconds
        return inputs.map { input in
            var copy = input
            copy.oneLiners = input.oneLiners.filter { line in
                if let time = deleted[line.id], time.epochMilliseconds >= (line.trashedAt ?? line.createdAt) { return false }
                guard let trash = line.trashedAt else { return true }
                if held.contains(line.id) { return true }
                return trash > cutoff && (active[line.id]?.epochMilliseconds ?? -1) < trash
            }
            return copy
        }
    }

    static let didChange = Notification.Name("OneLinersStore.didChange")

    func backupRows(includeAudio: Bool) throws -> [SyncOneLiner] {
        guard context.container.schema.entitiesByName["OneLiner"] != nil else { return [] }
        func row(_ line: OneLiner, deleted: Date? = nil) throws -> SyncOneLiner {
            guard let duration = Int64(exactly: (line.audioDuration * 1000).rounded()) else {
                throw SyncManifestError.damaged
            }
            var result = SyncOneLiner(id: line.id, text: line.text, createdAt: line.createdAt.epochMilliseconds,
                                      audioDurationMs: duration, audioFileName: line.audioFileName,
                                      usedInProjectId: line.usedInProjectId, trashedAt: deleted?.epochMilliseconds)
            try result.validate()
            if includeAudio, let name = line.audioFileName, try RecordingFiles.exists(audioURL(fileName: name)) {
                let url = audioURL(fileName: name)
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true
                else { throw BackupError.unsafeArchive }
                let bytes = try RecordingFiles.facts(url).size
                // Keep the words and the file reference even when the audio
                // cannot travel. The backup report names omitted takes.
                guard (1...SyncRecording.maxBytes).contains(bytes) else { return result }
                result.audioBytes = bytes
                result.audioSha256 = try RecordingFiles.sha256(of: url)
                try result.validate()
            }
            return result
        }
        return try all().map { try row($0) } + context.fetch(FetchDescriptor<TrashedOneLiner>()).map {
            try row($0.restoredOneLiner(), deleted: $0.deletedAt)
        }
    }

    func apply(_ entries: [SyncOneLiner], over local: [SyncOneLiner]) throws {
        let previous = Dictionary(local.map { ($0.id, $0) }) { first, _ in first }
        for entry in entries {
            if let old = previous[entry.id] {
                guard old.trashedAt != entry.trashedAt || old.audioFileName != entry.audioFileName else { continue }
                let id = entry.id
                try context.fetch(FetchDescriptor<OneLiner>(predicate: #Predicate { $0.id == id })).forEach(context.delete)
                try context.fetch(FetchDescriptor<TrashedOneLiner>(predicate: #Predicate { $0.id == id })).forEach(context.delete)
            }
            insertRestored(entry)
        }
    }

    private func insertRestored(_ entry: SyncOneLiner) {
        // OneLiner.init refreshes the prosody cache using this device's dictionary.
        let line = OneLiner(id: entry.id, text: entry.text, createdAt: Date(millisecondsSince1970: entry.createdAt),
                            audioFileName: entry.audioFileName, audioDuration: Double(entry.audioDurationMs) / 1000,
                            usedInProjectId: entry.usedInProjectId)
        if let time = entry.trashedAt {
            context.insert(TrashedOneLiner(oneLiner: line, deletedAt: Date(millisecondsSince1970: time)))
        } else {
            context.insert(line)
        }
    }

    private func save() throws {
        do {
            try saveContext(context)
        } catch {
            context.rollback()
            throw error
        }
        publishSnapshot()
        NotificationCenter.default.post(name: Self.didChange, object: context.container)
    }
}
