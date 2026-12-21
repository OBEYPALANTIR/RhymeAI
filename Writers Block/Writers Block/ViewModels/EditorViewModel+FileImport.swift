import Foundation
import UniformTypeIdentifiers

/// File imports shared by the songs drawer, the recordings sheet and the Mac
/// window's drop target, so each entry point reads files the same way.
extension EditorViewModel {
    /// Audio a recording can be imported from.
    static let importableAudioTypes: [UTType] = [.mpeg4Audio, .mp3, .wav, UTType(filenameExtension: "aac") ?? .audio]

    /// Reads a RhymeAI song JSON export and opens it as a song. Throws when the
    /// file cannot be read or is not a song export; false means the import was
    /// refused after reading (the outgoing draft could not be kept).
    func importSongFile(at url: URL) throws -> Bool {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let exported = try LyricsExporter.decodeJsonExport(data)
        return importProject(exported)
    }

    /// Copies an audio file into a song's recordings.
    func importRecording(at url: URL, projectId: String) async throws {
        _ = try await VoiceMemoService.importMemo(from: url, projectId: projectId, publisher: voiceMemoService.publisher)
        voiceMemoService.onFilesChanged?()
    }

    func importRecordings(_ urls: [URL], projectId: String) async -> [URL] {
        var failed: [URL] = []
        for url in urls {
            if Task.isCancelled { break }
            do { try await importRecording(at: url, projectId: projectId) }
            catch is CancellationError { break }
            catch { failed.append(url) }
        }
        return failed
    }

    #if os(iOS)
    func importDroppedFiles(_ urls: [URL], opened: () -> Void = {}) -> Bool {
        var seen = Set<URL>()
        let files = urls.filter { $0.isFileURL && seen.insert($0.standardizedFileURL).inserted }
        func failures(_ skipped: [URL]) {
            if !skipped.isEmpty {
                fileImportError = "Could not import " + skipped.map(\.lastPathComponent).joined(separator: ", ")
            }
        }
        switch EditorDropRoute.route(files, songOpen: !showWelcome) {
        case .songs(let songs):
            var skipped = files.filter { !songs.contains($0) }
            var importedSong = false
            for url in songs {
                if (try? importSongFile(at: url)) == true {
                    importedSong = true
                } else {
                    skipped.append(url)
                }
            }
            if importedSong { opened() }
            failures(skipped)
        case .recordings(let audio):
            guard let id = ensureProjectForRecording() else { return false }
            Task {
                let failed = await importRecordings(audio, projectId: id)
                failures(files.filter { !audio.contains($0) } + failed)
            }
        case .none: return false
        }
        return true
    }
    #endif
}

/// Where files dropped on the window go.
enum EditorDropRoute: Equatable {
    /// RhymeAI song exports, each opened as a song.
    case songs([URL])
    /// Audio for the open song's recordings.
    case recordings([URL])
    case none

    static let audioExtensions: Set<String> = ["m4a", "mp3", "wav", "aac"]

    static func route(_ urls: [URL], songOpen: Bool) -> EditorDropRoute {
        let songs = urls.filter { $0.pathExtension.lowercased() == "json" }
        if !songs.isEmpty { return .songs(songs) }
        let audio = urls.filter { audioExtensions.contains($0.pathExtension.lowercased()) }
        guard songOpen, !audio.isEmpty else { return .none }
        return .recordings(audio)
    }
}
