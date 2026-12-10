package com.rhymeai.app.ui.components

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.theme.DesignTokens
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
 * Translation applied to the recorded backdrop layer so the content behind a floating chrome pill
 * positioned at ([pillLeftPx], [pillTopPx]) aligns with the pill's local origin (0, 0).
 */
internal fun computeFloatingBackdropOffset(
    pillLeftPx: Float,
    pillTopPx: Float
): Offset = Offset(
    x = if (pillLeftPx == 0f) 0f else -pillLeftPx,
    y = if (pillTopPx == 0f) 0f else -pillTopPx
)

internal fun frostedVeilAlpha(isDark: Boolean): Float = if (isDark) 0.72f else 0.68f

internal fun frostedPillBorderWidth(mode: FrostedEdgeMode): Dp =
    if (mode == FrostedEdgeMode.SOLID_OPAQUE) 1.dp else 0.5.dp

/**
 * Resolves the rendering mode for a floating frosted pill. Falls back from [FrostedEdgeMode.TRUE_BLUR]
 * to [FrostedEdgeMode.TRANSLUCENT_FADE] when no recorded backdrop layer is available in scope.
 */
internal fun resolveFrostedPillMode(
    backdropMode: FrostedEdgeMode?,
    hasBackdropLayer: Boolean,
    sdkInt: Int,
    highContrast: Boolean,
    reducedTransparency: Boolean
): FrostedEdgeMode {
    val resolved = backdropMode ?: resolveFrostedEdgeMode(
        sdkInt = sdkInt,
        highContrast = highContrast,
        reducedTransparency = reducedTransparency
    )
    return if (resolved == FrostedEdgeMode.TRUE_BLUR && !hasBackdropLayer) {
        FrostedEdgeMode.TRANSLUCENT_FADE
    } else {
        resolved
    }
}

internal class FrostedBackdropState(
    val mode: FrostedEdgeMode,
    val backdropLayer: GraphicsLayer,
    val backdropCoordinates: () -> LayoutCoordinates?
)

internal val LocalFrostedBackdrop = staticCompositionLocalOf<FrostedBackdropState?> { null }

/**
 * Pins [topBar] over [content] with a frosted blur on API 31+, a translucent fade below API 31,
 * or a solid opaque surface when high text contrast or reduced transparency is enabled.
 *
 * [content] receives the measured height of [topBar] as `topContentPadding` so initial scroll
 * content starts cleanly below the header while still scrolling underneath it.
 * Optional [overlay] content renders as a sibling above [content] with access to the recorded
 * backdrop layer via [LocalFrostedBackdrop] (for example, [FrostedChromePillSurface]).
 */
@Composable
internal fun FrostedTopBarContainer(
    modifier: Modifier = Modifier,
    topBar: @Composable () -> Unit,
    overlay: (@Composable BoxScope.() -> Unit)? = null,
    content: @Composable (topContentPadding: Dp) -> Unit
) {
    FrostedEdgeContainer(
        modifier = modifier,
        topBar = topBar,
        bottomBar = null,
        overlay = overlay
    ) { topPadding, _ ->
        content(topPadding)
    }
}

/**
 * Pins an optional [topBar] and [bottomBar] over [content], both frosted the same way as
 * [FrostedTopBarContainer]. [content] receives each bar's measured height (0.dp when absent) so it
 * can pad its scroll content clear of both bars while still scrolling underneath them.
 * Optional [overlay] content renders outside the recorded backdrop layer so floating chrome pills
 * can sample and blur [content] without recursive recording.
 */
