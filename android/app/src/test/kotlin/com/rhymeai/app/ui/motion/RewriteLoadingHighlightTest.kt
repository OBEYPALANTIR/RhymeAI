package com.rhymeai.app.ui.motion

import androidx.compose.ui.text.TextRange
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RewriteLoadingHighlightTest {

    @Test
    fun loopEndpointsWrapCleanly() {
        val start = RewriteGradientFloorMath.frame(0f)
        val end = RewriteGradientFloorMath.frame(1f)

        assertEquals(start.primary.centerX, end.primary.centerX, 0.0001f)
        assertEquals(start.primary.radiusX, end.primary.radiusX, 0.0001f)
        assertEquals(start.secondary.centerX, end.secondary.centerX, 0.0001f)
        assertEquals(start.secondary.radiusY, end.secondary.radiusY, 0.0001f)
    }

    @Test
    fun twoFloorLobesDriftAndMorphDistinctly() {
        val quarter = RewriteGradientFloorMath.frame(0.25f)
        val threeQuarter = RewriteGradientFloorMath.frame(0.75f)

        assertTrue(abs(quarter.primary.centerX - threeQuarter.primary.centerX) > 0.3f)
        assertTrue(abs(quarter.primary.centerX - quarter.secondary.centerX) > 0.15f)
        assertTrue(quarter.primary.centerY > 1f)
        assertTrue(quarter.secondary.centerY > 1f)
    }

    @Test
    fun wallClockElapsedTimeDrivesThreeSecondLoop() {
        val halfway = RewriteGradientFloorMath.advancedProgress(from = 0f, elapsedSeconds = 1.5)
        val looped = RewriteGradientFloorMath.advancedProgress(from = halfway, elapsedSeconds = 1.5)

        assertEquals(0.5f, halfway, 0.0001f)
        assertEquals(0.0f, looped, 0.0001f)
    }

    @Test
    fun darkAppearanceUsesHigherFloorIntensityThanLight() {
        assertTrue(RewriteGradientFloorMath.intensity(isDark = true) > RewriteGradientFloorMath.intensity(isDark = false))
    }

    @Test
    fun highlightStateDefaultsToNotLoadingAndNotError() {
        val state = RewriteHighlightState(range = TextRange(0, 5))
        assertFalse(state.isLoading)
        assertFalse(state.isError)
    }

    @Test
    fun lineSelectionOffsetRangesSplitsMultiLineClampsAndSkipsEmptyLines() {
        // Three lines: "hello\n" (0..5), "\n" (6..6), "world!" (7..12)
        val lineStarts = intArrayOf(0, 6, 7)
        val lineEnds = intArrayOf(5, 6, 13)
        val textLength = 13
        fun lineForOffset(offset: Int): Int = when {
            offset < 6 -> 0
            offset < 7 -> 1
            else -> 2
        }

        // Multi-line selection spanning an empty middle line
        val multi = RewriteGradientFloorMath.lineSelectionOffsetRanges(
            start = 2,
            end = 10,
            textLength = textLength,
            lineForOffset = ::lineForOffset,
            lineStart = { lineStarts[it] },
            lineEnd = { lineEnds[it] }
        )
        assertEquals(listOf(2..4, 7..9), multi)

        // Single-line selection
        val single = RewriteGradientFloorMath.lineSelectionOffsetRanges(
            start = 7,
            end = 12,
            textLength = textLength,
            lineForOffset = ::lineForOffset,
            lineStart = { lineStarts[it] },
            lineEnd = { lineEnds[it] }
        )
        assertEquals(listOf(7..11), single)

        // Collapsed / out-of-bounds selection returns empty
        val collapsed = RewriteGradientFloorMath.lineSelectionOffsetRanges(
            start = 5,
            end = 5,
            textLength = textLength,
            lineForOffset = ::lineForOffset,
            lineStart = { lineStarts[it] },
            lineEnd = { lineEnds[it] }
        )
        assertTrue(collapsed.isEmpty())

        // Overshoot end clamps safely to textLength
        val clamped = RewriteGradientFloorMath.lineSelectionOffsetRanges(
            start = -4,
            end = 999,
            textLength = textLength,
            lineForOffset = ::lineForOffset,
            lineStart = { lineStarts[it] },
            lineEnd = { lineEnds[it] }
        )
        assertEquals(listOf(0..4, 7..12), clamped)
    }
}
