import Foundation
import SwiftData
import Testing
@testable import Writers_Block

/// The editor's open token drives the writing column's cross-fade and the New
/// Song title focus: one fresh token per song opened or started, none for a save.
struct EditorOpenTokenTests {
    @MainActor
    private static func makeViewModel() throws -> (EditorViewModel, ModelContainer) {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let viewModel = EditorViewModel()
        viewModel.modelContext = container.mainContext
        return (viewModel, container)
    }

    @MainActor
    @Test func newSongIssuesAFreshTokenThatAsksForTitleFocus() throws {
        let (viewModel, _) = try Self.makeViewModel()
        let before = viewModel.editorOpen
        #expect(!before.isNewSong)

        viewModel.newProject()

        #expect(viewModel.editorOpen != before)
        #expect(viewModel.editorOpen.isNewSong)
    }

    @MainActor
    @Test func openingASavedSongIssuesAFreshTokenWithoutTitleFocus() throws {
        let (viewModel, container) = try Self.makeViewModel()
        let project = SongProject(id: "song-1", title: "Harbour Lights", lyrics: "The ropes drip water on the train", theme: "")
        container.mainContext.insert(project)
        try container.mainContext.save()
        viewModel.newProject()
        let newSongOpen = viewModel.editorOpen

        viewModel.loadProject(project)

        #expect(viewModel.editorOpen != newSongOpen)
        #expect(!viewModel.editorOpen.isNewSong)
        #expect(viewModel.title == "Harbour Lights")
    }

    @MainActor
    @Test func consecutiveOpensOfTheSameKindStillGetDistinctTokens() throws {
        let (viewModel, container) = try Self.makeViewModel()
        let project = SongProject(id: "song-1", title: "Harbour Lights", lyrics: "The ropes drip water on the train", theme: "")
        container.mainContext.insert(project)
        try container.mainContext.save()

        viewModel.newProject()
        let firstNewSong = viewModel.editorOpen
        viewModel.newProject()
        #expect(viewModel.editorOpen.id != firstNewSong.id, "New Song twice in a row focuses the title twice")

        viewModel.loadProject(project)
        let firstLoad = viewModel.editorOpen
        viewModel.loadProject(project)
        #expect(viewModel.editorOpen.id != firstLoad.id, "reopening the same song cross-fades again")
        #expect(!viewModel.editorOpen.isNewSong)
    }

    @MainActor
    @Test func applyingATemplateOrImportingASongIssuesAFreshToken() throws {
        let (viewModel, _) = try Self.makeViewModel()
        viewModel.newProject()
        let newSongOpen = viewModel.editorOpen

        viewModel.applyTemplate(try #require(SongTemplate.builtIn.first))
        let templateOpen = viewModel.editorOpen
        #expect(templateOpen != newSongOpen)
        #expect(!templateOpen.isNewSong)

        let source = SongProject(id: "song-2", title: "Paper Moon", lyrics: "tide", theme: "")
        #expect(viewModel.importProject(SongProjectExport(from: source)))
        #expect(viewModel.editorOpen != templateOpen)
        #expect(!viewModel.editorOpen.isNewSong)
    }

    /// A song switch that changes the theme must not leave the outgoing song's autosave
    /// (from `theme.didSet`) running: its spinner would show over the new song.
    @MainActor
    @Test func switchingToASongWithAnotherThemeLeavesNoAutosavePending() async throws {
        let (viewModel, container) = try Self.makeViewModel()
        let first = SongProject(id: "song-1", title: "Harbour Lights", lyrics: "ropes", theme: "storm")
        let second = SongProject(id: "song-2", title: "Paper Moon", lyrics: "tide", theme: "calm")
        container.mainContext.insert(first)
        container.mainContext.insert(second)
        try container.mainContext.save()
        viewModel.loadProject(first)

        viewModel.loadProject(second)
        try await Task.sleep(for: .milliseconds(150))
        #expect(viewModel.theme == "calm")
        #expect(viewModel.saveStatus == .idle)

        let imported = SongProject(id: "song-3", title: "Lantern", lyrics: "glow", theme: "dawn")
        #expect(viewModel.importProject(SongProjectExport(from: imported)))
        try await Task.sleep(for: .milliseconds(150))
        #expect(viewModel.theme == "dawn")
        #expect(viewModel.saveStatus == .saved)
    }

    @MainActor
    @Test func anUnsavedSongsFirstSaveKeepsItsToken() throws {
        let (viewModel, _) = try Self.makeViewModel()
        viewModel.newProject()
        let open = viewModel.editorOpen

        viewModel.title = "Paper Moon"
        #expect(viewModel.flushCurrentDraft())

        #expect(viewModel.currentProjectId != nil)
        #expect(viewModel.editorOpen == open)
    }
}
