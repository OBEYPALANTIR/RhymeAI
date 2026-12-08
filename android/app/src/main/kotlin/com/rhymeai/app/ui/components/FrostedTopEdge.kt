package com.rhymeai.app.ui.components

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.LocalReducedTransparencyEnabled

internal enum class FrostedEdgeMode {
    TRUE_BLUR,
    TRANSLUCENT_FADE,
    SOLID_OPAQUE
}

internal fun resolveFrostedEdgeMode(
    sdkInt: Int,
    highContrast: Boolean,
    reducedTransparency: Boolean
): FrostedEdgeMode = when {
    highContrast || reducedTransparency -> FrostedEdgeMode.SOLID_OPAQUE
    sdkInt >= Build.VERSION_CODES.S -> FrostedEdgeMode.TRUE_BLUR
    else -> FrostedEdgeMode.TRANSLUCENT_FADE
}

internal enum class FrostedBarEdge { TOP, BOTTOM }

/**
 * Y offset that lines a full-height backdrop recording up with a bar pinned to the container's
 * bottom edge; never positive, so a bar taller than its container keeps the recording at the top.
 */
internal fun computeBottomBackdropOffsetY(containerHeightPx: Float, barHeightPx: Float): Float =
    (barHeightPx - containerHeightPx).coerceAtMost(0f)

/**
 * Pins [topBar] over [content] with a frosted blur on API 31+, a translucent fade below API 31,
 * or a solid opaque surface when high text contrast or reduced transparency is enabled.
 *
 * [content] receives the measured height of [topBar] as `topContentPadding` so initial scroll
 * content starts cleanly below the header while still scrolling underneath it.
 */
@Composable
internal fun FrostedTopBarContainer(
    modifier: Modifier = Modifier,
    topBar: @Composable () -> Unit,
    content: @Composable (topContentPadding: Dp) -> Unit
) {
    FrostedEdgeContainer(modifier = modifier, topBar = topBar, bottomBar = null) { topPadding, _ ->
        content(topPadding)
    }
}

/**
 * Pins an optional [topBar] and [bottomBar] over [content], both frosted the same way as
 * [FrostedTopBarContainer]. [content] receives each bar's measured height (0.dp when absent) so it
 * can pad its scroll content clear of both bars while still scrolling underneath them.
 */
@Composable
internal fun FrostedEdgeContainer(
    modifier: Modifier = Modifier,
    topBar: (@Composable () -> Unit)? = null,
    bottomBar: (@Composable () -> Unit)? = null,
    content: @Composable (topContentPadding: Dp, bottomContentPadding: Dp) -> Unit
) {
    val density = LocalDensity.current
    val mode = resolveFrostedEdgeMode(
        sdkInt = Build.VERSION.SDK_INT,
        highContrast = LocalHighTextContrastEnabled.current,
        reducedTransparency = LocalReducedTransparencyEnabled.current
    )

    var topBarHeightPx by remember { mutableIntStateOf(0) }
    var bottomBarHeightPx by remember { mutableIntStateOf(0) }
    val topBarHeightDp = if (topBar != null) with(density) { topBarHeightPx.toDp() } else 0.dp
    val bottomBarHeightDp = if (bottomBar != null) with(density) { bottomBarHeightPx.toDp() } else 0.dp
    val backdropLayer = rememberGraphicsLayer()
    val recordBackdrop = mode == FrostedEdgeMode.TRUE_BLUR && (topBar != null || bottomBar != null)

    Box(modifier = modifier) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .then(
                    if (recordBackdrop) {
                        Modifier.drawWithContent {
                            backdropLayer.record {
                                this@drawWithContent.drawContent()
                            }
                            drawLayer(backdropLayer)
                        }
                    } else {
                        Modifier
                    }
                )
        ) {
            content(topBarHeightDp, bottomBarHeightDp)
        }

        if (topBar != null) {
            FrostedBarChrome(
                edge = FrostedBarEdge.TOP,
                mode = mode,
                backdropLayer = backdropLayer,
                onBarHeightChanged = { topBarHeightPx = it },
                modifier = Modifier.align(Alignment.TopCenter),
                barContent = topBar
            )
        }
        if (bottomBar != null) {
            FrostedBarChrome(
                edge = FrostedBarEdge.BOTTOM,
                mode = mode,
                backdropLayer = backdropLayer,
                onBarHeightChanged = { bottomBarHeightPx = it },
                modifier = Modifier.align(Alignment.BottomCenter),
                barContent = bottomBar
            )
        }
    }
}

