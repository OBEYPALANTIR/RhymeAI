#if os(macOS)
import Foundation
import SwiftData
import Testing
@testable import Writers_Block

/// The Mac's catch-up with iOS and Android: the recording bar on every page, the
/// Settings tabs, the right-click word, Keep Selection and the Recordings page.
@MainActor
struct MacUIParityTests {
    // MARK: - Recording bar

    @Test
    func onTheMacTheBarShowsEveryRunningTake() {
        func shows(_ interrupted: Bool, _ take: String?, _ song: String?) -> Bool {
            VoiceMemoRecordingBar.showsRecording(isRecording: true, isInterrupted: interrupted, recordingProjectId: take, displayedSong: song, isMac: true)
        }
        // Its own song's page, another song, and One Liners, Recordings, Trash or no song open.
        #expect(shows(false, "a", "a"))
        #expect(shows(false, "a", "b"))
        #expect(shows(false, "a", nil))
        #expect(shows(true, "a", nil))
        // Nothing recording: no bar.
        #expect(!VoiceMemoRecordingBar.showsRecording(isRecording: false, isInterrupted: false, recordingProjectId: nil, displayedSong: "a", isMac: true))
    }

    @Test
    func onIOSAnUninterruptedTakeStillLeavesTheBarHidden() {
        func shows(_ take: String?, _ song: String?) -> Bool {
            VoiceMemoRecordingBar.showsRecording(isRecording: true, isInterrupted: false, recordingProjectId: take, displayedSong: song, isMac: false)
        }
        #expect(!shows("a", "a"))
        #expect(!shows("a", "b"))
        #expect(!shows("a", nil))
        #expect(VoiceMemoRecordingBar.showsRecording(isRecording: true, isInterrupted: true, recordingProjectId: "a", displayedSong: nil, isMac: false))
    }

    @Test
    func openSongIsOfferedOnlyOffTheTakesOwnSongOnTheMac() {
        #expect(!VoiceMemoRecordingBar.offersOpenSong(recordingProjectId: "a", displayedSong: "a", isMac: true))
        #expect(VoiceMemoRecordingBar.offersOpenSong(recordingProjectId: "a", displayedSong: "b", isMac: true))
        #expect(VoiceMemoRecordingBar.offersOpenSong(recordingProjectId: "a", displayedSong: nil, isMac: true))
        #expect(!VoiceMemoRecordingBar.offersOpenSong(recordingProjectId: "a", displayedSong: nil, isMac: false))
        #expect(!VoiceMemoRecordingBar.offersOpenSong(recordingProjectId: nil, displayedSong: nil, isMac: true))
    }

    @Test
    func openSongByIdOpensTheTakesSongFromAnotherPage() throws {
        let (viewModel, container) = try MacWorkspaceLibraryTests.library()
        let take = SongProject(id: "take", title: "Harbour Lights", lyrics: "ropes")
        let other = SongProject(id: "other", title: "Paper Moon", lyrics: "tide")
        container.mainContext.insert(take)
        container.mainContext.insert(other)
        try container.mainContext.save()
        viewModel.loadProject(other)
        let workspace = MacWorkspaceModel()
        workspace.detail = .recordings

        #expect(workspace.openSong(id: "take", in: viewModel))
        #expect(workspace.detail == .editor && !viewModel.showWelcome)
        #expect(viewModel.loadedProjectRow == take.persistentModelID)
        #expect(!workspace.openSong(id: "gone", in: viewModel), "no stored song has that id")
        #expect(viewModel.loadedProjectRow == take.persistentModelID)
    }

    // MARK: - Settings tabs

    @Test
    func settingsPagesMapToTheirMacTabs() {
        #expect(MacSettingsTab(.aiModels) == .ai)
        #expect(MacSettingsTab(.editor) == .editor)
        #expect(MacSettingsTab(.backup) == .backup)
        // The stored values stay the ones earlier builds wrote.
        #expect(MacSettingsTab.storageKey == "macSettingsTab")
        #expect(MacSettingsTab.allCases.map(\.rawValue) == ["general", "ai", "backup", "editor"])
    }

