package com.rhymeai.app.ui.theme

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import com.rhymeai.app.data.model.AppAppearance

val InkColorScheme = lightColorScheme(
    primary = Ink,
    onPrimary = PaperWhite,
    primaryContainer = InkSurfaceHighest,
    onPrimaryContainer = Ink,
    inversePrimary = GraphiteWarmWhite,
    secondary = Pencil,
    onSecondary = PaperWhite,
    secondaryContainer = InkSurfaceHigh,
    onSecondaryContainer = Ink,
    tertiary = SuccessLight,
    onTertiary = OnSuccessLight,
    tertiaryContainer = SuccessContainerLight,
    onTertiaryContainer = OnSuccessContainerLight,
    background = PaperWhite,
    onBackground = Ink,
    surface = PaperWhite,
    onSurface = Ink,
    surfaceVariant = InkSurface,
    onSurfaceVariant = InkMuted,
    surfaceTint = Ink,
    inverseSurface = GraphiteSurfaceBase,
    inverseOnSurface = GraphiteWarmWhite,
    error = ErrorLight,
    onError = OnErrorLight,
    errorContainer = ErrorContainerLight,
    onErrorContainer = OnErrorContainerLight,
    outline = InkOutlineStrong,
    outlineVariant = InkOutline,
    scrim = InkScrim,
    surfaceBright = PaperWhite,
    surfaceDim = InkSurfaceHigh,
    surfaceContainer = InkSurface,
    surfaceContainerHigh = InkSurfaceHigh,
    surfaceContainerHighest = InkSurfaceHighest,
    surfaceContainerLow = InkSurfaceLow,
    surfaceContainerLowest = PaperWhite
)

val PaperColorScheme = lightColorScheme(
    primary = Pencil,
    onPrimary = PaperActionForeground,
    primaryContainer = PaperSelection,
    onPrimaryContainer = Pencil,
    inversePrimary = GraphiteWarmWhite,
    secondary = PaperMuted,
    onSecondary = PaperActionForeground,
    secondaryContainer = PaperSurfaceHigh,
    onSecondaryContainer = Pencil,
    tertiary = SuccessLight,
    onTertiary = OnSuccessLight,
    tertiaryContainer = SuccessContainerLight,
    onTertiaryContainer = OnSuccessContainerLight,
    background = PaperIvory,
    onBackground = Pencil,
    surface = PaperSurface,
    onSurface = Pencil,
    surfaceVariant = PaperSurfaceContainer,
    onSurfaceVariant = PaperMuted,
    surfaceTint = Pencil,
    inverseSurface = Pencil,
    inverseOnSurface = PaperActionForeground,
    error = ErrorLight,
    onError = OnErrorLight,
    errorContainer = ErrorContainerLight,
    onErrorContainer = OnErrorContainerLight,
    outline = PaperOutlineStrong,
    outlineVariant = PaperOutline,
    scrim = PaperScrim,
    surfaceBright = PaperSurface,
    surfaceDim = PaperSurfaceHigh,
    surfaceContainer = PaperSurfaceContainer,
    surfaceContainerHigh = PaperSurfaceHigh,
    surfaceContainerHighest = PaperSurfaceHighest,
    surfaceContainerLow = PaperSurfaceLow,
    surfaceContainerLowest = PaperIvory
)

