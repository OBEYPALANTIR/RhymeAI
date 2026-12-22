package com.rhymeai.app.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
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
    fun `each appearance selects its canonical success confirmation pair with AA contrast`() {
        val ink = colorSchemeFor(AppAppearance.INK)
        val paper = colorSchemeFor(AppAppearance.PAPER)
        val graphite = colorSchemeFor(AppAppearance.GRAPHITE)

        assertEquals(SuccessLight, ink.tertiary)
        assertEquals(OnSuccessLight, ink.onTertiary)
        assertEquals(SuccessLight, paper.tertiary)
        assertEquals(OnSuccessLight, paper.onTertiary)
        assertEquals(SuccessDark, graphite.tertiary)
        assertEquals(OnSuccessDark, graphite.onTertiary)

        for (appearance in AppAppearance.entries) {
            val scheme = colorSchemeFor(appearance)
            val labelRatio = contrastRatio(scheme.onTertiary, scheme.tertiary)
            assertTrue(labelRatio >= 4.5f, "$appearance Use line label on green fill is $labelRatio:1")
            val containerRatio = contrastRatio(scheme.tertiary, scheme.surfaceContainer)
            assertTrue(containerRatio >= 3.0f, "$appearance Use line green fill on suggestion card is $containerRatio:1")
        }
    }

    @Test
    fun `selection colors use the authored appearance tokens`() {
        assertEquals(InkSurfaceHighest, colorSchemeFor(AppAppearance.INK).primaryContainer)
        assertEquals(Color(0xFFD8CDB4), colorSchemeFor(AppAppearance.PAPER).primaryContainer)
        assertEquals(GraphiteSelection, colorSchemeFor(AppAppearance.GRAPHITE).primaryContainer)
        assertEquals(lerp(InkSurfaceHighest, PaperSelection, 0.5f), lightAppearanceBlend(0.5f).primaryContainer)
    }

    @Test
    fun `lyric ink and all analysis colors clear AA on bare and selected lyrics`() {
        for (appearance in AppAppearance.entries) {
            val scheme = colorSchemeFor(appearance)
            val selection = lyricSelectionBackground(appearance)
            val rhymeColors = rhymePalette(appearance.isDark)
            val syllableColors = (1..4).map { syllableColor(it, appearance.isDark) }
            assertEquals(12, rhymeColors.distinct().size)
            assertEquals(4, syllableColors.distinct().size)
            assertEquals(1f, selection.alpha)
            assertTrue(contrastRatio(selection, scheme.background) >= 1.1f, "$appearance selection visibility")

            for (background in listOf(scheme.background, selection)) {
                for (foreground in listOf(scheme.onBackground) + rhymeColors + syllableColors) {
                    val ratio = contrastRatio(foreground, background)
                    assertTrue(ratio >= 4.5f, "$appearance: $foreground on $background is $ratio:1")
                }
            }
        }
    }

    @Test
    fun `strong outlines clear nontext contrast across appearance canvases and surfaces`() {
        for (appearance in AppAppearance.entries) {
            val scheme = colorSchemeFor(appearance)
            val (strong, resting) = when (appearance) {
                AppAppearance.INK -> Color(0xFF5E5E58) to Color(0xFFB5B5AD)
                AppAppearance.PAPER -> Color(0xFF696257) to Color(0xFFB7AC94)
                AppAppearance.GRAPHITE -> Color(0xFF7B766D) to Color(0xFF484843)
            }
            assertEquals(strong, scheme.outline)
            assertEquals(resting, scheme.outlineVariant)
            val surfaces = listOf(
                scheme.background, scheme.surface, scheme.surfaceVariant, scheme.surfaceBright, scheme.surfaceDim,
                scheme.surfaceContainerLowest, scheme.surfaceContainerLow, scheme.surfaceContainer,
                scheme.surfaceContainerHigh, scheme.surfaceContainerHighest
            )
            for (surface in surfaces.distinct()) {
                val ratio = contrastRatio(scheme.outline, surface)
                assertTrue(ratio >= 3f, "$appearance outline against $surface is $ratio:1")
            }
        }
    }

    private fun contrastRatio(first: Color, second: Color): Float {
        val (light, dark) = listOf(first.luminance(), second.luminance()).sortedDescending()
        return (light + 0.05f) / (dark + 0.05f)
    }

    @Test
    fun `paper tone blends canonical palettes with readable ink throughout`() {
        assertEquals(InkColorScheme, lightAppearanceBlend(0f))
        assertEquals(PaperColorScheme, lightAppearanceBlend(1f))
        assertTrue(lightAppearanceBlend(0.5f).background !in listOf(PaperWhite, PaperIvory))
        for (step in 0..20) {
            val fraction = step / 20f
            val scheme = lightAppearanceBlend(fraction)
            val pairs = listOf(
                scheme.background to scheme.onBackground,
                scheme.surface to scheme.onSurface,
                scheme.surfaceContainerLow to scheme.onSurfaceVariant,
                scheme.surfaceContainerHigh to scheme.onSurfaceVariant,
                scheme.primary to scheme.onPrimary,
                scheme.primaryContainer to scheme.onBackground,
                scheme.surfaceContainerLow to placeholderColorFor(AppAppearance.PAPER, fraction)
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
    fun `placeholder follows the current blend in either direction and snaps for graphite`() {
        assertEquals(InkOutlineStrong, placeholderColorFor(AppAppearance.INK))
        assertEquals(PaperMuted, placeholderColorFor(AppAppearance.PAPER))
        assertEquals(InkOutlineStrong, placeholderColorFor(AppAppearance.PAPER, 0f))
        assertEquals(PaperMuted, placeholderColorFor(AppAppearance.INK, 1f))
        val halfway = lerp(InkOutlineStrong, PaperMuted, 0.5f)
        assertEquals(halfway, placeholderColorFor(AppAppearance.PAPER, 0.5f))
        assertEquals(halfway, placeholderColorFor(AppAppearance.INK, 0.5f))
        assertEquals(GraphitePlaceholder, placeholderColorFor(AppAppearance.GRAPHITE, 0.5f))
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
                Color(0xFF056D4E),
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

    @Test
    fun `trash delete forever and neutral suggestion badges clear AA contrast`() {
        for (appearance in AppAppearance.entries) {
            val scheme = colorSchemeFor(appearance)
            val trashErrorRatio = contrastRatio(scheme.error, scheme.surface)
            assertTrue(trashErrorRatio >= 4.5f, "$appearance Delete Forever error on surface is $trashErrorRatio:1")
            val badgeRatio = contrastRatio(scheme.onSurfaceVariant, scheme.surfaceContainerHigh)
            assertTrue(badgeRatio >= 4.5f, "$appearance suggestion badge text on high container is $badgeRatio:1")
        }
    }
}
