package com.rhymeai.app.ui.components

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import com.rhymeai.app.data.model.NoteSwatch
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.model.SongTags
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.data.repository.SecureKeyStore
import com.rhymeai.app.data.sync.BackupManifest
import com.rhymeai.app.data.sync.SyncBlob
import java.io.File
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

class SongLibraryTest {
    private fun song(id: String, vararg tags: String, updatedAt: Long = 1L, title: String = id) =
        SongProject(id = id, title = title, lyrics = "line of $id", updatedAt = updatedAt, tags = tags.toList())

    // Tags: normalizing, frequency order, filtering

    @Test
    fun tagsNormalizeToLowercaseHyphenatedWords() {
        assertEquals("late-night", SongTags.normalize("  #Late Night "))
        assertEquals("breakup", SongTags.normalize("##break!up"))
        assertEquals("", SongTags.normalize("#  !!"))
        assertEquals("café-2", SongTags.normalize("Café 2"))
        assertEquals(SongTags.MAX_LENGTH, SongTags.normalize("x".repeat(80)).length)
    }

    @Test
    fun tagChipsAreOrderedByHowManySongsCarryThemThenAlphabetically() {
        val songs = listOf(song("a", "ballad", "breakup"), song("b", "travel", "regret"), song("c", "night", "travel"), song("d", "home", "ballad"))
        assertEquals(listOf("ballad", "travel", "breakup", "home", "night", "regret"), SongTags.byFrequency(songs))
        // A tag repeated on one song counts that song once.
        assertEquals(listOf("b", "a"), SongTags.byFrequency(listOf(song("x", "a", "a"), song("y", "b"), song("z", "b"))))
    }

    @Test
    fun filteringKeepsNewestFirstAndMatchesTagSearchAndChip() {
        val songs = listOf(song("old", "ballad", updatedAt = 1), song("new", "ballad", "night", updatedAt = 9), song("mid", "travel", updatedAt = 5))
        assertEquals(listOf("new", "mid", "old"), SongLibraryModel.visibleSongs(songs, "", null).map { it.id })
        assertEquals(listOf("new", "old"), SongLibraryModel.visibleSongs(songs, "", "ballad").map { it.id })
        assertEquals(listOf("new"), SongLibraryModel.visibleSongs(songs, "#nig", null).map { it.id })
        assertEquals(listOf("mid"), SongLibraryModel.visibleSongs(songs, "line of mid", null).map { it.id })
        assertEquals(emptyList(), SongLibraryModel.visibleSongs(songs, "night", "travel"))
    }

    // Select mode and the Tag sheet

    @Test
    fun tagStateIsFullMixedOrOffAcrossTheSelection() {
        val a = song("a", "ballad", "hook")
        val b = song("b", "ballad")
        assertEquals(SongLibraryModel.TagState.On, SongLibraryModel.tagState("ballad", listOf(a, b)))
        assertEquals(SongLibraryModel.TagState.Mixed, SongLibraryModel.tagState("hook", listOf(a, b)))
        assertEquals(SongLibraryModel.TagState.Off, SongLibraryModel.tagState("night", listOf(a, b)))
        assertEquals(SongLibraryModel.TagState.Off, SongLibraryModel.tagState("ballad", emptyList()))
        // On comes off; mixed and off go on everywhere.
        assertFalse(SongLibraryModel.addsOnToggle(SongLibraryModel.TagState.On))
        assertTrue(SongLibraryModel.addsOnToggle(SongLibraryModel.TagState.Mixed))
        assertTrue(SongLibraryModel.addsOnToggle(SongLibraryModel.TagState.Off))
    }

