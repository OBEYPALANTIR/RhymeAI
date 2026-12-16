package com.rhymeai.app.service

import java.io.File
import kotlin.test.*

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

    private val memo = VoiceMemo(File("song/id.m4a"), "Today", 8100, "123.m4a", 123)
    private val take = RecordingReviewSnapshot(memo, "Take 1", "Daybreak", waveformBars(listOf(.5f)), -6)
    private val renamed = memo.copy(displayName = "Bridge.m4a")
    private val trash = TrashedVoiceMemo(File("trash/id.m4a"), "song", renamed.displayName, 456, 8100)

    @Test fun savedTakeUsesCommittedNameAndCannotBeUndone() {
        val review = RecordingReview()
        review.open(take)
        review.finish(renamed, null)
        val notice = assertNotNull(review.notice)
        assertEquals("Bridge saved to Daybreak", notice.message)
        assertEquals(2200L, notice.timeoutMs)
        review.undo(notice)
        assertNull(review.take)
        review.expire(notice)
        assertNull(review.notice)
    }

    @Test fun undoReopensTheRenamedTakeOnceAndExpiryRejectsStaleUndo() {
        val review = RecordingReview()
        review.open(take)
        review.finish(renamed, trash)
        assertNull(review.take)
        val first = assertNotNull(review.notice)
        assertEquals("Bridge deleted", first.message)
        assertEquals(3500L, first.timeoutMs)
        review.undo(first)
        assertEquals(take.copy(name = "Bridge", memo = renamed), review.take)
        assertNull(review.notice)
        review.finish(renamed, trash)
        val next = assertNotNull(review.notice)
        review.expire(first)
        assertSame(next, review.notice)
        review.expire(next)
        review.undo(next)
        assertNull(review.take)
    }
}
