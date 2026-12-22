package com.rhymeai.app.ui.screens

import com.rhymeai.app.ui.components.letterDelay
import com.rhymeai.app.ui.components.timerDelay
import kotlin.test.Test
import kotlin.test.assertEquals

class RecordingMorphTest {
    @Test fun timerEntersFromColonAndLettersRollFromLeft() {
        assertEquals(listOf(240, 200, 160, 200, 240), (0..4).map(::timerDelay))
        assertEquals(listOf(0, 15, 30, 45, 60, 75, 90), "UnBlock".indices.map { letterDelay(it, true) })
        assertEquals(listOf(100, 115, 130, 145, 160, 175, 190), "UnBlock".indices.map { letterDelay(it, false) })
    }
}
