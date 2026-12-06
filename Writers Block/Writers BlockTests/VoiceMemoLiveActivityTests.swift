import Foundation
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

        let saved = VoiceMemoLiveActivity.contentState(for: take, songTitle: "Gospel", now: start + 165, ended: true)
        #expect(saved.phase == .saved)
        #expect(saved.pausedClockText == "1:45")
    }
    #endif
}
