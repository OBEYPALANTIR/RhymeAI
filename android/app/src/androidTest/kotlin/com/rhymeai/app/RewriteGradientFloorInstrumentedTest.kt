package com.rhymeai.app

import android.os.Build
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.rhymeai.app.ui.motion.RewriteHighlightColors
import com.rhymeai.app.ui.motion.RewriteHighlightState
import com.rhymeai.app.ui.motion.RewriteGradientFloorMath
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Path
import com.rhymeai.app.ui.motion.drawCanvasGradientFloorFallback
import com.rhymeai.app.ui.motion.rewriteLoadingHighlight
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class RewriteGradientFloorInstrumentedTest {

    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun gradientFloorRendersOnDeviceWithoutShaderErrorsAcrossMultiLineSelection() {
        val layoutState = mutableStateOf<TextLayoutResult?>(null)
        val progressState = mutableFloatStateOf(RewriteGradientFloorMath.STABLE_PROGRESS)

        composeRule.setContent {
            Box(
                modifier = Modifier
                    .padding(16.dp)
                    .testTag("gradientFloorHost")
            ) {
                BasicText(
                    text = "midnight highway\nchasing the dawn",
                    onTextLayout = { layoutState.value = it },
                    style = TextStyle(color = Color(0xFF050505), fontSize = 17.sp, lineHeight = 27.sp),
                    modifier = Modifier.rewriteLoadingHighlight(
                        textLayoutResult = layoutState.value,
                        state = RewriteHighlightState(
                            range = TextRange(0, 24),
                            isLoading = true,
                            isError = false
                        ),
                        colors = RewriteHighlightColors(
                            fill = Color(0xFFEDEDE7),
                            stroke = Color(0xFFB5B5AD),
                            isDark = false
                        ),
                        progressState = progressState
                    )
                )
            }
        }

        composeRule.waitForIdle()
        // Advance the loop phase to verify live uniform updates across multiple frames.
        progressState.floatValue = 0.50f
        composeRule.waitForIdle()

        val bitmap = composeRule.onNodeWithTag("gradientFloorHost").captureToImage()
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.readPixels(pixels)
        // Confirm vibrant non-monochrome floor pixels were actually rendered (AGSL on API 33+, Canvas on API 26-32).
        val colorfulPixels = pixels.count { argb ->
            val r = (argb shr 16) and 0xFF
            val g = (argb shr 8) and 0xFF
            val b = argb and 0xFF
            val spread = maxOf(r, g, b) - minOf(r, g, b)
            spread > 35
        }
        assertTrue(
            "Expected Gradient Floor pixels to render on API ${Build.VERSION.SDK_INT}, got $colorfulPixels",
            colorfulPixels > 50
        )
    }

    @Test
    fun canvasFallbackRendersVibrantFloorPixelsOnDevice() {
        composeRule.setContent {
            Canvas(
                modifier = Modifier
                    .size(width = 180.dp, height = 36.dp)
                    .testTag("gradientFloorCanvasFallback")
            ) {
                val rect = Rect(0f, 0f, size.width, size.height)
                val path = Path().apply {
                    addRoundRect(RoundRect(rect, CornerRadius(6.dp.toPx(), 6.dp.toPx())))
                }
                drawCanvasGradientFloorFallback(
                    rect = rect,
                    clipPath = path,
                    frame = RewriteGradientFloorMath.frame(RewriteGradientFloorMath.STABLE_PROGRESS),
                    intensity = RewriteGradientFloorMath.intensity(isDark = false)
                )
            }
        }

        composeRule.waitForIdle()
        val bitmap = composeRule.onNodeWithTag("gradientFloorCanvasFallback").captureToImage()
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.readPixels(pixels)
        val colorfulPixels = pixels.count { argb ->
            val r = (argb shr 16) and 0xFF
            val g = (argb shr 8) and 0xFF
            val b = argb and 0xFF
            (maxOf(r, g, b) - minOf(r, g, b)) > 35
        }
        assertTrue(
            "Expected Canvas fallback Gradient Floor pixels to render, got $colorfulPixels",
            colorfulPixels > 50
        )
    }
}