    @Test
    fun aChipInSelectModeSelectsEverySongWithItThenDeselectsThem() {
        val songs = listOf(song("a", "ballad"), song("b", "travel"), song("c", "ballad"))
        val picked = SongLibraryModel.toggleTagSelection(setOf("b"), songs, "ballad")
        assertEquals(setOf("a", "b", "c"), picked)
        assertTrue(SongLibraryModel.tagFullySelected(picked, songs, "ballad"))
        assertEquals(setOf("b"), SongLibraryModel.toggleTagSelection(picked, songs, "ballad"))
        // All selects the whole library, then clears it.
        assertEquals(setOf("a", "b", "c"), SongLibraryModel.toggleTagSelection(emptySet(), songs, null))
        assertEquals(emptySet(), SongLibraryModel.toggleTagSelection(setOf("a", "b", "c"), songs, null))
        assertFalse(SongLibraryModel.tagFullySelected(emptySet(), emptyList(), null))
    }

    @Test
    fun sheetsListEveryTagAlphabeticallyAndToastsNameTheCount() {
        assertEquals(listOf("ballad", "hook", "new"), SongLibraryModel.sheetTags(listOf(song("a", "hook", "ballad"), song("b", "ballad")), listOf("new")))
        assertEquals("Added #hook to 1 song", SongLibraryModel.tagMessage("hook", true, 1))
        assertEquals("Removed #hook from 3 songs", SongLibraryModel.tagMessage("hook", false, 3))
        assertEquals("Last Train deleted", SongLibraryModel.deletedMessage(listOf("Last Train")))
        assertEquals("Untitled Song deleted", SongLibraryModel.deletedMessage(listOf("")))
        assertEquals("2 songs deleted", SongLibraryModel.deletedMessage(listOf("A", "B")))
    }

    // Note colours

    @Test
    fun swatchesAreTheSixDesignColours() {
        assertEquals(
            listOf("#fde7b6", "#d2e5c5", "#cddcee", "#fbcdab", "#e4d3f2", "#f6d0d8"),
            NoteSwatch.entries.map { it.hex }
        )
        NoteSwatch.entries.forEach { assertEquals(it.hex.removePrefix("#").toLong(16) or 0xFF000000, it.argb) }
    }

    @Test
    fun aSongWithoutAColourGetsTheSameSwatchEveryTimeAndAChosenOneWins() {
        val ids = (0 until 60).map { "song-$it" }
        val first = ids.map { NoteSwatch.forSong(it, null) }
        assertEquals(first, ids.map { NoteSwatch.forSong(it, null) })
        // Pinned: the fallback is FNV-1a over UTF-8, so it never moves between runs or devices.
        assertEquals(PINNED, ids.take(PINNED.size).map { NoteSwatch.forSong(it, null) })
        assertTrue(first.toSet().size >= 5, "ids spread over the palette")
        assertEquals(NoteSwatch.Lilac, NoteSwatch.forSong("song-0", "#E4D3F2"))
        assertEquals(first[0], NoteSwatch.forSong("song-0", "#123456"))
    }

    // Feather fan-out

    @Test
    fun featherActionsSitOnA134DpArcAtZeroToNinetyDegrees() {
        assertEquals(listOf(0f, 30f, 60f, 90f), FeatherFan.AnglesDeg.toList())
        val (upX, upY) = FeatherFan.actionOffsetDp(0f)
        assertNear(0f, upX)
        assertNear(-134f, upY)
        val (leftX, leftY) = FeatherFan.actionOffsetDp(90f)
        assertNear(-134f, leftX)
        assertNear(0f, leftY)
        val (x30, y30) = FeatherFan.actionOffsetDp(30f)
        assertNear(-67f, x30)
        assertNear(-116.05f, y30)
        FeatherFan.AnglesDeg.forEach { angle ->
            val (x, y) = FeatherFan.actionOffsetDp(angle)
            assertNear(134f, kotlin.math.hypot(x, y))
            // A left hand mirrors the fan to sweep right.
            val (mx, my) = FeatherFan.actionOffsetDp(angle, mirrored = true)
            assertNear(-x, mx)
            assertNear(y, my)
        }
        // Halfway through the swing the arm is at half its angle and half its reach.
        val (hx, hy) = FeatherFan.actionOffsetDp(60f, progress = 0.5f)
        assertNear(-33.5f, hx)
        assertNear(-58.02f, hy)
        assertNear(13.36f, FeatherFan.neighbourGapDp(), tolerance = 0.05f)
    }