val GraphiteColorScheme = darkColorScheme(
    primary = GraphiteWarmWhite,
    onPrimary = Graphite,
    primaryContainer = GraphiteSelection,
    onPrimaryContainer = GraphiteWarmWhite,
    inversePrimary = Ink,
    secondary = GraphiteMuted,
    onSecondary = Graphite,
    secondaryContainer = GraphiteSurfaceHigh,
    onSecondaryContainer = GraphiteWarmWhite,
    tertiary = SuccessDark,
    onTertiary = OnSuccessDark,
    tertiaryContainer = SuccessContainerDark,
    onTertiaryContainer = OnSuccessContainerDark,
    background = Graphite,
    onBackground = GraphiteWarmWhite,
    surface = GraphiteSurfaceBase,
    onSurface = GraphiteWarmWhite,
    surfaceVariant = GraphiteSurface,
    onSurfaceVariant = GraphiteMuted,
    surfaceTint = GraphiteWarmWhite,
    inverseSurface = GraphiteWarmWhite,
    inverseOnSurface = Graphite,
    error = ErrorDark,
    onError = OnErrorDark,
    errorContainer = OnErrorDark,
    onErrorContainer = ErrorDark,
    outline = GraphiteOutlineStrong,
    outlineVariant = GraphiteOutline,
    scrim = GraphiteScrim,
    surfaceBright = GraphiteSurfaceHighest,
    surfaceDim = Graphite,
    surfaceContainer = GraphiteSurface,
    surfaceContainerHigh = GraphiteSurfaceHigh,
    surfaceContainerHighest = GraphiteSurfaceHighest,
    surfaceContainerLow = GraphiteSurfaceLow,
    surfaceContainerLowest = Graphite
)

val LocalAppAppearance = staticCompositionLocalOf { AppAppearance.INK }
internal val LocalAppearancePlaceholder = compositionLocalOf { InkOutlineStrong }
internal val LocalLyricSelectionBackground = compositionLocalOf { lyricSelectionBackground(AppAppearance.INK) }

internal fun lyricSelectionBackground(appearance: AppAppearance): Color = when (appearance) {
    AppAppearance.INK -> InkSurfaceHighest.copy(alpha = 0.45f).compositeOver(PaperWhite)
    AppAppearance.PAPER -> PaperSelection.copy(alpha = 0.38f).compositeOver(PaperIvory)
    AppAppearance.GRAPHITE -> GraphiteSelection
}

val RhymeShapes = Shapes(
    small = RoundedCornerShape(DesignTokens.Radius.sm),
    medium = RoundedCornerShape(DesignTokens.Radius.md),
    large = RoundedCornerShape(DesignTokens.Radius.lg)
)

internal fun colorSchemeFor(appearance: AppAppearance): ColorScheme = when (appearance) {
    AppAppearance.INK -> InkColorScheme
    AppAppearance.PAPER -> PaperColorScheme
    AppAppearance.GRAPHITE -> GraphiteColorScheme
}

internal fun lightAppearanceBlend(paperFraction: Float): ColorScheme {
    val ink = InkColorScheme
    val paper = PaperColorScheme
    if (paperFraction <= 0f) return ink
    if (paperFraction >= 1f) return paper
    return ink.copy(
        primary = lerp(ink.primary, paper.primary, paperFraction),
        onPrimary = lerp(ink.onPrimary, paper.onPrimary, paperFraction),
        primaryContainer = lerp(ink.primaryContainer, paper.primaryContainer, paperFraction),
        onPrimaryContainer = lerp(ink.onPrimaryContainer, paper.onPrimaryContainer, paperFraction),
        secondary = lerp(ink.secondary, paper.secondary, paperFraction),
        onSecondary = lerp(ink.onSecondary, paper.onSecondary, paperFraction),
        secondaryContainer = lerp(ink.secondaryContainer, paper.secondaryContainer, paperFraction),
        onSecondaryContainer = lerp(ink.onSecondaryContainer, paper.onSecondaryContainer, paperFraction),
        background = lerp(ink.background, paper.background, paperFraction),
        onBackground = lerp(ink.onBackground, paper.onBackground, paperFraction),
        surface = lerp(ink.surface, paper.surface, paperFraction),
        onSurface = lerp(ink.onSurface, paper.onSurface, paperFraction),
        surfaceVariant = lerp(ink.surfaceVariant, paper.surfaceVariant, paperFraction),
        onSurfaceVariant = lerp(ink.onSurfaceVariant, paper.onSurfaceVariant, paperFraction),
        surfaceTint = lerp(ink.surfaceTint, paper.surfaceTint, paperFraction),
        inverseSurface = lerp(ink.inverseSurface, paper.inverseSurface, paperFraction),
        inverseOnSurface = lerp(ink.inverseOnSurface, paper.inverseOnSurface, paperFraction),
        outline = lerp(ink.outline, paper.outline, paperFraction),
        outlineVariant = lerp(ink.outlineVariant, paper.outlineVariant, paperFraction),
        scrim = lerp(ink.scrim, paper.scrim, paperFraction),
        surfaceBright = lerp(ink.surfaceBright, paper.surfaceBright, paperFraction),
        surfaceDim = lerp(ink.surfaceDim, paper.surfaceDim, paperFraction),
        surfaceContainer = lerp(ink.surfaceContainer, paper.surfaceContainer, paperFraction),
        surfaceContainerHigh = lerp(ink.surfaceContainerHigh, paper.surfaceContainerHigh, paperFraction),
        surfaceContainerHighest = lerp(ink.surfaceContainerHighest, paper.surfaceContainerHighest, paperFraction),
        surfaceContainerLow = lerp(ink.surfaceContainerLow, paper.surfaceContainerLow, paperFraction),
        surfaceContainerLowest = lerp(ink.surfaceContainerLowest, paper.surfaceContainerLowest, paperFraction)
    )
}

