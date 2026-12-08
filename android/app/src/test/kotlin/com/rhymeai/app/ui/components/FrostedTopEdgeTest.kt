package com.rhymeai.app.ui.components

import android.os.Build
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
}