    @Test
    func selectingATabStoresIt() throws {
        let defaults = try #require(UserDefaults(suiteName: "MacUIParityTests.\(UUID().uuidString)"))
        MacSettingsTab.select(.backup, in: defaults)
        #expect(defaults.string(forKey: MacSettingsTab.storageKey) == "backup")
        MacSettingsTab.select(MacSettingsTab(.aiModels), in: defaults)
        #expect(defaults.string(forKey: MacSettingsTab.storageKey) == "ai")
    }

    // MARK: - Right-click word

    private func clickedWord(_ lyrics: String, at index: Int) -> String? {
        LyricsContextMenuItem.word(in: lyrics, at: index)?.word
    }

    @Test
    func aRightClickKeepsEveryApostropheTheInspectorAccepts() {
        #expect(clickedWord("I don't sleep", at: 3) == "don't")
        #expect(clickedWord("I don\u{2019}t sleep", at: 3) == "don\u{2019}t")
        #expect(clickedWord("I don\u{02BC}t sleep", at: 3) == "don\u{02BC}t")
        // Clicked on the apostrophe itself.
        #expect(clickedWord("I don\u{2019}t sleep", at: 5) == "don\u{2019}t")
    }

    @Test
    func aRightClickTakesWholeCharacters() throws {
        // A precomposed é, and an e with a combining acute accent.
        #expect(clickedWord("my café song", at: 4) == "café")
        let decomposed = "my cafe\u{0301} song"
        let word = try #require(LyricsContextMenuItem.word(in: decomposed, at: 7))
        #expect(word.word == "cafe\u{0301}")
        #expect(word.range == NSRange(location: 3, length: 5))
        // A letter outside the Basic Multilingual Plane is two UTF-16 units; both halves find the word.
        let wide = "say \u{1D49C}\u{1D49C} now"
        #expect(clickedWord(wide, at: 4) == "\u{1D49C}\u{1D49C}")
        #expect(clickedWord(wide, at: 5) == "\u{1D49C}\u{1D49C}")
    }

    @Test
    func aRightClickOutsideAWordFindsNone() {
        #expect(clickedWord("city lights", at: 4) == nil)
        #expect(clickedWord("city, lights", at: 4) == nil)
        #expect(clickedWord("city lights", at: 11) == nil)
        #expect(clickedWord("city lights", at: -1) == nil)
        #expect(clickedWord("a b", at: 0) == nil, "the inspector takes words of two letters or more")
    }

    // MARK: - Commands

    @Test
    func keepSelectionFollowsASelectionWithWords() {
        let viewModel = EditorViewModel()
        let workspace = MacWorkspaceModel()
        workspace.windowOpen = true
        viewModel.newProject()
        viewModel.onLyricsChanged("city   lights", timestampMilliseconds: 0)

        viewModel.selectedRange = NSRange(location: 0, length: 4)
        #expect(MacCommandState(viewModel: viewModel, workspace: workspace, localModelReady: true).canKeepSelection)
        viewModel.selectedRange = NSRange(location: 4, length: 3)
        #expect(!MacCommandState(viewModel: viewModel, workspace: workspace, localModelReady: true).canKeepSelection, "only spaces")
        viewModel.selectedRange = NSRange(location: 2, length: 0)
        #expect(!MacCommandState(viewModel: viewModel, workspace: workspace, localModelReady: true).canKeepSelection)
    }