@Composable
private fun animatedPaperFraction(appearance: AppAppearance): Float? {
    // Graphite changes ink and canvas polarity together. Mixing opposite palettes makes both converge.
    if (appearance.isDark || !LocalAnimationsEnabled.current || LocalHighTextContrastEnabled.current) {
        return null
    }
    val paperFraction by animateFloatAsState(
        targetValue = if (appearance == AppAppearance.PAPER) 1f else 0f,
        animationSpec = tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing),
        label = "paperTone"
    )
    return paperFraction
}

internal fun placeholderColorFor(
    appearance: AppAppearance,
    paperFraction: Float? = null
): Color {
    if (appearance.isDark) return GraphitePlaceholder
    val fraction = paperFraction ?: if (appearance == AppAppearance.PAPER) 1f else 0f
    return when {
        fraction <= 0f -> InkOutlineStrong
        fraction >= 1f -> PaperMuted
        else -> lerp(InkOutlineStrong, PaperMuted, fraction)
    }
}

internal fun subtleColorFor(appearance: AppAppearance) = when (appearance) {
    AppAppearance.INK -> InkSubtle
    AppAppearance.PAPER -> PaperSubtle
    AppAppearance.GRAPHITE -> GraphiteSubtle
}

internal fun outlineStrongColorFor(appearance: AppAppearance) = when (appearance) {
    AppAppearance.INK -> InkOutlineStrong
    AppAppearance.PAPER -> PaperOutlineStrong
    AppAppearance.GRAPHITE -> GraphiteOutlineStrong
}

@Composable
fun RhymeAITheme(
    appearance: AppAppearance = AppAppearance.INK,
    content: @Composable () -> Unit
) {
    ProvideAccessibleAnimations {
        val paperFraction = animatedPaperFraction(appearance)
        CompositionLocalProvider(
            LocalAppAppearance provides appearance,
            LocalAppearancePlaceholder provides placeholderColorFor(appearance, paperFraction),
            LocalLyricSelectionBackground provides (
                paperFraction?.let {
                    lerp(lyricSelectionBackground(AppAppearance.INK), lyricSelectionBackground(AppAppearance.PAPER), it)
                } ?: lyricSelectionBackground(appearance)
            )
        ) {
            MaterialTheme(
                colorScheme = paperFraction?.let(::lightAppearanceBlend) ?: colorSchemeFor(appearance),
                typography = RhymeTypography,
                shapes = RhymeShapes
            ) {
                CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface, content = content)
            }
        }
    }
}
