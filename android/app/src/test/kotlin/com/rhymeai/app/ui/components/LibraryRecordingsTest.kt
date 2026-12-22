package com.rhymeai.app.ui.components

import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.service.VoiceMemo
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The library-wide Recordings: every song's memos grouped by song, searched as on the Mac (`MacRecordingsView`). */
class LibraryRecordingsTest {
    private fun memo(name: String, at: Long) = VoiceMemo(File("/memos/$name.m4a"), name, 1_000L, displayName = "$name.m4a", recordedAt = at)

    private val projects = listOf(
        SongProject(id = "summer", title = "Summer Nights"),
        SongProject(id = "blank", title = "  ")
    )

    @Test
    fun songsAreGroupedNewestTakeFirstAndEachSongsTakesNewestFirst() {
        val folders = LibraryRecordings.folders(
            mapOf(
                "summer" to listOf(memo("verse", 10), memo("hook", 30)),
                "blank" to listOf(memo("idea", 50)),
                "gone" to listOf(memo("demo", 20))
            ),
            projects
        )
        assertEquals(listOf("blank", "summer", "gone"), folders.map { it.projectId })
        assertEquals(listOf("hook", "verse"), folders[1].memos.map { it.label })
    }

    @Test
    fun titlesFollowTheSavedSongsAndMissingSongsAreDeleted() {
        val folders = LibraryRecordings.folders(
            mapOf("summer" to listOf(memo("a", 3)), "blank" to listOf(memo("b", 2)), "gone" to listOf(memo("c", 1))),
            projects
        ).associateBy { it.projectId }
        assertEquals("Summer Nights", folders.getValue("summer").title)
        assertEquals("Untitled Song", folders.getValue("blank").title)
        assertEquals("Deleted song", folders.getValue("gone").title)
        assertTrue(folders.getValue("gone").songDeleted)
        assertFalse(folders.getValue("summer").songDeleted)
    }

    @Test
    fun songsWithoutRecordingsAreLeftOut() {
        assertTrue(LibraryRecordings.folders(mapOf("summer" to emptyList()), projects).isEmpty())
    }

    @Test
    fun aMatchingSongTitleKeepsAllItsRecordingsOtherwiseOnlyMatchingNamesStay() {
        val folders = LibraryRecordings.folders(
            mapOf(
                "summer" to listOf(memo("verse", 10), memo("hook", 30)),
                "gone" to listOf(memo("summer hook", 20), memo("bridge", 5))
            ),
            projects
        )
        val bySong = LibraryRecordings.filter(folders, "  SUMMER ").associateBy { it.projectId }
        assertEquals(2, bySong.getValue("summer").memos.size)
        assertEquals(listOf("summer hook"), bySong.getValue("gone").memos.map { it.label })

        val hooks = LibraryRecordings.filter(folders, "hook")
        assertEquals(listOf("hook"), hooks.first { it.projectId == "summer" }.memos.map { it.label })
        assertTrue(LibraryRecordings.filter(folders, "nothing like this").isEmpty())
        assertEquals(folders, LibraryRecordings.filter(folders, "   "))
    }
}
