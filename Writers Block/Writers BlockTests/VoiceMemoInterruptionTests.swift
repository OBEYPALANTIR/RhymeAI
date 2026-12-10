import AVFoundation
import Foundation
import Testing
@testable import Writers_Block

/// A voice memo keeps recording in the background, so a call, Siri or another app
/// can take the microphone mid-take. These pin what happens then, and that a take is
/// saved to the song it started in. No microphone or audio session is used.
struct VoiceMemoInterruptionTests {

    // MARK: - The take's clock and decisions

    @Test func anInterruptionStopsTheClockAndAResumeRunsItOnFromWhatWasCaptured() {
        let start = Date(timeIntervalSince1970: 1_000)
        var take = VoiceMemoTake(projectId: "song-a", startedAt: start)
        #expect(!take.isInterrupted)
        #expect(take.elapsed(at: start + 5) == 5)

        take.interrupt(at: start + 5)
        #expect(take.isInterrupted)
        // A minute-long call adds nothing to the take's time.
        #expect(take.elapsed(at: start + 65) == 5)
        // A second began changes nothing.
        take.interrupt(at: start + 70)
        #expect(take.elapsed(at: start + 70) == 5)

        take.resume(at: start + 65)
        #expect(!take.isInterrupted)
        #expect(take.elapsed(at: start + 67) == 7)
        #expect(take.projectId == "song-a")
    }

    @Test func theEndOfAnInterruptionResumesOnlyWhenTheSystemSaysSo() {
        var take = VoiceMemoTake(projectId: "song", startedAt: Date(timeIntervalSince1970: 0))
        // An end with no began (the take never paused) changes nothing.
        #expect(take.interruptionEnded(shouldResume: true) == .ignore)
        #expect(take.interruptionEnded(shouldResume: false) == .ignore)

        take.interrupt(at: Date(timeIntervalSince1970: 1))
        #expect(take.interruptionEnded(shouldResume: true) == .resume)
        #expect(take.interruptionEnded(shouldResume: false) == .stopKeepingTake)
    }

    @Test @MainActor func onIOSTheBarShowsOnlyAnInterruptedTake() {
        func shows(_ recording: Bool, _ interrupted: Bool, _ take: String?, _ song: String?) -> Bool {
            VoiceMemoRecordingBar.showsRecording(isRecording: recording, isInterrupted: interrupted, recordingProjectId: take, displayedSong: song, isMac: false)
        }
        #expect(!shows(false, false, nil, nil))
        // The start screen, the drawer, One Liners, Settings, another song: the Live Activity carries it.
        #expect(!shows(true, false, "a", nil))
        #expect(!shows(true, false, "a", "b"))
        // Its own song's pill shows it.
        #expect(!shows(true, false, "a", "a"))
        // Paused by an interruption: the bar says so and offers Resume, wherever the writer is.
        #expect(shows(true, true, "a", "a"))
        #expect(shows(true, true, "a", nil))
        #expect(VoiceMemoRecordingBar.elapsedText(65.9) == "1:05")
        #expect(VoiceMemoRecordingBar.elapsedText(-1) == "0:00")
    }

    @Test @MainActor func onTheMacTheBarShowsEveryRunningTake() {
        func shows(_ interrupted: Bool, _ take: String?, _ song: String?) -> Bool {
            VoiceMemoRecordingBar.showsRecording(isRecording: true, isInterrupted: interrupted, recordingProjectId: take, displayedSong: song, isMac: true)
        }
        #expect(shows(false, "a", "a"))
        // One Liners, Recordings, Trash (no song) or another song: the Mac keeps the bar visible with Open Song and Stop.
        #expect(shows(false, "a", nil))
        #expect(shows(false, "a", "b"))
        #expect(!VoiceMemoRecordingBar.showsRecording(isRecording: false, isInterrupted: false, recordingProjectId: nil, displayedSong: "a", isMac: true))
    }

    #if !os(macOS)
    @Test @MainActor func unBlockAndHistoryFollowOnlyATakeOfTheOpenSong() {
        #expect(EditorView.isRecordingCurrentSong(isRecording: true, recordingProjectId: "a", currentProjectId: "a"))
        // Another song open: UnBlock stays expanded and undo/redo stay.
        #expect(!EditorView.isRecordingCurrentSong(isRecording: true, recordingProjectId: "a", currentProjectId: "b"))
        #expect(!EditorView.isRecordingCurrentSong(isRecording: true, recordingProjectId: "a", currentProjectId: nil))
        #expect(!EditorView.isRecordingCurrentSong(isRecording: false, recordingProjectId: nil, currentProjectId: "a"))
    }
    #endif

