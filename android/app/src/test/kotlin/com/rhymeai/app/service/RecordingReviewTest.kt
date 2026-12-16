package com.rhymeai.app.service

import com.rhymeai.app.data.recording.RecordingCatalog
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.recording.RecordingTransitions
import com.rhymeai.app.data.sync.RecordingRecord
import java.io.File
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.*
import org.junit.Rule
import org.junit.rules.TemporaryFolder
import kotlin.test.*

@OptIn(ExperimentalCoroutinesApi::class)
class RecordingReviewTest {
    @Test fun bucketsKeepTransientsIncludingTheFinalPartialBucket() {
        val samples = MutableList(89) { 0f }
        samples[1] = .25f
        samples[2] = 1f
        samples[88] = .81f
        val bars = waveformBars(samples)
        assertEquals(44, bars.size)
        assertEquals(.5f, bars.first())
        assertEquals(1f, bars[1])
        assertEquals(.9f, bars.last(), .0001f)
        assertTrue(bars.subList(2, 43).all { it == .06f })
    }

    @Test fun silenceAndVeryShortTakesFillTheWaveform() {
        assertEquals(List(44) { .06f }, waveformBars(emptyList()))
        assertEquals(List(22) { .5f } + List(22) { 1f }, waveformBars(listOf(.25f, 1f)))
    }

    @Test fun peakUsesLinearAmplitudeAndAFiniteNoiseFloor() {
        assertEquals(0, peakDb(1f))
        assertEquals(-6, peakDb(.5f))
        assertEquals(-20, peakDb(.1f))
        assertEquals(-34, peakDb(0f))
        assertEquals(-34, peakDb(.02f))
    }

    @get:Rule val folder = TemporaryFolder()
    private val catalog = object : RecordingCatalog {
        var rows = emptyList<RecordingRecord>()
        override suspend fun recordingRecords() = rows
        override suspend fun updateRecordingRecords(transform: (List<RecordingRecord>) -> List<RecordingRecord>) {
            rows = transform(rows)
        }
    }

    private suspend fun publishedTake(): RecordingReviewSnapshot {
        val dir = RecordingFiles.memoDirectory(folder.root, "song").apply { mkdirs() }
        File(dir, "123.m4a").writeText("audio bytes")
        RecordingTransitions.snapshot(catalog, folder.root, emptySet(), setOf("song"))
        val file = VoiceMemoService.memoPaths(folder.root, dir, null).single().first
        val memo = VoiceMemo(file, "Today", 8100, "123.m4a", 123)
        return RecordingReviewSnapshot(memo, "Take 1", "Daybreak", waveformBars(listOf(.5f)), -6)
    }

    private suspend fun rename(memo: VoiceMemo, name: String): VoiceMemo? =
        RecordingTransitions.rename(catalog, folder.root, memo.file, "song", "$name.m4a")
            ?.let { memo.copy(displayName = it.displayName) }

    private suspend fun trash(memo: VoiceMemo): TrashedVoiceMemo? =
        RecordingTransitions.moveToTrash(catalog, folder.root, memo.file, "song", 456)
            ?.let { TrashedVoiceMemo(it, "song", memo.displayName, 456, memo.durationMs) }

    @Test fun savedTakeUsesCommittedNameAndCannotBeUndone() = runTest {
        val review = RecordingReview(this) {}
        val take = publishedTake()
        review.open(take)
        review.finishReview(" Bridge ", false, ::rename, ::trash)
        runCurrent()
        val notice = assertNotNull(review.notice)
        assertEquals("Bridge saved to Daybreak", notice.message)
        assertEquals("Bridge.m4a", catalog.rows.single().displayName)
        assertEquals("audio bytes", take.memo.file.readText())
        review.undoReviewDelete(notice) { fail("Save cannot restore a file") }
        assertNull(review.take)
        advanceTimeBy(2199)
        assertSame(notice, review.notice)
        advanceTimeBy(2)
        assertNull(review.notice)
    }

    @Test fun undoReopensRenamedAudioAndExpiredUndoLeavesItInTrash() = runTest {
        val review = RecordingReview(this) {}
        val take = publishedTake()
        review.open(take)
        review.finishReview("Bridge", true, ::rename, ::trash)
        runCurrent()
        assertNull(review.take)
        val first = assertNotNull(review.notice)
        assertEquals("Bridge deleted", first.message)
        assertFalse(take.memo.file.exists())
        assertEquals("audio bytes", assertNotNull(first.trash).file.readText())
        advanceTimeBy(3499)
        review.undoReviewDelete(first) {
            RecordingTransitions.restoreFromTrash(catalog, folder.root, it.file, it.projectId) != null
        }
        runCurrent()
        val renamed = take.memo.copy(displayName = "Bridge.m4a")
        assertEquals(take.copy(name = "Bridge", memo = renamed), review.take)
        assertEquals("audio bytes", take.memo.file.readText())
        assertNull(review.notice)
        review.finishReview("Bridge", true, ::rename, ::trash)
        runCurrent()
        val next = assertNotNull(review.notice)
        advanceTimeBy(2)
        assertSame(next, review.notice)
        advanceTimeBy(3499)
        assertNull(review.notice)
        review.undoReviewDelete(next) { fail("Expired Undo cannot restore a file") }
        assertNull(review.take)
        assertTrue(assertNotNull(next.trash).file.exists())
    }

    @Test fun failedRenameOrTrashKeepsTheReviewAndAudioAvailable() = runTest {
        var playing = true
        val review = RecordingReview(this) { playing = false }
        val take = publishedTake()
        review.open(take)
        review.finishReview("Bridge", true, { _, _ -> null }, { fail("Cannot trash after failed rename") })
        runCurrent()
        assertNotNull(review.error)
        assertSame(take, review.take)
        review.finishReview("Bridge", true, ::rename, { null })
        runCurrent()
        assertNotNull(review.error)
        assertSame(take, review.take)
        assertNull(review.notice)
        assertEquals("audio bytes", take.memo.file.readText())
        assertFalse(playing)
        playing = true
        review.dismissAfterFailure()
        assertFalse(playing)
        assertNull(review.take)
    }

    @Test fun failedUndoLeavesAudioInTrashAndNeverReopensTheCard() = runTest {
        val review = RecordingReview(this) {}
        review.open(publishedTake())
        review.finishReview("Bridge", true, ::rename, ::trash)
        runCurrent()
        val notice = assertNotNull(review.notice)
        review.undoReviewDelete(notice) { false }
        runCurrent()
        assertNotNull(review.error)
        assertNull(review.take)
        advanceUntilIdle()
        assertFalse(review.busy)
        assertNull(review.notice)
        assertEquals("audio bytes", assertNotNull(notice.trash).file.readText())
    }
}
