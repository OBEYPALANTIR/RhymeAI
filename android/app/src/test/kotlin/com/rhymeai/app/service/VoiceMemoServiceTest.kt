package com.rhymeai.app.service

import com.rhymeai.app.data.model.TRASH_RETENTION_MILLIS
import com.rhymeai.app.data.recording.RecordingCatalog
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.recording.RecordingTransitions
import com.rhymeai.app.data.sync.RecordingRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Pure tests for VoiceMemoService formatting and file-deletion helpers. */
class VoiceMemoServiceTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    // ---------------------------------------------------------------------------
    // Companion formatting helpers (no Context required)
    // ---------------------------------------------------------------------------

    @Test
    fun formatDurationZeroSeconds() {
        assertEquals("0:00", VoiceMemoService.formatDuration(0L))
    }

    @Test
    fun formatDurationSubSecondRoundsToZero() {
        assertEquals("0:00", VoiceMemoService.formatDuration(500L))
    }

    @Test
    fun formatDuration65SecondsIs1Colon05() {
        assertEquals("1:05", VoiceMemoService.formatDuration(65_000L))
    }

    @Test
    fun formatDuration10MinutesExact() {
        assertEquals("10:00", VoiceMemoService.formatDuration(600_000L))
    }

    @Test
    fun playResumesOnlyThePausedMemoInsideItsLength() {
        val paused = VoiceMemo(File("a.m4a"), "a", durationMs = 10_000L)
        val other = VoiceMemo(File("b.m4a"), "b", durationMs = 10_000L)
        assertEquals(4_200L, VoiceMemoService.resumePositionMs(paused.file, 4_200L, paused))
        assertEquals(0L, VoiceMemoService.resumePositionMs(paused.file, 4_200L, other))
        assertEquals(0L, VoiceMemoService.resumePositionMs(null, 4_200L, paused))
        // At or past the end (or nothing played) starts over.
        assertEquals(0L, VoiceMemoService.resumePositionMs(paused.file, 10_000L, paused))
        assertEquals(0L, VoiceMemoService.resumePositionMs(paused.file, 0L, paused))
    }

    @Test
    fun formatMemoLabelIsNonEmptyForCurrentTime() {
        val label = VoiceMemoService.formatMemoLabel(System.currentTimeMillis())
        assertTrue(label.isNotBlank())
    }

    @Test
    fun concurrentFormattingPreservesEachTimestampLabel() = runBlocking {
        val times = List(80) { 1_700_000_000_000L + it * 88_260_000L }
        val labels = times.associateWith(VoiceMemoService::formatMemoLabel)
        assertEquals(times.size, labels.values.toSet().size)
        repeat(8) { offset ->
            launch(Dispatchers.Default) {
                repeat(400) {
                    val time = times[(it + offset) % times.size]
                    assertEquals(labels.getValue(time), VoiceMemoService.formatMemoLabel(time))
                }
            }
        }
    }

    @Test
    fun failedStartRemovesOnlyItsTakeAndMarker() {
        val file = tempFolder.newFile("failed.m4a")
        val marker = tempFolder.newFile("failed.m4a.take")
        val other = tempFolder.newFile("waiting.m4a.take")
        VoiceMemoService.discardUnstartedTake(file)
        assertFalse(file.exists())
        assertFalse(marker.exists())
        assertTrue(other.exists())
    }

    @Test
    fun memoSnapshotExcludesActiveTakeAndRefreshesRenamedPaths() = runBlocking {
        val root = tempFolder.root
        val dir = RecordingFiles.memoDirectory(root, "p").apply { mkdirs() }
        val recording = File(dir, "active.m4a").apply { createNewFile() }
        File(dir, "other.take").createNewFile()
        val file = File(dir, "idea.m4a").apply { writeText("idea") }
        assertEquals(listOf(file to "voice-memos/p/idea.m4a"), VoiceMemoService.memoPaths(root, dir, recording))
        val catalog = object : RecordingCatalog {
            var rows = emptyList<RecordingRecord>()
            override suspend fun recordingRecords() = rows
            override suspend fun updateRecordingRecords(transform: (List<RecordingRecord>) -> List<RecordingRecord>) {
                rows = transform(rows)
            }
        }
        RecordingTransitions.snapshot(catalog, root, emptySet(), setOf("p"))
        val (adopted, path) = VoiceMemoService.memoPaths(root, dir, recording).single()
        assertFalse(file.exists())
        assertEquals("idea", adopted.readText())
        assertEquals(catalog.rows.single().path, path)
    }

    @Test
    fun trashDeadlinesUseCatalogOrLegacyMetadataWithoutOpeningAudio() {
        val file = tempFolder.newFile("1700__take.m4a")
        val record = RecordingRecord("id", "p", "idea.m4a", 100L, "digest", 100, RecordingRecord.RECORDED, trashedAt = 3000L)
        assertEquals(3000L + TRASH_RETENTION_MILLIS, VoiceMemoService.trashedMemoFromFile(file, "p", record)?.deleteAfter)
        assertEquals(1700L + TRASH_RETENTION_MILLIS, VoiceMemoService.trashedMemoFromFile(file, "p", null)?.deleteAfter)
        assertEquals(null, VoiceMemoService.trashedMemoFromFile(tempFolder.newFile("unknown.m4a"), "p", null))
    }

    @Test
    fun parseTrashedNameSplitsTimestampAndOriginalName() {
        assertEquals(1700L to "take.m4a", VoiceMemoService.parseTrashedName("1700__take.m4a"))
        assertEquals(1700L to "a__b.m4a", VoiceMemoService.parseTrashedName("1700__a__b.m4a"))
        assertEquals(null, VoiceMemoService.parseTrashedName("take.m4a"))
        assertEquals(null, VoiceMemoService.parseTrashedName("__take.m4a"))
        assertEquals(null, VoiceMemoService.parseTrashedName("abc__take.m4a"))
        assertEquals(null, VoiceMemoService.parseTrashedName("1700__"))
    }

    // ---------------------------------------------------------------------------
    // Task 3 — rename: displayName
    // ---------------------------------------------------------------------------

    @Test
    fun displayNameReturnsFormattedLabelForTimestampFilename() {
        val ts = 1_718_000_000_000L
        val file = "$ts.m4a"
        val label = VoiceMemoService.displayLabel(file)
        // Must be the same as formatMemoLabel — non-empty and not the raw number.
        assertTrue(label.isNotBlank())
        assertFalse(label == ts.toString())
    }

    @Test
    fun displayNameReturnsBasenameForCustomFilename() {
        val file = "My Hook Idea.m4a"
        assertEquals("My Hook Idea", VoiceMemoService.displayLabel(file))
    }

    @Test
    fun displayNameHandlesNonTimestampNumericName() {
        // "12345" is all digits but may or may not parse as a valid timestamp —
        // the contract is simply: if toLongOrNull() != null, use formatted label.
        val file = "12345.m4a"
        val label = VoiceMemoService.displayLabel(file)
        // Should not crash and should be non-empty.
        assertTrue(label.isNotBlank())
    }

}
