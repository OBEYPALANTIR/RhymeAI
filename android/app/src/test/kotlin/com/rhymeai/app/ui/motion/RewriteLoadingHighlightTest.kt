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
}
