import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import Writers_Block

/// Off its song's editor a voice memo take lives in its Live Activity: these pin the
/// link that opens the song, the Stop hand-off, and the clock the activity shows.
@MainActor
struct VoiceMemoLiveActivityTests {

    @Test func theActivityLinkOpensTheRecordingSong() throws {
        let url = try #require(VoiceMemoPendingAction.openRecording.url)
        #expect(url.absoluteString == "writersblock://voice-memo/open")
        #expect(VoiceMemoPendingAction(url: url) == .openRecording)
        #expect(VoiceMemoPendingAction(url: URL(string: "WritersBlock://Voice-Memo")!) == .openRecording)
        // Stop has no link, and other routes are not voice memo actions.
        #expect(VoiceMemoPendingAction.stopRecording.url == nil)
        #expect(VoiceMemoPendingAction(url: URL(string: "writersblock://voice-memo/stop")!) == nil)
        #expect(VoiceMemoPendingAction(url: URL(string: "writersblock://one-liners/open")!) == nil)
        #expect(OneLinerPendingAction(url: url) == nil)
    }

    @Test func anOpenWaitsForTheRootAndAStopRunsAtOnce() {
        let router = VoiceMemoRouter()
        #expect(router.request(.openRecording))
        #expect(router.pending == .openRecording)
        #expect(!router.take(.stopRecording))
        #expect(router.take(.openRecording))
        #expect(router.pending == nil)
        #expect(!router.take(.openRecording))

        // No app handler (the app was not running): the intent ends the activity instead.
        #expect(!router.request(.stopRecording))
        var stops = 0
        router.stopHandler = { stops += 1; return true }
        #expect(router.request(.stopRecording))
        #expect(stops == 1)
        #expect(router.pending == nil)
    }

    #if os(iOS)
    @Test func theClockRunsFromTheAudioCapturedAndStandsStillWhilePaused() {
        let start = Date(timeIntervalSince1970: 1_000)
        var take = VoiceMemoTake(projectId: "song", startedAt: start)

        let running = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 30)
        #expect(running.phase == .recording)
        #expect(running.timerAnchor == start)
        #expect(running.songTitle == "Gospel")

