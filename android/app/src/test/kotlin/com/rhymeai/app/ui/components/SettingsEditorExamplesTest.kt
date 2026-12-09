package com.rhymeai.app.ui.components

import androidx.compose.ui.graphics.Color
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.ui.theme.rhymePalette
import com.rhymeai.app.util.BeatGrid
import com.rhymeai.app.util.PronunciationDictionary
import com.rhymeai.app.util.ProsodyAnalyzer
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class SettingsEditorExamplesTest {
    @Test
    fun `dominant hand example state reflects left and right chrome placement`() {
        val left = dominantHandExampleState(DominantHand.LEFT)
        val right = dominantHandExampleState(DominantHand.RIGHT)

        assertEquals("Left", left.badge)
        assertTrue(left.caption.contains("left"))
        assertEquals("Right", right.badge)
        assertTrue(right.caption.contains("right"))
    }

    @Test
    fun `syllable guide example state reflects on off and rhyme underline interaction`() {
        val off = syllableGuideExampleState(enabled = false, rhymesEnabled = false)
        val coloredWords = syllableGuideExampleState(enabled = true, rhymesEnabled = false)
        val underlined = syllableGuideExampleState(enabled = true, rhymesEnabled = true)

        assertEquals("Off", off.badge)
        assertTrue(off.caption.contains("no syllable marks"))

        assertEquals("On", coloredWords.badge)
        assertTrue(coloredWords.caption.contains("colored by syllable count"))

        assertEquals("On", underlined.badge)
        assertTrue(underlined.caption.contains("underlines"))
    }

    @Test
    fun `assistant and rhyme toggle example states reflect on and off transitions`() {
        assertEquals("On", rhymeFamiliesExampleState(enabled = true).badge)
        assertEquals("Off", rhymeFamiliesExampleState(enabled = false).badge)

        assertEquals("On", wholeSongContextExampleState(enabled = true).badge)
        assertEquals("Off", wholeSongContextExampleState(enabled = false).badge)

        assertEquals("On", stressIpaExampleState(enabled = true).badge)
        assertEquals("Off", stressIpaExampleState(enabled = false).badge)

        assertEquals("On", highlightRhymesExampleState(enabled = true).badge)
        assertEquals("Off", highlightRhymesExampleState(enabled = false).badge)

        val gridOn = beatGridExampleState(enabled = true)
        assertEquals("On", gridOn.badge)
        assertTrue(gridOn.caption.contains("$EDITOR_BEAT_GRID_EXAMPLE_BPM BPM"))
        assertEquals("Off", beatGridExampleState(enabled = false).badge)
    }

    @Test
    fun `sample lines cover all syllable buckets two rhyme families and beat grid prosody`() {
        val asset = sequenceOf(
            "../../shared/pronunciation/cmudict-rhymeai.tsv",
            "../shared/pronunciation/cmudict-rhymeai.tsv",
            "shared/pronunciation/cmudict-rhymeai.tsv"
        ).map(::File).first(File::isFile)
        asset.inputStream().use(PronunciationDictionary::initialize)

        val syllableSpans = analyzeSyllableUnderlines(EDITOR_SYLLABLE_EXAMPLE, enabled = true)
        val buckets = syllableSpans.map { it.syllableCount.coerceIn(1, 4) }.toSet()
        assertEquals(setOf(1, 2, 3, 4), buckets)

        val rhymeText = buildAnalysisText(
            text = EDITOR_RHYME_EXAMPLE,
            baseTextColor = Color.Black,
            rhymePalette = rhymePalette(isDark = false),
            isDark = false,
            rhymeEnabled = true,
            syllablesEnabled = false
        )
        val rhymeColors = rhymeText.spanStyles.map { it.item.color }.distinct()
        assertTrue(rhymeColors.size >= 2, "Expected at least two distinct rhyme family colors, got $rhymeColors")

        val grid = BeatGrid.compute(EDITOR_ASSISTANT_EXAMPLE, bpm = EDITOR_BEAT_GRID_EXAMPLE_BPM)
        assertEquals(1, grid.lines.size)
        assertEquals(4, grid.lines.first().syllableCount)
        assertEquals(BeatGrid.Fit.FITS, grid.lines.first().fit)

        val prosody = ProsodyAnalyzer.analyzeLine(EDITOR_ASSISTANT_EXAMPLE)
        assertEquals(4, prosody.syllableCount)
        assertTrue(prosody.feet.isNotBlank())
        assertTrue(prosody.ipa.isNotBlank())
    }
}
