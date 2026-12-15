package com.rhymeai.app.service

import com.rhymeai.app.data.recording.RecordingFiles
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.snapshots.Snapshot
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import java.io.File
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** A song memo recording while the writer moves around the app: which song it belongs to and what shows it. */
class VoiceMemoSessionTest {
    @Test
    fun recordingBarShowsOnlyOffTheEditorWhileATakeRecords() {
        // Off the editor (start screen, drawer, templates, Settings): Open Song and Stop stay in reach.
        kotlin.test.assertTrue(VoiceMemoSession.showsRecordingBar(true, "song", offEditorScreen = true, oneLinersShown = false))
        // The editor shows the take in its own controls; One Liners has its own capture.
        kotlin.test.assertFalse(VoiceMemoSession.showsRecordingBar(true, "song", offEditorScreen = false, oneLinersShown = false))
        kotlin.test.assertFalse(VoiceMemoSession.showsRecordingBar(true, "song", offEditorScreen = true, oneLinersShown = true))
        // Nothing records.
        kotlin.test.assertFalse(VoiceMemoSession.showsRecordingBar(false, null, offEditorScreen = true, oneLinersShown = false))
        kotlin.test.assertFalse(VoiceMemoSession.showsRecordingBar(true, null, offEditorScreen = true, oneLinersShown = false))
    }

    private val filesDir = kotlin.io.path.createTempDirectory("rhymeai-memo-session").toFile()

    @AfterTest
    fun cleanUp() {
        filesDir.deleteRecursively()
    }

    @Test
    fun aTakeIsSavedToTheSongItStartedInWhateverSongIsOpenWhenItStops() {
        // The take is written in song A's staging folder; the editor moving to B changes nothing on disk.
        val take = File(RecordingFiles.stagingDirectory(filesDir, "song-a").apply { mkdirs() }, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a")
        assertEquals("song-a", VoiceMemoService.projectIdOfTake(take))
        assertEquals("song-a", VoiceMemoSession.otherSong(recordingProjectId = "song-a", shownProjectId = "song-b"))
    }

    @Test
    fun theMicKnowsWhichOtherSongOwnsTheRecording() {
        assertNull(VoiceMemoSession.otherSong(recordingProjectId = "song-a", shownProjectId = "song-a"))
        assertEquals("song-a", VoiceMemoSession.otherSong(recordingProjectId = "song-a", shownProjectId = null))
        // A seeded or not-yet-attributed take keeps the plain meter.
        assertNull(VoiceMemoSession.otherSong(recordingProjectId = null, shownProjectId = "song-b"))
    }

    @Test
    fun anUntitledSongIsCalledUntitledSong() {
        assertEquals("Untitled Song", VoiceMemoSession.songTitle(null))
        assertEquals("Untitled Song", VoiceMemoSession.songTitle("   "))
        assertEquals("Midnight Drive", VoiceMemoSession.songTitle(" Midnight Drive "))
    }

    @Test
    fun onlyTheRecordingSongExpandsTheMic() {
        assertEquals(true, VoiceMemoSession.isRecordingHere(true, null))
        assertEquals(false, VoiceMemoSession.isRecordingHere(true, "Midnight Drive"))
        assertEquals(false, VoiceMemoSession.isRecordingHere(false, null))
    }

    @Test
    fun notificationTapDismissesOverlaysAndOpensTheRecordingSong() {
        fun route(recordingId: String?, editorId: String?, welcome: Boolean): List<String> {
            val events = mutableListOf<String>()
            VoiceMemoSession.openEditor(recordingId, editorId, welcome,
                dismissOverlays = { events += "dismiss" },
                loadProject = { id, ready -> events += "load $id"; ready() },
                onReady = { events += "editor" })
            return events
        }
        assertEquals(listOf("dismiss", "load a", "editor"), route("a", "b", false))
        assertEquals(listOf("dismiss", "load a", "editor"), route("a", "a", true))
        assertEquals(listOf("dismiss", "editor"), route("a", "a", false))
        assertEquals(emptyList(), route(null, "b", false))
    }

    @Test
    fun renamingATakeUpdatesItsNotificationOnceAndPreservesTheStartTime() = runBlocking {
        val project = mutableStateOf<String?>(null)
        val title = mutableStateOf("First")
        val events = mutableListOf<VoiceMemoSession.Notification?>()
        val observer = launch(start = CoroutineStart.UNDISPATCHED) {
            VoiceMemoSession.notifications {
                project.value?.let { VoiceMemoSession.Notification(it, VoiceMemoSession.songTitle(title.value), 123L) }
            }.toList(events)
        }
        try {
            suspend fun publish() { Snapshot.sendApplyNotifications(); yield() }
            project.value = "a"
            publish()
            title.value = "Renamed"
            publish()
            title.value = " Renamed "
            publish()
            project.value = null
            publish()
            assertEquals(listOf(
                VoiceMemoSession.Notification("a", "First", 123L),
                VoiceMemoSession.Notification("a", "Renamed", 123L),
                null
            ), events)
        } finally {
            observer.cancel()
        }
    }
}