    @Test
    fun featherOpensInOrderAndClosesLastInFirstOut() {
        assertEquals(listOf(60, 100, 140, 180), (0..3).map(FeatherFan::openDelayMillis))
        assertEquals(listOf(320, 360, 400, 440), (0..3).map(FeatherFan::labelDelayMillis))
        assertEquals(listOf(60, 40, 20, 0), (0..3).map { FeatherFan.closeDelayMillis(it, 4) })
        assertEquals(160, FeatherFan.CloseMillis)
        assertEquals(0.98f, FeatherFan.PressScale)
        // The settle spring: response 0.42 s, damping 0.80.
        assertNear(223.8f, FeatherFan.SpringStiffness, tolerance = 0.1f)
        assertEquals(0.80f, FeatherFan.SpringDamping)
    }

    // Hold to trash

    @Test
    fun aLiftedNoteCrumplesAndTheBinGoesHotOnlyNearIt() {
        val far = StickyDrag.pose(dxDp = 0f, distanceDp = 400f)
        assertEquals(0f, far.near)
        assertEquals(0f, far.crumple)
        assertEquals(StickyNote.LiftScale, far.scale)
        assertFalse(far.hovering)

        val quarter = StickyDrag.pose(dxDp = 40f, distanceDp = 180f)
        assertNear(0.25f, quarter.near)
        assertEquals(0f, quarter.crumple)
        assertNear(1.2f, quarter.rotationDeg) // a slight tilt with the drag, eased by nearness

        val hot = StickyDrag.pose(dxDp = 0f, distanceDp = 73f)
        assertTrue(hot.hovering)
        assertTrue(hot.crumple > 0.7f)
        assertFalse(StickyDrag.pose(dxDp = 0f, distanceDp = 74f).hovering)
        val onTop = StickyDrag.pose(dxDp = 300f, distanceDp = 0f)
        assertEquals(1f, onTop.crumple)
        assertNear(0.6f, onTop.scale)
        assertNear(140f, onTop.rotationDeg)
    }

    @Test
    fun aCrumpleIsTheSameForASongEveryTimeAndDiffersBetweenSongs() {
        assertEquals(stickyNoise("a", 3), stickyNoise("a", 3))
        assertNotEquals(stickyNoise("a", 3), stickyNoise("b", 3))
        (0 until 64).forEach { k -> assertTrue(stickyNoise("song-$k", k) in 0f..1f) }
    }

    // Backup and storage compatibility

    @Test
    fun aSongWithoutTagsOrColourIsWrittenExactlyAsBefore() {
        val plain = SyncBlob(projects = listOf(SongProject(id = "p", title = "T", lyrics = "L", theme = "", updatedAt = 5L)))
        val bytes = BackupManifest.encode(plain, 1_000L, "client")
        val project = Json.parseToJsonElement(bytes.toString(Charsets.UTF_8)).jsonObject.getValue("projects").jsonArray.single().jsonObject
        assertEquals(setOf("id", "title", "lyrics", "theme", "updatedAt"), project.keys)
        val decoded = BackupManifest.decode(bytes).projects.single()
        assertEquals(emptyList(), decoded.tags)
        assertEquals(null, decoded.noteColor)
    }