    @Test @MainActor func theMicPillShowsOnlyATakeForItsOwnSong() {
        func state(_ recording: Bool, _ take: String?, _ open: String?) -> FloatingMicButton.RecordingState {
            FloatingMicButton.recordingState(isRecording: recording, recordingProjectId: take, projectId: open)
        }
        #expect(state(false, nil, "a") == .idle)
        #expect(state(false, nil, nil) == .idle)
        // The take's own song: the full pill, whose Stop ends it.
        #expect(state(true, "a", "a") == .recordingHere)
        // Another song: an idle, disabled mic; the Live Activity stops the take.
        #expect(state(true, "a", "b") == .recordingElsewhere)
        // A new song not yet saved is never the take's song.
        #expect(state(true, "a", nil) == .recordingElsewhere)
    }

    // MARK: - The service

    @Test @MainActor func anInterruptedTakePausesItsClockAndResumesIntoTheSameFile() async throws {
        let h = RecordingHarness()
        defer { h.cleanUp() }
        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.box.latest)
        #expect(h.service.isRecording && h.service.recordingProjectId == "song-a")

        h.clock.advance(5)
        h.service.interruptionBegan()
        #expect(h.service.isRecording && h.service.isInterrupted)
        #expect(h.service.recordingElapsed == 5)
        #expect(recorder.events == ["pause"])

        h.clock.advance(60)
        #expect(h.service.currentTake?.elapsed(at: h.clock.now) == 5)

        await h.service.interruptionEnded(shouldResume: true)
        #expect(h.service.isRecording && !h.service.isInterrupted && h.service.notice == nil)
        // The same recorder records on: the take's file grows, no second file.
        #expect(recorder.events == ["pause", "record"])
        #expect(h.box.count == 1)
        #expect(h.service.recordingElapsed == 5)
        h.clock.advance(2)
        #expect(h.service.currentTake?.elapsed(at: h.clock.now) == 7)
        #expect(h.log.snapshot == ["activate", "activate"])

        // An end with no began after that changes nothing.
        await h.service.interruptionEnded(shouldResume: false)
        #expect(h.service.isRecording && h.service.notice == nil)
        h.service.stopRecording()
    }

    @Test @MainActor func anInterruptionThatDoesNotResumeEndsTheTakeAndKeepsItForItsSong() async throws {
        let h = RecordingHarness()
        defer { h.cleanUp() }
        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.box.latest)
        h.service.interruptionBegan()

        await h.service.interruptionEnded(shouldResume: false)
        #expect(!h.service.isRecording && !h.service.isInterrupted && h.service.currentTake == nil)
        #expect(h.service.notice == VoiceMemoService.interruptionNotice)
        #expect(recorder.events == ["pause", "stop"])
        await h.drainSession()
        #expect(h.log.snapshot == ["activate", "deactivate"])

        // The recorder reports the take finished: it is kept, for the song it started
        // in (this service has no publisher, so the take waits to be saved).
        try Data([0, 1]).write(to: recorder.url)
        recorder.delegate?.audioRecorderDidFinishRecording?(recorder, successfully: true)
        await h.until { !h.service.pendingTakes.isEmpty }
        let take = try #require(h.service.pendingTakes.first)
        #expect(take.projectId == "song-a")
        #expect(take.audio?.lastPathComponent == recorder.url.lastPathComponent)
        #expect(h.service.notice == VoiceMemoService.interruptionNotice)
    }

    enum ResumeFailure: CaseIterable, Sendable {
        case session, recorder
    }

    @Test(arguments: ResumeFailure.allCases)
    @MainActor func aTakeThatCannotResumeEndsAndIsKept(failure: ResumeFailure) async throws {
        let h = RecordingHarness(activationsAllowed: failure == .session ? 1 : nil, recordSucceeds: failure != .recorder)
        defer { h.cleanUp() }
        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.box.latest)
        h.service.interruptionBegan()

        await h.service.interruptionEnded(shouldResume: true)
        #expect(!h.service.isRecording && h.service.notice == VoiceMemoService.interruptionNotice)
        #expect(recorder.events == (failure == .session ? ["pause", "stop"] : ["pause", "record", "stop"]))
    }

    @Test @MainActor func theWriterCanResumeATakeTheSystemLeftPaused() async throws {
        let h = RecordingHarness()
        defer { h.cleanUp() }
        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.box.latest)
        h.service.interruptionBegan()
        // No end arrives (iOS does not promise one); the bar's Resume does the same.
        await h.service.resumeRecording()
        #expect(h.service.isRecording && !h.service.isInterrupted)
        #expect(recorder.events == ["pause", "record"])
        h.service.stopRecording()
    }

    @Test @MainActor func quitWaitsForTheTakeToBeSavedToItsSong() async throws {
        let h = RecordingHarness()
        defer { h.cleanUp() }
        let waitedWithNothingRecording = h.service.finishRecordingBeforeQuit { Issue.record("nothing was recording") }
        #expect(!waitedWithNothingRecording)

        await h.service.startRecording(projectId: "song-a")
        let recorder = try #require(h.box.latest)
        var released = 0
        let waits = h.service.finishRecordingBeforeQuit(timeout: .seconds(30)) { released += 1 }
        #expect(waits)
        #expect(!h.service.isRecording && released == 0)
        #expect(recorder.events == ["stop"])

        try Data([0, 1]).write(to: recorder.url)
        recorder.delegate?.audioRecorderDidFinishRecording?(recorder, successfully: true)
        await h.until { released == 1 }
        #expect(released == 1)
        #expect(h.service.pendingTakes.first?.projectId == "song-a")
    }
}

