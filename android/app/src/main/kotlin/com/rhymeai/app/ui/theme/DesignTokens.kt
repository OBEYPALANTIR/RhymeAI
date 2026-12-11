package com.rhymeai.app.ui.theme

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.SpringSpec
import androidx.compose.animation.core.spring
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object DesignTokens {
    object Phi {
        const val ratio = 1.6180339f
        const val inverse = 0.6180339f
        const val major = ratio
        const val minor = inverse
        const val complement = 1f - inverse
    }

    object Spacing {
        val xs = 4.dp
        val sm = 8.dp
        val md = 12.dp
        val lg = 20.dp
        val xl = 24.dp
        val xxl = 32.dp
        val golden = 52.dp
    }

    object Rhythm {
        val tight = 8.dp
        val related = 13.dp
        val standard = 21.dp
        val section = 34.dp
        val primary = 55.dp
    }

    object Typography {
        // De-facto caption size used across dialogs, sheets, and the editor for
        // secondary/support text — the 13px rung of the φ-rounded 12/13px caption tier.
        val caption = 13.sp
    }

    object Touch {
        val minTarget = 48.dp
    }

    object Indicator {
        val spinnerSm = 14.dp
        val spinnerMd = 16.dp
    }

    object Editor {
        val horizontalPadding = Rhythm.standard
        // Tablets: the title and lyrics column (gutters included) stops here, centred; phones fill the width.
        val maxColumnWidth = 740.dp
        val bottomRest = 300.dp
        val keyboardOffset = 72.dp
        val estimatedCharacterWidth = 8.5.dp
        val lyricMeasureLineHeight = 27.dp
        val lyricFontSize = 17.sp
        val lyricLineHeight = 27.sp
        val titleFontSize = 34.sp
        val titleLineHeight = 42.sp
        val metadataFontSize = 13.sp
        val metadataLineHeight = 16.sp
        val syllableUnderlineGap = 2.dp
        val syllableUnderlineWidth = 3.dp

        // Above this, laying out the coloured lyric on every keystroke costs whole frames, so the
        // colours drop to plain while typing and return after a pause (counter and underlines stay live).
        const val liveColouringMaxWords = 2_000

        /** Milliseconds of no typing before a long song's colours return. */
        const val deferredColouringPauseMillis = 180L
    }

    object EditorChrome {
        val saveStatusStrokeWidth = 2.dp
        val fabSize = 56.dp
        val micCornerRadius = fabSize / 2
        val unBlockExtendedWidth = 144.dp
        val unBlockScribbleWidth = 68.dp
        val unBlockHorizontalPadding = Rhythm.standard
        val recordingIconSize = 24.dp
        val recordingElapsedMinFontSize = 8.sp
        val recordingElapsedFontSize = 14.sp

        /**
         * The live timer sits on a tight capsule behind its digits only, so the rainbow
         * VoiceBeam stays visible around it; 85% surface keeps the digits above 4.5:1
         * over any glow colour. Matches iOS `FloatingMicButton.timerBackingOpacity`.
         */
        const val recordingTimerBackingAlpha = 0.85f
        val recordingTimerBackingVerticalPadding = 2.dp
        val unBlockIconSize = 18.dp
        val unBlockWordmarkGap = 8.dp
    }

    object Sheet {
        val handleArea = 64.dp
        val handleWidth = 52.dp
        val handleHeight = 4.dp
    }

    object Drawer {
        val width = 360.dp
        val expandedWidth = 584.dp

        internal fun panelWidth(windowWidth: Dp): Dp =
            if (windowWidth < width * 2) windowWidth else maxOf(width, windowWidth * Phi.complement)

        // Secondary text on the selected song row: onPrimaryContainer at this alpha clears 5.0:1 on
        // primaryContainer in every appearance (Paper's muted ink there was 4.30:1).
        const val selectedRowSecondaryAlpha = 0.8f
    }

    /** Surface scale: page (flat), raised (tonal slab), floating (hairline + soft ink shadow). */
    object Elevation {
        val hairline = 1.dp
        // Keep the resting border subdued on floating surfaces.
        const val hairlineAlpha = 0.35f
        val floatingShadow = 3.dp
        // Visible shadow strength; Surfaces.kt compensates for the platform's shadow alpha.
        const val floatingShadowAlpha = 0.10f
        val contactShadow = 1.dp
        const val contactShadowAlpha = 0.12f
        val ambientShadow = 12.dp
        const val ambientShadowAlpha = 0.08f
        val rowHighlight = 1.dp
        const val rowHighlightAlpha = 0.6f
        val rowGap = 2.dp
    }

    object Radius {
        val xs = 6.dp
        val sm = 8.dp
        val md = 10.dp
        val lg = 12.dp
        val xl = 14.dp
        val xxl = 16.dp
        val xxxl = 18.dp
        val sheet = 22.dp
        val pill = 28.dp
        val appIcon = 22.dp
        val appIconShell = 30.dp
    }

    object Motion {
        // Shared state springs preserve continuity when an interaction reverses mid-flight.
        const val feedbackMillis = 160
        const val pageFadeMillis = 140
        const val dismissMillis = 160
        const val standardMillis = 260
        const val settleMillis = 420
        const val sheetPresentMillis = 260
        const val drawerPresentMillis = 260

        val standardEasing: Easing = CubicBezierEasing(0.2f, 0f, 0f, 1f)
        val emphasizedEasing: Easing = CubicBezierEasing(0.2f, 0f, 0f, 1f)
        val exitEasing: Easing = CubicBezierEasing(0.4f, 0f, 1f, 1f)

        fun <T> standardSpring(visibilityThreshold: T? = null): SpringSpec<T> = spring(
            dampingRatio = 0.88f,
            stiffness = Spring.StiffnessMediumLow,
            visibilityThreshold = visibilityThreshold
        )

        // Match the iOS recording spring (response 0.40, damping 0.76).
        fun <T> expressiveSpring(visibilityThreshold: T? = null): SpringSpec<T> = spring(
            dampingRatio = 0.76f,
            stiffness = 247f,
            visibilityThreshold = visibilityThreshold
        )

        fun <T> settleSpring(visibilityThreshold: T? = null): SpringSpec<T> = spring(
            dampingRatio = 0.80f,
            stiffness = Spring.StiffnessLow,
            visibilityThreshold = visibilityThreshold
        )


    }
}