    @Test
    fun tagsAndColourSurviveABackupRoundTripInSongsAndTrash() {
        val tagged = SongProject(id = "p", title = "T", lyrics = "L", updatedAt = 5L, tags = listOf("ballad", "late-night"), noteColor = NoteSwatch.Sky.hex)
        val trashed = com.rhymeai.app.data.model.TrashedSongProject(tagged.copy(id = "q"), deletedAt = 9L)
        val bytes = BackupManifest.encode(SyncBlob(projects = listOf(tagged), trashed = listOf(trashed)), 1_000L, "client")
        val decoded = BackupManifest.decode(bytes)
        assertEquals(tagged, decoded.projects.single())
        assertEquals(trashed.project, decoded.trashed.single().project)
        // Re-encoding is byte-identical, so the canonical hash is stable.
        assertTrue(bytes.contentEquals(BackupManifest.encode(decoded, 1_000L, "client")))
    }

    @Test
    fun songsStoredBeforeTagsReadWithEmptyTagsAndDefaultColour() {
        val old = Json { ignoreUnknownKeys = true }.decodeFromString<List<SongProject>>(
            """[{"id":"a","title":"T","lyrics":"L","theme":"","updatedAt":3,"precedenceRepaired":false}]"""
        ).single()
        assertEquals(emptyList(), old.tags)
        assertEquals(null, old.noteColor)
    }

    @Test
    fun onlyRenamesBumpTimeAndBulkTrashMovesSongsTogether() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-library").toFile()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val dataStore = PreferenceDataStoreFactory.create(scope = scope) { File(directory, "library.preferences_pb") }
        try {
            val repository = ProjectRepository(dataStore, NoKeys)
            repository.saveProjects(listOf(song("a", updatedAt = 10L), song("b", "ballad", updatedAt = 20L), song("c", updatedAt = 30L)))

            // Tags and colour keep the song's time, so they never outrank words edited on another device.
            val tagged = repository.updateProjects(setOf("a", "b"), now = 15L) { it.copy(tags = (it.tags + "ballad").distinct()) }
            val byId = tagged.associateBy { it.id }
            assertEquals(listOf("ballad"), byId.getValue("a").tags)
            assertEquals(10L, byId.getValue("a").updatedAt)
            assertEquals(20L, byId.getValue("b").updatedAt)
            val recoloured = repository.updateProjects(setOf("c"), now = 99L) { it.copy(noteColor = NoteSwatch.Rose.hex, id = "ignored") }
            assertEquals(30L, recoloured.single { it.id == "c" }.updatedAt)
            assertEquals(NoteSwatch.Rose.hex, recoloured.single { it.id == "c" }.noteColor)
            assertEquals(NoteSwatch.Rose.hex, repository.projectsFlow.first().single { it.id == "c" }.noteColor)
            // A rename is an edit and never goes back in time, even with a clock behind the stored time.
            val renamed = repository.updateProjects(setOf("c"), now = 1L) { it.copy(title = "Renamed") }
            assertEquals(31L, renamed.single { it.id == "c" }.updatedAt)

            val moved = repository.moveProjectsToTrash(listOf("c", "a", "missing"), now = 50L)!!
            assertEquals(listOf("b"), moved.projects.map { it.id })
            assertEquals(listOf("c", "a"), moved.trashedProjects.map { it.project.id })
            assertEquals(listOf("ballad"), moved.trashedProjects.single { it.project.id == "a" }.project.tags)
            assertEquals(null, repository.moveProjectsToTrash(listOf("missing"), now = 60L))
        } finally {
            scope.cancel()
            directory.deleteRecursively()
        }
    }

    private companion object {
        val PINNED = listOf(NoteSwatch.Rose, NoteSwatch.Butter, NoteSwatch.Sage, NoteSwatch.Sky, NoteSwatch.Sage, NoteSwatch.Sky)
    }

    private object NoKeys : SecureKeyStore {
        override fun getKey(provider: String) = ""
        override fun setKey(provider: String, key: String) = Unit
        override fun allKeys(): Map<String, String> = emptyMap()
        override fun clear() = Unit
    }

    private fun assertNear(expected: Float, actual: Float, tolerance: Float = 0.01f) {
        assertTrue(abs(expected - actual) <= tolerance, "expected $expected, was $actual")
    }
}
