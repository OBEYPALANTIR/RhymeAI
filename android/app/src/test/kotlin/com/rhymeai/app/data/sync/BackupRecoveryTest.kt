package com.rhymeai.app.data.sync

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.recording.RecordingTransitions
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.data.repository.RecoveredSong
import com.rhymeai.app.ui.components.oversizedRecordingsNote
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.io.RandomAccessFile
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Backup settings' recovery: kept-aside songs, quarantine, "Keep separately" and the oversized note. */
class BackupRecoveryTest {
    private val root = kotlin.io.path.createTempDirectory("rhymeai-backup-recovery").toFile()
    private val filesDir = File(root, "files").also { it.mkdirs() }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @AfterTest
    fun tearDown() {
        scope.cancel()
        root.deleteRecursively()
    }

    private fun repository(): Pair<ProjectRepository, androidx.datastore.core.DataStore<androidx.datastore.preferences.core.Preferences>> {
        val store = PreferenceDataStoreFactory.create(scope = scope) { File(root, "prefs.preferences_pb") }
        return ProjectRepository(store, BackupServiceTest.MemoryKeyStore()) to store
    }

    private fun kept(id: String, title: String) =
        RecoveredSong(SongProject(id = id, title = title, lyrics = "words of $title", updatedAt = 10L), wasInTrash = false, deletedAt = 20L, keptAt = 30L)

    @Test
    fun aKeptSongRestoresAsANewSongAndLeavesTheList() = runBlocking<Unit> {
        val (repo, store) = repository()
        val a = kept("a", "First")
        val b = kept("b", "Second")
        store.edit { it[stringPreferencesKey("recovered_songs_json")] = Json.encodeToString(listOf(a, b)) }

        val restored = repo.restoreRecoveredSong(a, now = 1_000L)!!

        assertNotEquals("a", restored.id, "a new id, so the deletion that won does not remove it again")
        assertEquals("First" to "words of First", restored.title to restored.lyrics)
        assertEquals(1_000L, restored.updatedAt)
        assertEquals(listOf(restored), repo.projectsFlow.first())
        assertEquals(listOf(b), repo.recoveredSongs())
        // Already restored: nothing more happens.
        assertNull(repo.restoreRecoveredSong(a, now = 2_000L))

        repo.dismissRecoveredSong(b)
        assertTrue(repo.recoveredSongs().isEmpty())
        assertEquals(1, repo.projectsFlow.first().size)
    }

    private fun quarantined(projectId: String, movedAt: Long, bytes: ByteArray): File {
        val dir = File(RecordingFiles.quarantineDirectory(filesDir, projectId), movedAt.toString()).also { it.mkdirs() }
        return File(dir, RecordingFiles.idFileName(RecordingManifestEntry.newRecordingId(), "x.m4a")).apply { writeBytes(bytes) }
    }

    @Test
    fun quarantineListsNewestFirstAndRestoresAsANewRecording() = runBlocking<Unit> {
        val older = quarantined("song", 100L, "older".toByteArray())
        val newer = quarantined("song", 200L, "newer".toByteArray())
        // Anything outside the layout is not listed.
        File(RecordingFiles.quarantineRoot(filesDir), "song/notes.txt").writeText("x")
        File(RecordingFiles.quarantineRoot(filesDir), "song/abc").mkdirs()

        val listed = RecordingTransitions.quarantined(filesDir)
        assertEquals(listOf(newer, older), listed.map { it.file })
        assertEquals(listOf(200L, 100L), listed.map { it.movedAt })

        val catalog = MemoryCatalog()
        val live = RecordingTransitions.restoreQuarantined(catalog, filesDir, listed.first(), now = 5_000L)

        assertEquals(RecordingFiles.memoDirectory(filesDir, "song").canonicalFile, live.parentFile.canonicalFile)
        assertContentEquals("newer".toByteArray(), live.readBytes())
        assertFalse(newer.exists())
        assertFalse(newer.parentFile.exists(), "its emptied folder goes too")
        val record = catalog.records.single()
        assertEquals(RecordingRecord.RESTORED to 5_000L, record.origin to record.uploadedAt)
        assertNotEquals(RecordingFiles.idOf(newer), record.id)
        assertEquals(listOf(older), RecordingTransitions.quarantined(filesDir).map { it.file })
    }

    @Test
    fun deleteForeverRemovesOnlyAQuarantinedFile() = runBlocking<Unit> {
        val file = quarantined("song", 100L, "gone".toByteArray())
        val item = RecordingTransitions.quarantined(filesDir).single()
        val live = File(RecordingFiles.memoDirectory(filesDir, "song").also { it.mkdirs() }, "keep.m4a").apply { writeText("keep") }

        // A path outside quarantine is refused even when handed in as one.
        assertFalse(RecordingTransitions.deleteQuarantined(MemoryCatalog(), filesDir, item.copy(file = live)))
        assertTrue(live.exists())

        assertTrue(RecordingTransitions.deleteQuarantined(MemoryCatalog(), filesDir, item))
        assertFalse(file.exists())
        assertTrue(RecordingTransitions.quarantined(filesDir).isEmpty())
        assertFalse(RecordingTransitions.deleteQuarantined(MemoryCatalog(), filesDir, item))
    }

    @Test
    fun keepSeparatelyGivesALeftFileItsOwnIdAndKeepsItsName() = runBlocking<Unit> {
        val dir = RecordingFiles.memoDirectory(filesDir, "song").also { it.mkdirs() }
        val left = File(dir, "old take.m4a").apply { writeText("left bytes") }
        val path = RecordingTransitions.relativePath(filesDir, left)
        val catalog = MemoryCatalog()
        val previous = RecordingRecord(
            "11111111-1111-4111-8111-111111111111", "song", "old take.m4a", 42L,
            RecordingFileStore.sha256Hex(left), left.length(), RecordingRecord.ADOPTED, path = path
        )
        catalog.records = listOf(previous)

        val moved = RecordingTransitions.keepSeparately(catalog, filesDir, left, "song", now = 9_000L)

        assertFalse(left.exists())
        assertEquals("left bytes", moved.readText())
        val record = catalog.records.single()
        assertNotEquals(previous.id, record.id)
        assertEquals(RecordingFiles.idOf(moved), record.id)
        // The name and time the recording had are kept.
        assertEquals("old take.m4a" to 42L, record.displayName to record.uploadedAt)
        assertEquals(RecordingTransitions.relativePath(filesDir, moved), record.path)
    }

    @Test
    fun oversizedRecordingsAreCountedAndNoted() {
        val dir = RecordingFiles.memoDirectory(filesDir, "song").also { it.mkdirs() }
        RandomAccessFile(File(dir, "big.m4a"), "rw").use { it.setLength(RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES + 1) }
        RandomAccessFile(File(dir, "limit.m4a"), "rw").use { it.setLength(RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES) }
        File(dir, "small.m4a").writeText("x")
        assertEquals(1, RecordingTransitions.oversizedCount(filesDir))

        assertNull(oversizedRecordingsNote(0))
        assertEquals("1 recording is over 16 MB and stays on this device only.", oversizedRecordingsNote(1))
        assertEquals("3 recordings are over 16 MB and stay on this device only.", oversizedRecordingsNote(3))
    }
}
