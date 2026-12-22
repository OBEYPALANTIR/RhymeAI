package com.rhymeai.app.data.model

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class EditorFontSizeTest {
    @Test
    fun `range default and step match the Mac text zoom`() {
        assertEquals(16f, EditorFontSize.DEFAULT_SP)
        assertEquals(12f, EditorFontSize.MIN_SP)
        assertEquals(32f, EditorFontSize.MAX_SP)
        assertEquals(18f, EditorFontSize.bigger(16f))
        assertEquals(14f, EditorFontSize.smaller(16f))
    }

    @Test
    fun `sizes outside the range or unreadable fall back inside it`() {
        assertEquals(12f, EditorFontSize.clamped(4f))
        assertEquals(32f, EditorFontSize.clamped(90f))
        assertEquals(16f, EditorFontSize.clamped(null))
        assertEquals(16f, EditorFontSize.clamped(Float.NaN))
        assertEquals(16f, EditorFontSize.clamped(Float.POSITIVE_INFINITY))
        assertEquals(21f, EditorFontSize.clamped(21f))
    }

    @Test
    fun `zoom stops at each end and Actual Size is the default`() {
        assertEquals(32f, EditorFontSize.bigger(31f))
        assertEquals(32f, EditorFontSize.bigger(32f))
        assertEquals(12f, EditorFontSize.smaller(13f))
        assertEquals(12f, EditorFontSize.smaller(12f))
        assertFalse(EditorFontSize.canGrow(32f))
        assertTrue(EditorFontSize.canGrow(30f))
        assertFalse(EditorFontSize.canShrink(12f))
        assertTrue(EditorFontSize.canShrink(14f))
        assertTrue(EditorFontSize.isDefault(16f))
        assertFalse(EditorFontSize.isDefault(18f))
    }
}
