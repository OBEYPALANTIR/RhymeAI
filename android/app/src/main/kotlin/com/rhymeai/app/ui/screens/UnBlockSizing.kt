package com.rhymeai.app.ui.screens

import androidx.compose.ui.unit.Dp
import com.rhymeai.app.ui.theme.DesignTokens

internal fun unBlockWordmarkWidth(measuredWordmarkWidth: Dp): Dp =
    maxOf(
        DesignTokens.EditorChrome.unBlockScribbleWidth,
        measuredWordmarkWidth + DesignTokens.Spacing.xs
    )

internal fun unBlockButtonWidth(
    measuredWordmarkWidth: Dp,
    maxAvailableWidth: Dp
): Dp {
    val desiredWidth = DesignTokens.EditorChrome.unBlockIconSize +
        DesignTokens.EditorChrome.unBlockWordmarkGap +
        unBlockWordmarkWidth(measuredWordmarkWidth) +
        DesignTokens.EditorChrome.unBlockHorizontalPadding
    return desiredWidth
        .coerceAtLeast(DesignTokens.EditorChrome.unBlockExtendedWidth)
        .coerceAtMost(maxAvailableWidth)
}

/** What the recording pill needs to show [titleWidth] beside the elapsed time and its Stop glyph. */
internal fun recordingPillContentWidth(titleWidth: Dp, elapsedWidth: Dp): Dp =
    DesignTokens.EditorChrome.recordingContentStartPadding +
        titleWidth +
        DesignTokens.EditorChrome.recordingContentGap +
        elapsedWidth +
        DesignTokens.EditorChrome.fabSize

/** The widest the recording pill can be: the screen less its gutters, the gap and the collapsed UnBlock. */
internal fun recordingPillMaxWidth(screenWidth: Dp): Dp =
    screenWidth -
        DesignTokens.EditorChrome.fabSize -
        DesignTokens.Spacing.sm -
        DesignTokens.Rhythm.standard * 2

/**
 * The recording pill's width: never narrower than its resting recording width, and growing to
 * [contentWidth] only as far as [maxAvailableWidth] allows (the title ellipsizes beyond it).
 */
internal fun recordingPillWidth(contentWidth: Dp, maxAvailableWidth: Dp): Dp =
    maxOf(
        DesignTokens.EditorChrome.micRecordingWidth,
        minOf(contentWidth, maxAvailableWidth)
    )
