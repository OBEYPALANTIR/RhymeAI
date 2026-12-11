package com.rhymeai.app.ui.motion

import androidx.compose.ui.text.TextRange
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.ui.motion.PunchUpPlasmaMath.Phase
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PunchUpPlasmaMathTest {
    private val loading = RewriteHighlightState(TextRange(4, 10), isLoading = true, isPunchUp = true)
    private val review = loading.copy(range = TextRange(4, 13), isLoading = false, hasPreview = true)

    @Test
    fun consumeEasesOutBackToBackWithAContinuousChurnLoop() {
        val phase = PunchUpPlasmaMath.phase(Phase.IDLE, loading)
        assertEquals(Phase.CONSUME, phase)
        assertEquals(0f, frame(phase, 0f).coverage, 0f)
        assertTrue(frame(phase, 0.19f).coverage in 0.5f..0.99f)
        val full = frame(phase, 0.38f)
        assertEquals(1f, full.coverage, 0f)
        val elapsed = 0.60f
        val running = frame(phase, elapsed)
        assertNotEquals(full.angle, running.angle)
        val cycled = frame(phase, elapsed + PunchUpPlasmaMath.LOOP_SECONDS)
        assertEquals(1f, cycled.coverage, 0f)
        assertEquals(running.angle, cycled.angle, 0.00001f)
    }

    @Test
    fun previewEmergesOnlyFollowingConsumeAndEndsFullyClear() {
        assertEquals(Phase.IDLE, PunchUpPlasmaMath.phase(Phase.IDLE, review))
        val phase = PunchUpPlasmaMath.phase(Phase.CONSUME, review)
        assertEquals(Phase.EMERGE, phase)
        assertEquals(0f, frame(phase, 0f).reveal, 0f)
        assertEquals(1f, frame(phase, 0f).opacity, 0f)
        assertTrue(frame(phase, 0.24f).reveal in 0.1f..0.9f)
        val final = frame(phase, 0.48f)
        assertEquals(1f, final.reveal, 0f)
        assertEquals(0f, final.opacity, 0f)
    }

    @Test
    fun reducedMotionShowsStableTintAndInstantReview() {
        val tint = PunchUpPlasmaMath.frame(Phase.CONSUME, 0f, 0f, reducedMotion = true)!!
        assertEquals(tint, PunchUpPlasmaMath.frame(Phase.CONSUME, 100f, 100f, reducedMotion = true))
        assertEquals(1f, tint.coverage, 0f)
        assertTrue(tint.opacity in 0.1f..0.6f)
        assertNull(PunchUpPlasmaMath.frame(Phase.EMERGE, 0f, 0f, reducedMotion = true))
    }

    @Test
    fun retryResetsCoverageAndErrorCancelApplyOrFocusClearThePlasma() {
        val retry = PunchUpPlasmaMath.phase(Phase.EMERGE, loading)
        assertEquals(Phase.CONSUME, retry)
        assertEquals(0f, frame(retry, 0f).coverage, 0f)
        assertEquals(Phase.EMERGE, PunchUpPlasmaMath.phase(retry, review))

        for (state in listOf(
            loading.copy(isError = true),
            loading.copy(isLoading = false),
            loading.copy(isPunchUp = false),
            review.copy(range = null)
        )) {
            val phase = PunchUpPlasmaMath.phase(Phase.CONSUME, state)
            assertEquals(Phase.IDLE, phase)
            assertNull(PunchUpPlasmaMath.frame(phase, 0f, 0f, reducedMotion = false))
        }
    }

    @Test
    fun rephraseAndHarderRhymeUseOnlyTheGradientFloor() {
        for (action in listOf(RewriteAction.REPHRASE, RewriteAction.HARDER_RHYME)) {
            val state = loading.copy(isPunchUp = action == RewriteAction.PUNCH_UP)
            assertTrue(state.showsGradientFloor)
            assertEquals(Phase.IDLE, PunchUpPlasmaMath.phase(Phase.CONSUME, state))
        }
        assertFalse(loading.showsGradientFloor)
        assertFalse(loading.copy(isPunchUp = false, isError = true).showsGradientFloor)
    }

    private fun frame(phase: Phase, elapsed: Float): PunchUpPlasmaMath.Frame =
        PunchUpPlasmaMath.frame(phase, elapsed, elapsed, reducedMotion = false)!!
}
