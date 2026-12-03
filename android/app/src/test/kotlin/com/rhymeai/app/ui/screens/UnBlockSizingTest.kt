package com.rhymeai.app.ui.screens

import androidx.compose.ui.unit.dp
import kotlin.test.Test
import kotlin.test.assertEquals

class UnBlockSizingTest {
    @Test
    fun normalWordmarkUsesPhiSquaredRestingWidth() {
        assertEquals(144.dp, unBlockButtonWidth(60.dp, 300.dp))
    }

    @Test
    fun enlargedWordmarkExpandsWithoutExceedingAvailableWidth() {
        assertEquals(171.dp, unBlockButtonWidth(120.dp, 240.dp))
        assertEquals(160.dp, unBlockButtonWidth(120.dp, 160.dp))
    }

    @Test
    fun wordmarkWidthIncludesOpticalOverhang() {
        assertEquals(74.dp, unBlockWordmarkWidth(70.dp))
    }

    @Test
    fun recordingPillContentAddsPaddingGapAndStopGlyph() {
        // 16dp start padding + title + 8dp gap + elapsed + 55dp glyph.
        assertEquals(209.dp, recordingPillContentWidth(titleWidth = 100.dp, elapsedWidth = 30.dp))
    }

    @Test
    fun recordingPillMaxWidthLeavesGuttersGapAndCollapsedUnBlock() {
        // A 411dp phone: 2 × 21dp gutters, a 55dp UnBlock circle and an 8dp gap.
        assertEquals(306.dp, recordingPillMaxWidth(411.dp))
    }

    @Test
    fun recordingPillGrowsForALongTitleWithinTheAvailableWidth() {
        assertEquals(216.dp, recordingPillWidth(contentWidth = 180.dp, maxAvailableWidth = 306.dp))
        assertEquals(250.dp, recordingPillWidth(contentWidth = 250.dp, maxAvailableWidth = 306.dp))
        assertEquals(306.dp, recordingPillWidth(contentWidth = 400.dp, maxAvailableWidth = 306.dp))
    }

    @Test
    fun recordingPillNeverShrinksBelowItsRestingRecordingWidth() {
        assertEquals(216.dp, recordingPillWidth(contentWidth = 400.dp, maxAvailableWidth = 200.dp))
    }
}
