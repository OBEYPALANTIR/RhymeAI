package com.rhymeai.app.ui.components

import androidx.compose.ui.graphics.Color
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.model.OneLinerInstantAction
import com.rhymeai.app.ui.theme.rhymePalette
import com.rhymeai.app.util.BeatGrid
import com.rhymeai.app.util.PronunciationDictionary
import com.rhymeai.app.util.ProsodyAnalyzer
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SettingsEditorExamplesTest {
    @Test
    fun `dominant hand example state reflects left and right chrome placement`() {
        val left = dominantHandExampleState(DominantHand.LEFT)
        val right = dominantHandExampleState(DominantHand.RIGHT)

        assertEquals("Left", left.stateLabel)
        assertTrue(left.caption.contains("left"))
        assertEquals("Right", right.stateLabel)
        assertTrue(right.caption.contains("right"))
    }

    @Test
    fun `text size example names the size and keeps the lyric line rhythm`() {
        val actual = textSizeExampleState(16f)
        assertEquals("16 sp", actual.stateLabel)
        assertEquals("Lyrics show at the actual size, 16 sp.", actual.caption)
        val zoomed = textSizeExampleState(24f)
        assertEquals("24 sp", zoomed.stateLabel)
        assertEquals("Lyrics show at 24 sp. Actual Size returns to 16 sp.", zoomed.caption)
        assertEquals("Text size example: 24 sp. ${zoomed.caption}", zoomed.accessibilityDescription)
        // Out-of-range sizes are labelled as the editor shows them.
        assertEquals("32 sp", textSizeExampleState(40f).stateLabel)
        // 17 sp text sat in a 27 sp line box; every size keeps that ratio.
        assertEquals(27f, editorLyricLineHeightSp(17f), 0.001f)
        assertEquals(32f * 27f / 17f, editorLyricLineHeightSp(32f), 0.001f)
    }

    @Test
    fun `one liners example describes the selected instant action`() {
        val keyboard = oneLinerInstantActionExampleState(OneLinerInstantAction.KEYBOARD)
        val mic = oneLinerInstantActionExampleState(OneLinerInstantAction.MIC)

        assertEquals("Keyboard", keyboard.stateLabel)
        assertEquals("Opens One Liners ready to type with the keyboard up.", keyboard.caption)
        assertEquals("One Liners example: Keyboard. ${keyboard.caption}", keyboard.accessibilityDescription)
        assertEquals("Mic", mic.stateLabel)
        assertEquals("Opens One Liners recording right away.", mic.caption)
        assertEquals("One Liners example: Mic. ${mic.caption}", mic.accessibilityDescription)
    }

    @Test
    fun `syllable guide example state reflects on off and rhyme underline interaction`() {
        val off = syllableGuideExampleState(enabled = false, rhymesEnabled = false)
        val coloredWords = syllableGuideExampleState(enabled = true, rhymesEnabled = false)
        val underlined = syllableGuideExampleState(enabled = true, rhymesEnabled = true)

        assertEquals("Off", off.stateLabel)
        assertTrue(off.caption.contains("no syllable marks"))

        assertEquals("On", coloredWords.stateLabel)
        assertTrue(coloredWords.caption.contains("colored by syllable count"))

        assertEquals("On", underlined.stateLabel)
        assertTrue(underlined.caption.contains("underlines"))
    }

    @Test
    fun `assistant and rhyme toggle example states reflect on and off transitions`() {
        assertEquals("On", rhymeFamiliesExampleState(enabled = true).stateLabel)
        assertEquals("Off", rhymeFamiliesExampleState(enabled = false).stateLabel)

        assertEquals("On", wholeSongContextExampleState(enabled = true).stateLabel)
        assertEquals("Off", wholeSongContextExampleState(enabled = false).stateLabel)

        assertEquals("On", stressIpaExampleState(enabled = true).stateLabel)
        assertEquals("Off", stressIpaExampleState(enabled = false).stateLabel)

        assertEquals("On", highlightRhymesExampleState(enabled = true).stateLabel)
        assertEquals("Off", highlightRhymesExampleState(enabled = false).stateLabel)

        val gridOn = beatGridExampleState(enabled = true)
        assertEquals("On", gridOn.stateLabel)
        assertTrue(gridOn.caption.contains("$EDITOR_BEAT_GRID_EXAMPLE_BPM BPM"))
        assertEquals("Off", beatGridExampleState(enabled = false).stateLabel)
    }

    @Test
    fun `syllable guide status note appears only while the live preview shows underlines`() {
        assertNull(syllableGuideStatusNote(enabled = false, rhymesEnabled = false))
        assertNull(syllableGuideStatusNote(enabled = false, rhymesEnabled = true))
        assertNull(syllableGuideStatusNote(enabled = true, rhymesEnabled = false))
        assertEquals(
            "Underlined with Rhyme Families",
            syllableGuideStatusNote(enabled = true, rhymesEnabled = true)
        )
    }

    @Test
    fun `single state example descriptions carry title state label and live caption`() {
        val cases = listOf(
            "Dominant hand" to dominantHandExampleState(DominantHand.LEFT),
            "Syllable Guide" to syllableGuideExampleState(enabled = true, rhymesEnabled = false),
            "Rhyme Families" to rhymeFamiliesExampleState(enabled = false),
            "Whole Song Context" to wholeSongContextExampleState(enabled = false),
            "Stress + IPA" to stressIpaExampleState(enabled = true),
            "Highlight Suggestion Rhymes" to highlightRhymesExampleState(enabled = false),
            "Beat Grid" to beatGridExampleState(enabled = true)
        )
        for ((title, state) in cases) {
            assertEquals("$title example: ${state.stateLabel}. ${state.caption}", state.accessibilityDescription)
        }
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

    @Test
    fun `dominant hand glide keeps the mic on the outer edge and the cluster one width`() {
        val mic = 30
        val pill = 96
        val gap = 8

        val left = dominantHandClusterOffsets(mic, pill, gap, progress = 0f)
        assertEquals(HandClusterOffsets(mic = 0, pill = mic + gap), left)

        val right = dominantHandClusterOffsets(mic, pill, gap, progress = 1f)
        assertEquals(HandClusterOffsets(mic = pill + gap, pill = 0), right)

        // Mid-glide both stay inside the cluster, and spring overshoot never pushes past either edge.
        val clusterWidth = mic + gap + pill
        listOf(-0.05f, 0.25f, 0.5f, 0.75f, 1.05f).forEach { progress ->
            val offsets = dominantHandClusterOffsets(mic, pill, gap, progress)
            assertTrue(offsets.mic in 0..(clusterWidth - mic), "mic at $progress")
            assertTrue(offsets.pill in 0..(clusterWidth - pill), "pill at $progress")
        }
        assertEquals(left, dominantHandClusterOffsets(mic, pill, gap, progress = -0.05f))
        assertEquals(right, dominantHandClusterOffsets(mic, pill, gap, progress = 1.05f))

        assertEquals(0, dominantHandGlideOffset(availableWidth = 300, childWidth = 134, progress = 0f))
        assertEquals(166, dominantHandGlideOffset(availableWidth = 300, childWidth = 134, progress = 1.05f))
        assertEquals(0, dominantHandGlideOffset(availableWidth = 100, childWidth = 134, progress = 1f))
    }
}
