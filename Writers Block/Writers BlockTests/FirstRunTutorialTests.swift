import Foundation
import SwiftData
import Testing
@testable import Writers_Block

struct FirstRunTutorialTests {
    @Test
    func onlyAnEmptyUnseenLibraryOpensOnTheTutorial() {
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 0, busy: false) == .show)
        #expect(FirstRunTutorial.decide(seen: true, libraryCount: 0, busy: false) == .leave)
        // Someone with work here already is never treated as new, even while busy.
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 1, busy: false) == .markSeen)
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 1, busy: true) == .markSeen)
    }

    @Test
    func aBusyOrUnreadableLaunchAsksAgainNextTime() {
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: 0, busy: true) == .leave)
        #expect(FirstRunTutorial.decide(seen: false, libraryCount: nil, busy: false) == .leave)
    }

    @Test
    func pagesRunInOrderAndEndOnWriting() {
        var page = TutorialPage.welcome
        var visited = [page]
        while let next = page.next {
            #expect(next.previous == page)
            page = next
            visited.append(page)
        }
        #expect(visited == TutorialPage.allCases)
        #expect(TutorialPage.welcome.previous == nil)
        #expect(page.primaryAction == "Start writing")
    }

    /// A fresh install's view model, on settings and a library of its own.
    @MainActor
    private func makeViewModel() throws -> (viewModel: EditorViewModel, context: ModelContext, defaults: UserDefaults, container: ModelContainer) {
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self, OneLiner.self, TrashedOneLiner.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let defaults = try #require(UserDefaults(suiteName: "FirstRunTutorialTests-\(UUID().uuidString)"))
        let viewModel = EditorViewModel(keychainStore: InMemoryKeychainStore(), defaults: defaults)
        viewModel.modelContext = container.mainContext
        return (viewModel, container.mainContext, defaults, container)
    }

    @MainActor
    @Test
    func aFreshInstallSeesItOnce() throws {
        let app = try makeViewModel()
        app.viewModel.offerTutorialIfNeeded(requestPending: false, arguments: ["app"])
        #expect(app.viewModel.showTutorial)
        app.viewModel.finishTutorial(.done)
        app.viewModel.offerTutorialIfNeeded(requestPending: false, arguments: ["app"])
        #expect(!app.viewModel.showTutorial)
    }

    @MainActor
    @Test
    func aLibraryWithWorkInItSkipsAndRemembers() throws {
        let app = try makeViewModel()
        app.context.insert(SongProject(id: "song-a", title: "A", lyrics: "words"))
        try app.context.save()
        app.viewModel.offerTutorialIfNeeded(requestPending: false, arguments: ["app"])
        #expect(!app.viewModel.showTutorial)
        #expect(app.defaults.bool(forKey: FirstRunTutorial.seenKey))
    }

    @MainActor
    @Test
    func aWaitingLinkKeepsItForTheNextLaunch() throws {
        let app = try makeViewModel()
        app.viewModel.offerTutorialIfNeeded(requestPending: true, arguments: ["app"])
        #expect(!app.viewModel.showTutorial)
        #expect(!app.defaults.bool(forKey: FirstRunTutorial.seenKey))
    }

    @MainActor
    @Test
    func aReturningWriterGoesToBackupUnlessSongsHaveArrived() throws {
        let app = try makeViewModel()
        app.viewModel.offerTutorialIfNeeded(requestPending: false, arguments: ["app"])
        app.viewModel.finishTutorial(.restore)
        // The restore offer waits for Settings, not just for the tutorial to go.
        #expect(app.viewModel.tutorialHoldsRestoreOffer)
        app.viewModel.tutorialDidClose()
        #expect(!app.viewModel.tutorialHoldsRestoreOffer)
        #expect(app.viewModel.showSettingsSheet && app.viewModel.settingsInitialDestination == .backup)

        let synced = try makeViewModel()
        synced.viewModel.offerTutorialIfNeeded(requestPending: false, arguments: ["app"])
        synced.context.insert(SongProject(id: "song-a", title: "A", lyrics: "words"))
        try synced.context.save()
        synced.viewModel.finishTutorial(.restore)
        synced.viewModel.tutorialDidClose()
        #expect(!synced.viewModel.showSettingsSheet)
    }

    #if DEBUG
    @Test
    func uiTestLaunchesLeaveTheTutorialOutUnlessTheyAskForIt() {
        #expect(UITestFlags.suppressesTutorial(arguments: ["app", "--ui-test-in-memory-store"]))
        #expect(!UITestFlags.suppressesTutorial(arguments: ["app", "--ui-test-in-memory-store", UITestFlags.showTutorial]))
        #expect(!UITestFlags.suppressesTutorial(arguments: ["app"]))
    }
    #endif
}
