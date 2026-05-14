package com.rhymeai.app.ui.components.glass

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeStyle
import dev.chrisbanes.haze.HazeTint
import dev.chrisbanes.haze.hazeEffect
import dev.chrisbanes.haze.hazeSource
import dev.chrisbanes.haze.rememberHazeState

val LocalHazeState = compositionLocalOf<HazeState?> { null }

@Composable
fun GlassHazeSource(
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    val hazeState = rememberHazeState()

    CompositionLocalProvider(LocalHazeState provides hazeState) {
        Box(
            modifier = modifier.hazeSource(state = hazeState),
            content = content
        )
    }
}

@Composable
fun GlassSurface(
    modifier: Modifier = Modifier,
    shape: Shape = MaterialTheme.shapes.large,
    tint: Color = Color.Unspecified,
    contentColor: Color = Color.Unspecified,
    enabled: Boolean = true,
    content: @Composable BoxScope.() -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val hazeState = LocalHazeState.current
    val resolvedTint = if (tint.isSpecified) {
        tint
    } else {
        colorScheme.surfaceContainerHighest.copy(alpha = GlassTintAlpha)
    }
    val resolvedContentColor = if (contentColor.isSpecified) {
        contentColor
    } else {
        colorScheme.onSurface
    }
    val fallbackColor = colorScheme.surfaceContainer
    val glassAllowed = enabled && rememberGlassEnabled()
    val edgeHighlight = remember {
        BorderStroke(
            width = 1.dp,
            brush = Brush.verticalGradient(
                colors = listOf(
                    Color.White.copy(alpha = 0.60f),
                    Color.White.copy(alpha = 0.15f)
                )
            )
        )
    }

    val surfaceModifier = if (glassAllowed && hazeState != null) {
        Modifier.hazeEffect(
            state = hazeState,
            style = HazeStyle(
                tint = HazeTint(resolvedTint),
                blurRadius = GlassBlurRadius,
                noiseFactor = GlassNoiseFactor,
                fallbackTint = HazeTint(fallbackColor)
            )
        )
    } else {
        Modifier.background(fallbackColor, shape)
    }

    CompositionLocalProvider(LocalContentColor provides resolvedContentColor) {
        Box(
            modifier = modifier
                .clip(shape)
                .then(surfaceModifier)
                .border(edgeHighlight, shape),
            content = content
        )
    }
}

@Composable
fun rememberGlassEnabled(reduceTransparency: Boolean = false): Boolean {
    if (reduceTransparency || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
        return false
    }

    val context = LocalContext.current
    return remember(context, reduceTransparency) {
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        activityManager?.isLowRamDevice != true
    }
}

private val GlassBlurRadius = 24.dp
private const val GlassTintAlpha = 0.35f
private const val GlassNoiseFactor = 0.08f