@Composable
internal fun FrostedEdgeContainer(
    modifier: Modifier = Modifier,
    topBar: (@Composable () -> Unit)? = null,
    bottomBar: (@Composable () -> Unit)? = null,
    overlay: (@Composable BoxScope.() -> Unit)? = null,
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
    var backdropCoords by remember { mutableStateOf<LayoutCoordinates?>(null) }
    val topBarHeightDp = if (topBar != null) with(density) { topBarHeightPx.toDp() } else 0.dp
    val bottomBarHeightDp = if (bottomBar != null) with(density) { bottomBarHeightPx.toDp() } else 0.dp
    val backdropLayer = rememberGraphicsLayer()
    val recordBackdrop = mode == FrostedEdgeMode.TRUE_BLUR &&
        (topBar != null || bottomBar != null || overlay != null)

    Box(modifier = modifier) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .onGloballyPositioned { backdropCoords = it }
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
        if (overlay != null) {
            val backdropState = remember(mode, backdropLayer) {
                FrostedBackdropState(
                    mode = mode,
                    backdropLayer = backdropLayer,
                    backdropCoordinates = { backdropCoords }
                )
            }
            CompositionLocalProvider(LocalFrostedBackdrop provides backdropState) {
                overlay()
            }
        }
    }
}

/**
 * Floating chrome pill surface that samples and blurs the enclosing [FrostedEdgeContainer]'s
 * recorded backdrop layer on API 31+, falls back to a translucent surface below API 31, and uses
 * a solid opaque surface with a 1.dp outline under high text contrast or reduced transparency.
 */
@Composable
internal fun FrostedChromePillSurface(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(DesignTokens.Radius.pill),
    contentAlignment: Alignment = Alignment.TopStart,
    content: @Composable BoxScope.() -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val backdropState = LocalFrostedBackdrop.current
    val mode = resolveFrostedPillMode(
        backdropMode = backdropState?.mode,
        hasBackdropLayer = backdropState != null,
        sdkInt = Build.VERSION.SDK_INT,
        highContrast = LocalHighTextContrastEnabled.current,
        reducedTransparency = LocalReducedTransparencyEnabled.current
    )
    var pillCoords by remember { mutableStateOf<LayoutCoordinates?>(null) }

    Box(
        modifier = modifier,
        contentAlignment = contentAlignment
    ) {
        Box(
            modifier = Modifier
                .matchParentSize()
                .onGloballyPositioned { pillCoords = it }
        ) {
            when (mode) {
                FrostedEdgeMode.TRUE_BLUR -> {
                    val layer = backdropState!!.backdropLayer
                    Box(
                        modifier = Modifier
                            .matchParentSize()
                            .clipToBounds()
                            .blur(16.dp, BlurredEdgeTreatment.Rectangle)
                            .drawBehind {
                                drawRect(colorScheme.background)
                                val containerCoords = backdropState.backdropCoordinates()
                                val localCoords = pillCoords
                                if (
                                    containerCoords != null &&
                                    localCoords != null &&
                                    containerCoords.isAttached &&
                                    localCoords.isAttached &&
                                    layer.size.width > 0 &&
                                    layer.size.height > 0
                                ) {
                                    val positionInContainer = containerCoords.localPositionOf(localCoords, Offset.Zero)
                                    val offset = computeFloatingBackdropOffset(
                                        pillLeftPx = positionInContainer.x,
                                        pillTopPx = positionInContainer.y
                                    )
                                    clipRect {
                                        translate(left = offset.x, top = offset.y) {
                                            drawLayer(layer)
                                        }
                                    }
                                }
                            }
                    )
                    Box(
                        modifier = Modifier
                            .matchParentSize()
                            .background(
                                colorScheme.background.copy(
                                    alpha = frostedVeilAlpha(appearance.isDark)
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
                            .background(colorScheme.surfaceContainerHigh)
                    )
                }
            }
        }

        content()

        val borderWidth = frostedPillBorderWidth(mode)
        val borderColor = if (mode == FrostedEdgeMode.SOLID_OPAQUE) {
            colorScheme.outline
        } else {
            colorScheme.outlineVariant
        }
        Box(
            modifier = Modifier
                .matchParentSize()
                .border(borderWidth, borderColor, shape)
        )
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
                                        alpha = frostedVeilAlpha(appearance.isDark)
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