        // A 60-second call: the clock stops at 0:30 and runs on from there after.
        take.interrupt(at: start + 30)
        let paused = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 90)
        #expect(paused.phase == .paused)
        #expect(paused.elapsedWhenPaused == 30)
        #expect(paused.pausedClockText == "0:30")
        take.resume(at: start + 90)
        let resumed = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 100)
        #expect(resumed.phase == .recording)
        // A timer counting up from the anchor reads 0:40 at +100.
        #expect(resumed.timerAnchor == start + 60)
        // The same running take gives the same state, so a re-sync sends nothing.
        #expect(resumed == VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 200))

        let stopped = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 165, endedPhase: .stopped)
        #expect(stopped.phase == .stopped)
        #expect(stopped.pausedClockText == "1:45")

        let saved = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 165, endedPhase: .saved)
        #expect(saved.phase == .saved)
        #expect(saved.pausedClockText == "1:45")

        let failed = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 165, endedPhase: .failed)
        #expect(failed.phase == .failed)
        #expect(failed.pausedClockText == "1:45")
    }
    #endif

    @Test func openingTheRecordingSongClearsSelectionAndEditorOverlays() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("memo-open-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let transitions = VoiceMemoAudioSessionTransitions(activateRecording: {}, activatePlayback: {}, deactivate: {})
        let service = VoiceMemoService(
            sessionTransitions: transitions,
            stagingRoot: root,
            requestRecordingPermission: { true },
            makeRecorder: { url, delegate in
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 44_100,
                    AVNumberOfChannelsKey: 1
                ]
                guard let recorder = try? SilentMemoRecorder(url: url, settings: settings) else { return nil }
                recorder.delegate = delegate
                return recorder
            }
        )
        let vm = EditorViewModel(voiceMemoService: service)
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self, OneLiner.self, TrashedOneLiner.self])
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = ModelContext(container)
        let song = SongProject(id: "song-a", title: "Midnight Rain", lyrics: "City lights on glass")
        context.insert(song)
        try context.save()
        vm.modelContext = context
        vm.currentProjectId = song.id
        vm.title = song.title
        vm.lyrics = song.lyrics
        vm.showWelcome = false
        vm.selectedRange = NSRange(location: 0, length: 4)
        vm.showOneLinersSheet = true
        vm.showAssistantSheet = true
        vm.showExportSheet = true
        vm.showNotebook = true

        // Nothing recording yet: openRecordingSong is inert and leaves editor state untouched.
        #expect(!vm.openRecordingSong())
        #expect(vm.selectedRange.length == 4)
        #expect(vm.showOneLinersSheet)
        #expect(vm.showAssistantSheet)

        await service.startRecording(projectId: song.id)
        defer { service.stopRecording() }
        #expect(service.isRecording)

        let beforeCount = vm.recordingSongOpenCount
        #expect(vm.openRecordingSong())
        #expect(vm.recordingSongOpenCount == beforeCount + 1)
        #expect(vm.selectedRange == NSRange(location: 4, length: 0))
        #expect(!vm.showOneLinersSheet)
        #expect(!vm.showAssistantSheet)
        #expect(!vm.showExportSheet)
        #expect(!vm.showNotebook)

        // Returning from Welcome when a saved selection exists must still collapse selection after loadProject.
        vm.selectedRange = NSRange(location: 0, length: 4)
        vm.goToStartMenu()
        #expect(vm.showWelcome)
        vm.showOneLinersSheet = true
        #expect(vm.openRecordingSong())
        #expect(!vm.showWelcome)
        #expect(vm.currentProjectId == song.id)
        #expect(!vm.showOneLinersSheet)
        #expect(vm.selectedRange.length == 0)
    }

    /// Android parity: the song a take records into stays out of Trash until the take stops,
    /// so the Live Activity never returns to a song that is gone.
    @Test func aSongRecordingATakeIsNotMovedToTrash() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("memo-trash-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let transitions = VoiceMemoAudioSessionTransitions(activateRecording: {}, activatePlayback: {}, deactivate: {})
        let service = VoiceMemoService(
            sessionTransitions: transitions,
            stagingRoot: root,
            requestRecordingPermission: { true },
            makeRecorder: { url, delegate in
                let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
                guard let recorder = try? SilentMemoRecorder(url: url, settings: settings) else { return nil }
                recorder.delegate = delegate
                return recorder
            }
        )
        let vm = EditorViewModel(voiceMemoService: service)
        let schema = Schema([SongProject.self, TrashedSongProject.self, SyncDeletionRecord.self, SyncRecordingDeletion.self, Recording.self])
        let container = try ModelContainer(
            for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = container.mainContext
        let song = SongProject(id: "song-a", title: "Midnight Rain", lyrics: "City lights on glass")
        let other = SongProject(id: "song-b", title: "Paper Moon", lyrics: "tide")
        context.insert(song)
        context.insert(other)
        try context.save()
        vm.modelContext = context
        vm.loadProject(song)

        await service.startRecording(projectId: song.id)
        defer { if service.isRecording { service.stopRecording() } }
        #expect(service.isRecording)

        #expect(!vm.moveProjectToTrash(song))
        #expect(vm.projectDeletionNotice == EditorViewModel.recordingTrashNotice)
        #expect(vm.currentProjectId == song.id)
        #expect(try context.fetch(FetchDescriptor<TrashedSongProject>()).isEmpty)
        // Another song is not held by the take.
        #expect(vm.moveProjectToTrash(other))
        #expect(vm.projectDeletionNotice == nil)

        #expect(!vm.moveProjectToTrash(song))
        service.stopRecording()
        var tries = 0
        while vm.projectDeletionNotice != nil && tries < 200 {
            tries += 1
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(vm.projectDeletionNotice == nil, "the notice clears once the take ends")
        #expect(vm.moveProjectToTrash(song))
    }

    @Test func onTakeFinishedReportsFailureWhenRecorderFailsToFinish() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("memo-fail-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let transitions = VoiceMemoAudioSessionTransitions(activateRecording: {}, activatePlayback: {}, deactivate: {})
        let service = VoiceMemoService(
            sessionTransitions: transitions,
            stagingRoot: root,
            requestRecordingPermission: { true },
            makeRecorder: { url, delegate in
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 44_100,
                    AVNumberOfChannelsKey: 1
                ]
                guard let recorder = try? SilentMemoRecorder(url: url, settings: settings) else { return nil }
                recorder.finishSucceeds = false
                recorder.delegate = delegate
                return recorder
            }
        )
        var outcomes: [(String, Bool)] = []
        service.onTakeFinished = { projectId, saved in outcomes.append((projectId, saved)) }

        await service.startRecording(projectId: "song-a")
        #expect(service.isRecording)
        service.stopRecording()

        var tries = 0
        while outcomes.isEmpty && tries < 200 {
            tries += 1
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(outcomes.count == 1)
        #expect(outcomes.first?.0 == "song-a")
        #expect(outcomes.first?.1 == false)
    }
}

private final class SilentMemoRecorder: AVAudioRecorder, @unchecked Sendable {
    var finishSucceeds = true
    /// `makeRecorder` returns a recorder already recording into its staging URL.
    private var active = true

    override var isRecording: Bool { active }
    override func record() -> Bool {
        active = true
        return true
    }
    override func stop() {
        let wasActive = active
        active = false
        if wasActive {
            delegate?.audioRecorderDidFinishRecording?(self, successfully: finishSucceeds)
        }
    }
}
