package com.rhymeai.app.ui.components

import com.rhymeai.app.RhymeContext
import com.rhymeai.app.RhymeContextAnalyzer
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class RhymeSchemeDisplayTest {
    @Test
    fun headerFreeLyricsKeepTheirSchemePositions() {
        val lyrics = "first light\nsecond night\nthird rain"
        val rows = rowsFor(lyrics)

        // The last row is the line a suggestion would add.
        assertEquals(listOf("A", "A", "B", "B"), rows.map { it.letter })
        assertEquals(listOf(false, false, false, true), rows.map { it.isCurrent })
    }

    @Test
    fun verseHeaderRemainsVisibleWithoutTakingALetter() {
        val lyrics = "[Verse]\nfirst light\nsecond night\nthird rain"
        val rows = rowsFor(lyrics)

        assertEquals("[Verse]", rows.first().line)
        assertEquals(listOf(null, "A", "A", "B", "B"), rows.map { it.letter })
        assertTrue(rows.last().isCurrent)
        assertEquals("", rows.last().line)
    }

    @Test
    fun whitespaceOnlyLineEndsTheStanzaAndCurrentBlankUsesAnalyzerLetter() {
        val lyrics = "[Verse]\nfirst light\n \nsecond night\n"
        val context = RhymeContextAnalyzer.compute(lyrics, lyrics.length, "AABB")
        val rows = rhymeSchemeRows(context, "AABB")

        assertEquals(listOf("second night", ""), rows.map { it.line })
        assertEquals("A", context.currentLetter)
        assertEquals("second night", context.targetLine)
        assertEquals(listOf("A", context.currentLetter), rows.map { it.letter })
        assertFalse(rows[0].isCurrent)
        assertTrue(rows[1].isCurrent)
    }

    @Test
    fun earlierCaretMarksTheLineAfterItWhileLaterRowsKeepTheirLetters() {
        val lyrics = "[Verse]\nfirst light\nsecond night\nthird rain"
        val context = RhymeContextAnalyzer.compute(lyrics, lyrics.indexOf("second") + 3, "AABB")
        val rows = rhymeSchemeRows(context, "AABB")

        assertEquals(listOf(null, "A", "A", "B", "B"), rows.map { it.letter })
        assertEquals(listOf(false, false, false, true, false), rows.map { it.isCurrent })
        assertEquals("", rows.single { it.isCurrent }.line)
        assertEquals(context.currentLetter, rows.single { it.isCurrent }.letter)
    }

    @Test
    fun longStanzaWindowsAroundInsertionAndRetainsItsAnchor() {
        val lyrics = (1..17).joinToString("\n") { "line $it" }
        fun check(scheme: String, cursorLine: Int, expected: List<String>, anchor: String?) {
            val cursor = lyrics.indexOf("line $cursorLine\n")
            val context = RhymeContextAnalyzer.compute(lyrics, cursor, scheme)
            val rows = rhymeSchemeRows(context, scheme)
            val current = rows.single { it.isCurrent }
            assertEquals(expected, rows.map { it.line }, scheme)
            assertEquals("", current.line, scheme)
            assertEquals(context.currentLetter, current.letter, scheme)
            assertEquals(anchor, context.targetLine, scheme)
            assertEquals(anchor, rows.takeWhile { !it.isCurrent }.lastOrNull { it.letter == current.letter }?.line, scheme)
        }

        check("ABAB", 8, listOf("line 6", "line 7", "line 8", ""), "line 7")
        check("ABAB", 1, listOf("line 1", "", "line 2", "line 3"), null)
        check("AABB", 4, listOf("line 2", "line 3", "line 4", ""), "line 2")
        check("ABCB", 4, listOf("line 1", "line 2", "line 3", "line 4", ""), "line 1")
        check("AB", 1, listOf("line 1", ""), null)
        check("AABCCB", 5, listOf("line 1", "line 2", "line 3", "line 4", "line 5", ""), "line 3")
        check("A", 8, listOf("line 8", ""), "line 8")
        assertEquals(listOf(""), rowsFor(" ", scheme = "A").map { it.line.trim() })
    }

    @Test
    fun windowStaysWithinActiveSectionAndKeepsHeaderOnlyAtStart() {
        val lyrics = "[Verse]\nearlier\n[Chorus]\none\ntwo\nthree\nfour\n[Bridge]\nlater"
        assertEquals(listOf("[Verse]", "earlier", ""), rowsFor(lyrics, lyrics.indexOf("earlier")).map { it.line })
        val atStart = rowsFor(lyrics, lyrics.indexOf("[Chorus]"))
        assertEquals(listOf("[Chorus]", "", "one", "two", "three"), atStart.map { it.line })
        val atEnd = rowsFor(lyrics, lyrics.indexOf("four"))
        assertEquals(listOf("two", "three", "four", ""), atEnd.map { it.line })
    }

    @Test
    fun whitespaceOnlyCurrentRowKeepsItsInsertionSlot() {
        val rows = rowsFor("one\ntwo\n \t", scheme = "ABAB")
        assertEquals(RhymeSchemeRow(" \t", "A", true), rows.last())
    }

    @Test
    fun skipsNonCurrentBlanksAndHandlesHeaderOrMissingCurrentRow() {
        val context = RhymeContext(null, "B", listOf("[Verse]", "one", " ", "", "two"), 3)
        assertEquals(listOf("[Verse]", "one", "", "two"), rhymeSchemeRows(context, "ABAB").map { it.line })
        assertEquals(listOf(RhymeSchemeRow("[Verse]", null, true)), rhymeSchemeRows(context.copy(currentLineIndex = 0), "ABAB"))
        assertTrue(rhymeSchemeRows(context.copy(currentLineIndex = -1), "ABAB").isEmpty())
        assertTrue(rhymeSchemeRows(context.copy(stanzaLines = emptyList()), "ABAB").isEmpty())
        assertTrue(rhymeSchemeRows(context, "").isEmpty())
    }

    private fun rowsFor(lyrics: String, cursor: Int = lyrics.length, scheme: String = "AABB") =
        rhymeSchemeRows(RhymeContextAnalyzer.compute(lyrics, cursor, scheme), scheme)
}
