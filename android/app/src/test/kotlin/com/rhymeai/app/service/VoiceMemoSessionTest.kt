package com.rhymeai.app.service

import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.service.VoiceMemoSession.ForegroundCommand
import java.io.File
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** A song memo recording while the writer moves around the app: which song it belongs to and what shows it. */
class VoiceMemoSessionTest {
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
    fun thePillNamesTheRecordingSongOnlyWhenTheEditorShowsAnother() {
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
    fun theNotificationComesUpWithATakeAndGoesWhenItEnds() {
        assertEquals(ForegroundCommand.START, VoiceMemoSession.foregroundCommand(previous = null, current = "song-a"))
        // Stop, cancel and teardown all clear the recording song.
        assertEquals(ForegroundCommand.STOP, VoiceMemoSession.foregroundCommand(previous = "song-a", current = null))
        // Launch, with nothing recording, starts nothing and stops nothing.
        assertEquals(ForegroundCommand.NONE, VoiceMemoSession.foregroundCommand(previous = null, current = null))
        // Switching songs while recording leaves the take (and its notification) alone.
        assertEquals(ForegroundCommand.NONE, VoiceMemoSession.foregroundCommand(previous = "song-a", current = "song-a"))
        // A new take straight after the last one (a missed emission in between) puts it up again.
        assertEquals(ForegroundCommand.START, VoiceMemoSession.foregroundCommand(previous = "song-a", current = "song-b"))
    }
}