    @Test
    func songCommandsAreDisabledOnTheRecordingsPage() {
        let viewModel = EditorViewModel()
        let workspace = MacWorkspaceModel()
        workspace.windowOpen = true
        viewModel.newProject()
        viewModel.onLyricsChanged("city lights", timestampMilliseconds: 0)
        viewModel.selectedRange = NSRange(location: 0, length: 4)

        workspace.detail = .recordings
        let state = MacCommandState(viewModel: viewModel, workspace: workspace, localModelReady: true)

        #expect(!workspace.songOpen(in: viewModel))
        #expect(state == MacCommandState(viewModel: EditorViewModel(), workspace: MacWorkspaceModel()))
        #expect(!state.canKeepSelection && !state.canExport && !state.canRewrite)
    }

    @Test
    func theWindowIsTitledForEachPage() {
        #expect(MacWorkspaceView.windowTitle(detail: .editor, songOpen: true, songTitle: "Harbour") == "Harbour")
        #expect(MacWorkspaceView.windowTitle(detail: .editor, songOpen: true, songTitle: "") == "Untitled Song")
        #expect(MacWorkspaceView.windowTitle(detail: .editor, songOpen: false, songTitle: "Harbour") == "Writers Block")
        #expect(MacWorkspaceView.windowTitle(detail: .recordings, songOpen: true, songTitle: "Harbour") == "Recordings")
        #expect(MacWorkspaceView.windowTitle(detail: .oneLiners, songOpen: true, songTitle: "Harbour") == "One Liners")
        #expect(MacWorkspaceView.windowTitle(detail: .trash, songOpen: true, songTitle: "Harbour") == "Trash")
    }

    // MARK: - Recordings page

    private func item(_ name: String, song: String, at seconds: TimeInterval) -> MacRecordingsView.Item {
        MacRecordingsView.Item(url: URL(fileURLWithPath: "/tmp/\(name).m4a"), projectId: song, displayName: "\(name).m4a", date: Date(timeIntervalSince1970: seconds))
    }

    @Test
    func recordingsGroupBySongWithTheNewestTakeFirst() {
        let items = [
            item("verse", song: "a", at: 10),
            item("hook", song: "b", at: 30),
            item("bridge", song: "a", at: 20),
            item("lost", song: "gone", at: 5),
        ]
        let folders = MacRecordingsView.folders(items, titles: ["a": "Harbour", "b": "Paper Moon"])

        #expect(folders.map(\.title) == ["Paper Moon", "Harbour", MacRecordingsView.deletedSongTitle])
        #expect(folders[1].items.map(\.displayName) == ["bridge.m4a", "verse.m4a"])
        #expect(folders[2].songDeleted && !folders[0].songDeleted)

        let literalDeleted = MacRecordingsView.folders(
            [item("take", song: "live", at: 40)],
            titles: ["live": MacRecordingsView.deletedSongTitle]
        )
        #expect(literalDeleted.first?.songDeleted == false, "a real song titled 'Deleted song' keeps Open Song")
    }

    @Test
    func recordingsSearchMatchesSongTitlesOrRecordingNames() {
        let folders = MacRecordingsView.folders(
            [item("verse", song: "a", at: 10), item("bridge", song: "a", at: 20), item("hook", song: "b", at: 30)],
            titles: ["a": "Harbour", "b": "Paper Moon"]
        )

        #expect(MacRecordingsView.filter(folders, query: "  ") == folders)
        #expect(MacRecordingsView.filter(folders, query: "harb").map(\.items.count) == [2], "a song title keeps all its takes")
        let byName = MacRecordingsView.filter(folders, query: "BRID")
        #expect(byName.map(\.title) == ["Harbour"] && byName.first?.items.map(\.displayName) == ["bridge.m4a"])
        #expect(MacRecordingsView.filter(folders, query: "nothing").isEmpty)
    }

    @Test
    func aDefaultTakeNameShowsItsDate() {
        #expect(MacRecordingsView.displayLabel("Chorus idea.m4a") == "Chorus idea")
        #expect(MacRecordingsView.isTimestampStem("1700000000000"))
        #expect(MacRecordingsView.displayLabel("1700000000000.m4a") != "1700000000000")
    }
}
#endif
