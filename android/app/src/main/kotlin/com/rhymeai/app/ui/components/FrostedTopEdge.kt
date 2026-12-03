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
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val density = LocalDensity.current
    val mode = resolveFrostedEdgeMode(
        sdkInt = Build.VERSION.SDK_INT,
        highContrast = LocalHighTextContrastEnabled.current,
        reducedTransparency = LocalReducedTransparencyEnabled.current
    )

    var topBarHeightPx by remember { mutableIntStateOf(0) }
    val topBarHeightDp = with(density) { topBarHeightPx.toDp() }
    val backdropLayer = rememberGraphicsLayer()

    Box(modifier = modifier) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .then(
                    if (mode == FrostedEdgeMode.TRUE_BLUR) {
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
            content(topBarHeightDp)
        }

        Column(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .onSizeChanged { topBarHeightPx = it.height }
            ) {
                Box(
                    modifier = Modifier
                        .matchParentSize()
                        // Consume stray taps on empty header space so scrolled rows beneath cannot be tapped through it.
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
                                        // content drawn beneath the header shows through wherever the
                                        // blurred copy is see-through (light text on a clear background).
                                        drawRect(colorScheme.background)
                                        drawLayer(backdropLayer)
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

                topBar()

                val hairlineHeight = if (mode == FrostedEdgeMode.SOLID_OPAQUE) 1.dp else 0.5.dp
                val hairlineColor = if (mode == FrostedEdgeMode.SOLID_OPAQUE) {
                    colorScheme.outlineVariant
                } else {
                    colorScheme.outlineVariant.copy(alpha = 0.25f)
                }
                Box(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .height(hairlineHeight)
                        .background(hairlineColor)
                )
            }

            if (mode == FrostedEdgeMode.TRANSLUCENT_FADE) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(12.dp)
                        .background(
                            Brush.verticalGradient(
                                colors = listOf(
                                    colorScheme.background.copy(alpha = 0.88f),
                                    Color.Transparent
                                )
                            )
                        )
                )
            }
        }
    }
}
