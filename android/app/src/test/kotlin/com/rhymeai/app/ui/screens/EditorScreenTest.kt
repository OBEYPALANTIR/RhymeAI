package com.rhymeai.app.ui.screens

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class EditorScreenTest {
    @Test
    fun onlyCombinedColoringMountsUnderlinesAndDeletingTheLastWordCanStillFade() {
        assertTrue(syllableUnderlinesActive(false, true, true, " ", false))
        assertFalse(syllableUnderlinesActive(false, true, false, "verse", false))
        assertFalse(syllableUnderlinesActive(false, false, true, "verse", false))
        assertFalse(syllableUnderlinesActive(true, true, true, "verse", false))
        assertFalse(syllableUnderlinesActive(false, true, true, "verse", true))
        assertFalse(syllableUnderlinesActive(false, true, true, "", false))
    }

    @Test
    fun cursorFallbackCountsBlankAndWrappedLinesOnlyUpToTheCursor() {
        val text = "abcd\n\n12345\nxy"
        val expected = listOf(0, 0, 0, 0, 1, 1, 2, 2, 2, 2, 3, 3, 4, 4, 4)
        assertEquals(expected, (0..text.length).map { estimateCursorVisualLine(text, it, 4) })
        assertEquals(0, estimateCursorVisualLine(text, -1, 4))
        assertEquals(4, estimateCursorVisualLine(text, Int.MAX_VALUE, 4))
        assertEquals(3, estimateCursorVisualLine("\n\n\n", 3, 1))
    }

    @Test
    fun `history controls yield to active recording`() {
        assertTrue(historyControlsVisible(editorActionsVisible = true, isRecording = false))
        assertFalse(historyControlsVisible(editorActionsVisible = true, isRecording = true))
        assertFalse(historyControlsVisible(editorActionsVisible = false, isRecording = false))
    }

    @Test
    fun `song notebook, one liners and AI setup from set up model keep the rewrite selection, other modals clear it`() {
        assertTrue(modalKeepsRewriteSelection(songNotebookOpen = true, oneLinersOpen = false, aiSetupOpen = false))
        assertTrue(modalKeepsRewriteSelection(songNotebookOpen = false, oneLinersOpen = true, aiSetupOpen = false))
        assertTrue(modalKeepsRewriteSelection(songNotebookOpen = false, oneLinersOpen = false, aiSetupOpen = true))
        assertFalse(modalKeepsRewriteSelection(songNotebookOpen = false, oneLinersOpen = false, aiSetupOpen = false))
    }

    @Test
    fun `compact editor stats format zero counts`() {
        val result = compactEditorStats(wordCount = 0, syllableCount = 0)

        assertEquals("0w · 0s", result)
    }

    @Test
    fun `compact editor stats preserve multi digit counts`() {
        val result = compactEditorStats(wordCount = 12, syllableCount = 34)

        assertEquals("12w · 34s", result)
    }

    @Test
    fun `lyric stats follow each consecutive edit with no blank step`() {
        var text = "[Verse]\nnight light burning"
        while (text != "[Verse]\n") {
            val stats = lyricStatsFor(text)
            val words = text.substringAfter('\n').split(' ').count { it.isNotEmpty() }
            assertEquals(words, stats.wordCount, text)
            assertTrue(stats.syllableCount >= words, text)
            text = text.dropLast(1)
        }
        assertEquals(LyricStatsSnapshot(wordCount = 0, syllableCount = 0), lyricStatsFor(text))
    }
}