// MARK: - Harness

/// A recorder that captures nothing; it logs what the service asks of it.
private final class TestRecorder: AVAudioRecorder {
    private let lock = NSLock()
    private var log: [String] = []
    var recordSucceeds = true

    var events: [String] { lock.withLock { log } }

    override func record() -> Bool {
        lock.withLock { log.append("record") }
        return recordSucceeds
    }

    override func pause() { lock.withLock { log.append("pause") } }
    override func stop() { lock.withLock { log.append("stop") } }
}

private final class SessionLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []

    /// Logs the entry; returns how many of that entry there are now.
    @discardableResult
    func append(_ value: String) -> Int {
        lock.withLock {
            values.append(value)
            return values.filter { $0 == value }.count
        }
    }

    var snapshot: [String] { lock.withLock { values } }
}

private final class RecorderBox: @unchecked Sendable {
    private let lock = NSLock()
    private var made: [TestRecorder] = []

    func add(_ recorder: TestRecorder) { lock.withLock { made.append(recorder) } }
    var latest: TestRecorder? { lock.withLock { made.last } }
    var count: Int { lock.withLock { made.count } }
}

private final class TestClock {
    var now = Date(timeIntervalSince1970: 1_000)
    func advance(_ seconds: TimeInterval) { now += seconds }
}

private struct ActivationRefused: Error {}

@MainActor
private final class RecordingHarness {
    let log: SessionLog
    let box: RecorderBox
    let clock: TestClock
    let root: URL
    let transitions: VoiceMemoAudioSessionTransitions
    let service: VoiceMemoService

    /// `activationsAllowed`: recording activations that succeed before one fails.
    init(activationsAllowed: Int? = nil, recordSucceeds: Bool = true) {
        let log = SessionLog()
        let box = RecorderBox()
        let clock = TestClock()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("memo-interruption-\(UUID().uuidString)", isDirectory: true)
        let transitions = VoiceMemoAudioSessionTransitions(
            activateRecording: {
                let count = log.append("activate")
                if let activationsAllowed, count > activationsAllowed { throw ActivationRefused() }
            },
            activatePlayback: {},
            deactivate: { log.append("deactivate") }
        )
        self.log = log
        self.box = box
        self.clock = clock
        self.root = root
        self.transitions = transitions
        service = VoiceMemoService(
            sessionTransitions: transitions,
            stagingRoot: root,
            requestRecordingPermission: { true },
            makeRecorder: { url, delegate in
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 44_100,
                    AVNumberOfChannelsKey: 1
                ]
                guard let recorder = try? TestRecorder(url: url, settings: settings) else { return nil }
                recorder.recordSucceeds = recordSucceeds
                recorder.delegate = delegate
                box.add(recorder)
                return recorder
            },
            now: { clock.now }
        )
    }

    /// Waits for the session queue to run what was enqueued before (a deactivation).
    func drainSession() async {
        await withCheckedContinuation { continuation in
            transitions.activatePlayback { _ in continuation.resume() }
        }
    }

    /// Lets main-actor work (the recorder's completion) run until `condition` holds.
    func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition() && tries < 300 {
            tries += 1
            try? await Task.sleep(for: .milliseconds(10))
        }
        if !condition() { Issue.record("The condition never held") }
    }

    func cleanUp() {
        if service.isRecording { service.stopRecording() }
        try? FileManager.default.removeItem(at: root)
    }
}
