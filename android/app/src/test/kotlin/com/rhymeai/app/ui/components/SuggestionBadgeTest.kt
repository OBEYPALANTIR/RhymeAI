package com.rhymeai.app.ui.components

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SuggestionBadgeTest {
    @Test
    fun `verified tiers use title case and unverified lines have no tier`() {
        assertEquals("Perfect", suggestionTierLabel(2))
        assertEquals("Near", suggestionTierLabel(1))
        assertEquals("Slant", suggestionTierLabel(3))
        assertNull(suggestionTierLabel(0))
    }

    @Test
    fun `hook and rhyme descriptions match across cards`() {
        assertEquals("Hook", suggestionRhymeBadgeLabel(2, isHook = true))
        assertEquals("Perfect", suggestionRhymeBadgeLabel(2, isHook = false))
        assertEquals("Hook, Perfect rhyme", suggestionRhymeBadgeDescription(2, isHook = true))
        assertEquals("Hook rhyme", suggestionRhymeBadgeDescription(0, isHook = true))
        assertEquals("Slant rhyme", suggestionRhymeBadgeDescription(3, isHook = false))
        assertNull(suggestionRhymeBadgeDescription(0, isHook = false))
    }

    @Test
    fun `syllable badge abbreviates visually and speaks the full unit`() {
        assertEquals("1 syl", suggestionSyllableLabel(1))
        assertEquals("10 syl", suggestionSyllableLabel(10))
        assertEquals("1 syllable", suggestionSyllableDescription(1))
        assertEquals("10 syllables", suggestionSyllableDescription(10))
    }
}
