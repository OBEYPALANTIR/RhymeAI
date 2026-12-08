package com.rhymeai.app.ui.screens

import androidx.compose.ui.unit.LayoutDirection
import kotlin.test.Test
import kotlin.test.assertEquals

class OneLinersSwipeHintTest {
    @Test
    fun `send and trash directions mirror with the layout`() {
        assertEquals("Swipe right to send to a song, swipe left to trash. Used lines stay.", oneLinersSwipeHint(LayoutDirection.Ltr))
        assertEquals("Swipe left to send to a song, swipe right to trash. Used lines stay.", oneLinersSwipeHint(LayoutDirection.Rtl))
    }
}