/** One frosted bar; the top and bottom bars share it so they render identically. */
@Composable
internal fun FrostedBarChrome(
    edge: FrostedBarEdge,
    mode: FrostedEdgeMode,
    backdropLayer: GraphicsLayer,
    onBarHeightChanged: (Int) -> Unit,
    modifier: Modifier = Modifier,
    barContent: @Composable () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val featherColors = if (edge == FrostedBarEdge.TOP) {
        listOf(colorScheme.background.copy(alpha = 0.88f), Color.Transparent)
    } else {
        listOf(Color.Transparent, colorScheme.background.copy(alpha = 0.88f))
    }
    val feather: @Composable () -> Unit = {
        if (mode == FrostedEdgeMode.TRANSLUCENT_FADE) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(12.dp)
                    .background(Brush.verticalGradient(colors = featherColors))
            )
        }
    }

    Column(modifier = modifier.fillMaxWidth()) {
        if (edge == FrostedBarEdge.BOTTOM) feather()

        // Not clipped: content such as the Assistant's ink burst may draw past the bar onto the panel.
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .onSizeChanged { onBarHeightChanged(it.height) }
        ) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    // Consume stray taps on empty bar space so scrolled rows beneath cannot be tapped through it.
                    .pointerInput(Unit) {
                        awaitPointerEventScope {
                            while (true) {
                                awaitPointerEvent().changes.forEach { it.consume() }
                            }
                        }
                    }
            ) {
                when (mode) {
                    FrostedEdgeMode.TRUE_BLUR -> {
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .clipToBounds()
                                .blur(16.dp, BlurredEdgeTreatment.Rectangle)
                                .drawBehind {
                                    // An opaque base under the blurred copy: without it the sharp
                                    // content drawn beneath the bar shows through wherever the
                                    // blurred copy is see-through (light text on a clear background).
                                    drawRect(colorScheme.background)
                                    when (edge) {
                                        FrostedBarEdge.TOP -> clipRect { drawLayer(backdropLayer) }
                                        FrostedBarEdge.BOTTOM -> if (backdropLayer.size.height > 0) {
                                            val offsetY = computeBottomBackdropOffsetY(
                                                backdropLayer.size.height.toFloat(),
                                                size.height
                                            )
                                            // Clipped so the blur never samples the recording above the bar.
                                            clipRect { translate(top = offsetY) { drawLayer(backdropLayer) } }
                                        }
                                    }
                                }
                        )
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .background(
                                    colorScheme.background.copy(
                                        alpha = if (appearance.isDark) 0.72f else 0.68f
                                    )
                                )
                        )
                    }
                    FrostedEdgeMode.TRANSLUCENT_FADE -> {
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .background(colorScheme.background.copy(alpha = 0.88f))
                        )
                    }
                    FrostedEdgeMode.SOLID_OPAQUE -> {
                        Box(
                            modifier = Modifier
                                .matchParentSize()
                                .background(colorScheme.background)
                        )
                    }
                }
            }

            barContent()

            val hairlineHeight = if (mode == FrostedEdgeMode.SOLID_OPAQUE) 1.dp else 0.5.dp
            val hairlineColor = if (mode == FrostedEdgeMode.SOLID_OPAQUE) {
                colorScheme.outline
            } else {
                colorScheme.outlineVariant.copy(alpha = 0.25f)
            }
            Box(
                modifier = Modifier
                    .align(if (edge == FrostedBarEdge.TOP) Alignment.BottomCenter else Alignment.TopCenter)
                    .fillMaxWidth()
                    .height(hairlineHeight)
                    .background(hairlineColor)
            )
        }

        if (edge == FrostedBarEdge.TOP) feather()
    }
}
