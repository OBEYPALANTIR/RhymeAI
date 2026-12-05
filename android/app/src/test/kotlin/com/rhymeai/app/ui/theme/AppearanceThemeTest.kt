package com.rhymeai.app.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import com.rhymeai.app.data.model.AppAppearance
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AppearanceThemeTest {
    @Test
    fun `each appearance selects its canonical background and action palette`() {
        assertEquals(PaperWhite, colorSchemeFor(AppAppearance.INK).background)
        assertEquals(Ink, colorSchemeFor(AppAppearance.INK).primary)

        assertEquals(PaperIvory, colorSchemeFor(AppAppearance.PAPER).background)
        assertEquals(Pencil, colorSchemeFor(AppAppearance.PAPER).primary)

        assertEquals(Graphite, colorSchemeFor(AppAppearance.GRAPHITE).background)
        assertEquals(GraphiteWarmWhite, colorSchemeFor(AppAppearance.GRAPHITE).primary)
    }

    @Test
    fun `selection colors use the authored appearance tokens`() {
        assertEquals(InkSurfaceHighest, selectionColorFor(AppAppearance.INK))
        assertEquals(PaperSurfaceHighest, selectionColorFor(AppAppearance.PAPER))
        assertEquals(GraphiteSelection, selectionColorFor(AppAppearance.GRAPHITE))
    }

    @Test
    fun `paper tone blends canonical palettes with readable ink throughout`() {
        assertEquals(InkColorScheme, lightAppearanceBlend(0f))
        assertEquals(PaperColorScheme, lightAppearanceBlend(1f))
        assertTrue(lightAppearanceBlend(0.5f).background !in listOf(PaperWhite, PaperIvory))
        for (step in 0..20) {
            val scheme = lightAppearanceBlend(step / 20f)
            val pairs = listOf(
                scheme.background to scheme.onBackground,
                scheme.surface to scheme.onSurface,
                scheme.surfaceContainerLow to scheme.onSurfaceVariant,
                scheme.surfaceContainerHigh to scheme.onSurfaceVariant,
                scheme.primary to scheme.onPrimary
            )
            pairs.forEach { (fill, ink) ->
                val (light, dark) = listOf(fill.luminance(), ink.luminance()).sortedDescending()
                val ratio = (light + 0.05f) / (dark + 0.05f)
                assertTrue(ratio >= 4.5f, "Blend step $step has $ratio:1 for $ink on $fill")
            }
        }
    }

    @Test
    fun `selected song row secondary text clears 5 to 1 in every appearance`() {
        AppAppearance.entries.forEach { appearance ->
            val scheme = colorSchemeFor(appearance)
            val text = scheme.onPrimaryContainer
                .copy(alpha = DesignTokens.Drawer.selectedRowSecondaryAlpha)
                .compositeOver(scheme.primaryContainer)
            val (light, dark) = listOf(text.luminance(), scheme.primaryContainer.luminance()).sortedDescending()
            val ratio = (light + 0.05f) / (dark + 0.05f)
            assertTrue(ratio >= 5.0f, "$appearance selected-row secondary text is $ratio:1")
        }
    }

    @Test
    fun `light appearances use a light error container and graphite keeps its dark one`() {
        listOf(AppAppearance.INK, AppAppearance.PAPER).forEach { appearance ->
            val scheme = colorSchemeFor(appearance)
            assertEquals(Color(0xFFF9DEDC), scheme.errorContainer, "$appearance errorContainer")
            assertEquals(Color(0xFF410E0B), scheme.onErrorContainer, "$appearance onErrorContainer")
            assertTrue(scheme.errorContainer.luminance() > 0.5f, "$appearance errorContainer reads light")
        }
        val graphite = colorSchemeFor(AppAppearance.GRAPHITE)
        assertEquals(OnErrorDark, graphite.errorContainer)
        assertEquals(ErrorDark, graphite.onErrorContainer)
    }

    @Test
    fun `placeholder colors remain readable on interactive surfaces`() {
        assertEquals(InkOutlineStrong, placeholderColorFor(AppAppearance.INK))
        assertEquals(PaperMuted, placeholderColorFor(AppAppearance.PAPER))
        assertEquals(GraphitePlaceholder, placeholderColorFor(AppAppearance.GRAPHITE))
    }

    @Test
    fun `graphite alone uses the dark analysis palette`() {
        assertFalse(AppAppearance.INK.isDark)
        assertFalse(AppAppearance.PAPER.isDark)
        assertTrue(AppAppearance.GRAPHITE.isDark)

        assertEquals(RhymePaletteLight, rhymePalette(AppAppearance.INK.isDark))
        assertEquals(RhymePaletteLight, rhymePalette(AppAppearance.PAPER.isDark))
        assertEquals(RhymePaletteDark, rhymePalette(AppAppearance.GRAPHITE.isDark))
    }

    @Test
    fun `light rhyme palette matches the approved contrast-safe tokens`() {
        assertEquals(
            listOf(
                Color(0xFFB91C1C),
                Color(0xFF92400E),
                Color(0xFF166534),
                Color(0xFF0369A1),
                Color(0xFF6D28D9),
                Color(0xFFBE185D),
                Color(0xFF9A3412),
                Color(0xFF155E75),
                Color(0xFF047857),
                Color(0xFF7E22CE),
                Color(0xFF854D0E),
                Color(0xFF3F6212)
            ),
            RhymePaletteLight
        )
    }

    @Test
    fun `appearance theme installs restrained authored shapes`() {
        assertEquals(RoundedCornerShape(DesignTokens.Radius.sm), RhymeShapes.small)
        assertEquals(RoundedCornerShape(DesignTokens.Radius.md), RhymeShapes.medium)
        assertEquals(RoundedCornerShape(DesignTokens.Radius.lg), RhymeShapes.large)
    }
}
