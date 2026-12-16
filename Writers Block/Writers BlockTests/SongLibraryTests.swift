import CoreGraphics
import SwiftUI
import Foundation
import SwiftData
import Testing
@testable import Writers_Block

@MainActor
struct SongLibraryTests {
    @Test func filtersIntersectSearchAndCountEachSongOnce() {
        let a = SongProject(title: "Night Train"), b = SongProject(title: "Blue Hour")
        a.tags = ["train", "train", "night"]
        b.tags = ["night", "blue"]
        #expect(SongProject.sortedTags([a, b]) == ["night", "blue", "train"])
        #expect(SongProject.matching([a, b], searchText: "BLUE", tag: "night").map(\.id) == [b.id])
        #expect(SongProject.matching([a, b], searchText: "Blue", tag: "train").isEmpty)
        #expect(SongProject.normalizedTag("#Café  Nights!") == "café-nights")
        #expect(SongProject.normalizedTag(String(repeating: "a", count: 40)).count == 32)
    }

    @Test func stablePaperAndExplicitColor() {
        let song = SongProject(id: "a")
        #expect(song.swatch == .sage)
        #expect(SongProject(id: "b").swatch == .sky)
        song.noteColor = "#f6d0d8"
        #expect(song.swatch == .rose)
        song.noteColor = nil
        #expect(song.swatch == SongProject(id: "a").swatch)
    }

    @Test func bulkTagTrashAndUndo() throws {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self,
                             SyncRecordingDeletion.self, Recording.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext
        let model = EditorViewModel(companionStore: WritingCompanionStore(inMemory: true))
        model.modelContext = context
        let initialDate = Date(timeIntervalSince1970: 1_700_000_000)
        let a = SongProject(title: "First", updatedAt: initialDate)
        let b = SongProject(title: "Second", updatedAt: initialDate)
        let songs = [a, b]
        context.insert(a)
        context.insert(b)
        try context.save()
        #expect(SongProject.tagState("slow-jam", in: songs) == .off)
        #expect(model.toggleSongTag("#Slow  Jam", on: [a]))
        #expect(a.updatedAt == initialDate)
        #expect(SongProject.tagState("slow-jam", in: songs) == .mixed)
        #expect(model.toggleSongTag("slow-jam", on: songs))
        #expect(SongProject.tagState("slow-jam", in: songs) == .full)
        #expect(a.tags == ["slow-jam"])
        #expect(model.toggleSongTag("slow-jam", on: songs))
        #expect(a.tags.isEmpty && b.tags.isEmpty)
        #expect(model.updateSong(a, color: .sage))
        #expect(a.updatedAt == initialDate)
        #expect(model.updateSong(a, title: "Renamed", color: .rose))
        #expect(a.updatedAt > initialDate)
        #expect(model.toggleSongTag("new", on: songs))
        let batch = try #require(model.moveProjectsToTrash(songs))
        #expect(try context.fetchCount(FetchDescriptor<SongProject>()) == 0)
        #expect(model.undoSongTrash(batch))
        let restored = try context.fetch(FetchDescriptor<SongProject>())
        #expect(restored.count == 2)
        #expect(restored.allSatisfy { $0.tags == ["new"] })
        #expect(restored.first { $0.title == "Renamed" }?.noteColor == "#f6d0d8")
        let later = try #require(model.moveProjectsToTrash(restored))
        #expect(!model.undoSongTrash(batch))
        #expect(model.undoSongTrash(later))
    }

    @Test func syncOmitsDefaultsAndPreservesBothKindsOfRows() throws {
        let song = SongProject(id: "one", title: "Night")
        let plain = SyncSongProject(project: song)
        let bytes = try SyncBlob(projects: [plain]).encodedManifest()
        let json = String(decoding: bytes, as: UTF8.self)
        #expect(!json.contains("\"tags\"") && !json.contains("\"noteColor\""))
        let legacy = try #require(try SyncBlob.decodeManifest(bytes).projects.first)
        #expect(legacy.tags.isEmpty && legacy.noteColor == nil)
        song.tags = ["night", "ballad"]
        song.noteColor = SongSwatch.lilac.rawValue
        let active = SyncSongProject(project: song)
        let deleted = SyncTrashedSongProject(trashed: TrashedSongProject(project: song))
        let blob = SyncBlob(projects: [active], trashed: [deleted])
        let decoded = try SyncBlob.decodeManifest(blob.encodedManifest())
        #expect(decoded.projects.first?.makeModel().tags == song.tags)
        #expect(decoded.trashed.first?.makeModel().restoredProject().noteColor == song.noteColor)
        let nested = try JSONDecoder().decode(SyncTrashedSongProject.self, from: JSONEncoder().encode(deleted))
        #expect(nested.tags == song.tags && nested.noteColor == song.noteColor)
        #expect(SyncMerger.mergeProjects(local: [plain], remote: [active]) == [active])
        #expect(SyncMerger.mergeProjects(local: [active], remote: [plain]) == [active])
    }

    #if os(iOS)
    @Test func fanMirrorsAndDropUsesCardCenter() {
        let actions = LibraryAction.allCases
        #expect(zip(actions.map { $0.angle(left: false).degrees }, [0.0, -30, -60, -90]).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(zip(actions.map { $0.angle(left: true).degrees }, [0.0, 30, 60, 90]).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(LibraryAction.radius == 134)
        var drag = LibraryDrag(id: "a", start: .zero, center: CGPoint(x: 50, y: 50))
        drag.move(to: CGPoint(x: 100, y: 100))
        #expect(!drag.hovering(CGPoint(x: 150, y: 224)))
        #expect(drag.hovering(CGPoint(x: 150, y: 223)))
    }
    #endif
}
