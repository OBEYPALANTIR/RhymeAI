package com.rhymeai.app.ui.components

import android.os.Build
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Test

class FrostedTopEdgeTest {
    @Test
    fun api31AndAboveUsesTrueBlurByDefault() {
        assertEquals(
            FrostedEdgeMode.TRUE_BLUR,
            resolveFrostedEdgeMode(
                sdkInt = Build.VERSION_CODES.S,
                highContrast = false,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.TRUE_BLUR,
            resolveFrostedEdgeMode(
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = false
            )
        )
    }

    @Test
    fun belowApi31UsesTranslucentFadeFallback() {
        assertEquals(
            FrostedEdgeMode.TRANSLUCENT_FADE,
            resolveFrostedEdgeMode(
                sdkInt = Build.VERSION_CODES.R,
                highContrast = false,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.TRANSLUCENT_FADE,
            resolveFrostedEdgeMode(
                sdkInt = Build.VERSION_CODES.O,
                highContrast = false,
                reducedTransparency = false
            )
        )
    }

    @Test
    fun highContrastOrReducedTransparencyForcesSolidOpaqueSurface() {
        assertEquals(
            FrostedEdgeMode.SOLID_OPAQUE,
            resolveFrostedEdgeMode(
                sdkInt = 35,
                highContrast = true,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.SOLID_OPAQUE,
            resolveFrostedEdgeMode(
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = true
            )
        )
        assertEquals(
            FrostedEdgeMode.SOLID_OPAQUE,
            resolveFrostedEdgeMode(
                sdkInt = Build.VERSION_CODES.R,
                highContrast = true,
                reducedTransparency = true
            )
        )
    }

    @Test
    fun bottomBackdropShiftsUpByTheSpaceAboveTheBar() {
        assertEquals(-1800f, computeBottomBackdropOffsetY(containerHeightPx = 2000f, barHeightPx = 200f), 0f)
    }

    @Test
    fun bottomBackdropIsUnshiftedWhenBarFillsContainer() {
        assertEquals(0f, computeBottomBackdropOffsetY(containerHeightPx = 200f, barHeightPx = 200f), 0f)
    }

    @Test
    fun bottomBackdropOffsetClampsToZeroWhenBarIsTallerThanContainer() {
        assertEquals(0f, computeBottomBackdropOffsetY(containerHeightPx = 150f, barHeightPx = 200f), 0f)
    }

    @Test
    fun bottomBackdropWithZeroHeightBarShiftsByWholeContainer() {
        assertEquals(-2000f, computeBottomBackdropOffsetY(containerHeightPx = 2000f, barHeightPx = 0f), 0f)
    }

    @Test
    fun floatingBackdropOffsetNegatesPillPositionInContainer() {
        assertEquals(
            Offset(-240f, -1520f),
            computeFloatingBackdropOffset(pillLeftPx = 240f, pillTopPx = 1520f)
        )
        assertEquals(
            Offset(0f, 0f),
            computeFloatingBackdropOffset(pillLeftPx = 0f, pillTopPx = 0f)
        )
        assertEquals(
            Offset(12.5f, -48.25f),
            computeFloatingBackdropOffset(pillLeftPx = -12.5f, pillTopPx = 48.25f)
        )
    }

    @Test
    fun floatingPillUsesTrueBlurOnlyWhenBackdropLayerIsAvailable() {
        assertEquals(
            FrostedEdgeMode.TRUE_BLUR,
            resolveFrostedPillMode(
                backdropMode = FrostedEdgeMode.TRUE_BLUR,
                hasBackdropLayer = true,
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.TRANSLUCENT_FADE,
            resolveFrostedPillMode(
                backdropMode = null,
                hasBackdropLayer = false,
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.TRANSLUCENT_FADE,
            resolveFrostedPillMode(
                backdropMode = FrostedEdgeMode.TRUE_BLUR,
                hasBackdropLayer = false,
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = false
            )
        )
    }

    @Test
    fun floatingPillRespectsSolidOpaqueAndTranslucentFallbacks() {
        assertEquals(
            FrostedEdgeMode.SOLID_OPAQUE,
            resolveFrostedPillMode(
                backdropMode = null,
                hasBackdropLayer = false,
                sdkInt = 35,
                highContrast = true,
                reducedTransparency = false
            )
        )
        assertEquals(
            FrostedEdgeMode.SOLID_OPAQUE,
            resolveFrostedPillMode(
                backdropMode = FrostedEdgeMode.SOLID_OPAQUE,
                hasBackdropLayer = true,
                sdkInt = 35,
                highContrast = false,
                reducedTransparency = true
            )
        )
        assertEquals(
            FrostedEdgeMode.TRANSLUCENT_FADE,
            resolveFrostedPillMode(
                backdropMode = FrostedEdgeMode.TRANSLUCENT_FADE,
                hasBackdropLayer = true,
                sdkInt = Build.VERSION_CODES.R,
                highContrast = false,
                reducedTransparency = false
            )
        )
    }

    @Test
    fun frostedVeilAlphaMatchesDarkAndLightAppearance() {
        assertEquals(0.72f, frostedVeilAlpha(isDark = true), 0f)
        assertEquals(0.68f, frostedVeilAlpha(isDark = false), 0f)
    }

    @Test
    fun frostedPillBorderWidthMatchesMode() {
        assertEquals(0.5.dp, frostedPillBorderWidth(FrostedEdgeMode.TRUE_BLUR))
        assertEquals(0.5.dp, frostedPillBorderWidth(FrostedEdgeMode.TRANSLUCENT_FADE))
        assertEquals(1.dp, frostedPillBorderWidth(FrostedEdgeMode.SOLID_OPAQUE))
    }
}
