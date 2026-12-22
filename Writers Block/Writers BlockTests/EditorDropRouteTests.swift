import Foundation
#if os(iOS)
import SwiftData
#endif
import Testing
@testable import Writers_Block

struct EditorDropRouteTests {
    private let song = URL(fileURLWithPath: "/tmp/Song.JSON")
    private let memo = URL(fileURLWithPath: "/tmp/take.m4a")
    private let wav = URL(fileURLWithPath: "/tmp/take.WAV")
    private let image = URL(fileURLWithPath: "/tmp/cover.png")

    @Test
    func aSongFileOpensAsASongEvenWithNoSongOpen() {
        #expect(EditorDropRoute.route([song], songOpen: false) == .songs([song]))
        #expect(EditorDropRoute.route([memo, song], songOpen: true) == .songs([song]))
    }

    @Test
    func everyDroppedSongFileIsImported() {
        let second = URL(fileURLWithPath: "/tmp/Second.json")

        #expect(EditorDropRoute.route([song, memo, second], songOpen: true) == .songs([song, second]))
    }

    @Test
    func audioGoesToTheOpenSongsRecordings() {
        #expect(EditorDropRoute.route([memo, image, wav], songOpen: true) == .recordings([memo, wav]))
    }

    @Test
    func audioIsRefusedWithNoSongOpen() {
        #expect(EditorDropRoute.route([memo], songOpen: false) == .none)
    }

    @Test
    func otherFilesAreRefused() {
        #expect(EditorDropRoute.route([image], songOpen: true) == .none)
    }

    #if os(iOS)
    @MainActor
    @Test
    func aPartialDropOpensTheSongAndKeepsTheError() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let valid = directory.appendingPathComponent("Valid.json")
        let invalid = directory.appendingPathComponent("Invalid.json")
        let export = SongProject(title: "Imported", lyrics: "kept words")
        try LyricsExporter.data(for: export, format: .json).write(to: valid)
        try Data("invalid JSON".utf8).write(to: invalid)

        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let editor = EditorViewModel()
        editor.modelContext = container.mainContext
        var didOpen = false

        #expect(editor.importDroppedFiles([invalid, valid], opened: { didOpen = true }))
        #expect(didOpen && !editor.showWelcome)
        #expect(editor.lyrics == "kept words")
        #expect(editor.fileImportError == "Could not import Invalid.json")
    }
    #endif
}
