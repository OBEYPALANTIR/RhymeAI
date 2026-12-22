package com.rhymeai.app.ui.motion

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled

@Composable
internal fun rememberPressScale(interactionSource: MutableInteractionSource): State<Float> {
    val pressed by interactionSource.collectIsPressedAsState()
    val animationsEnabled = LocalAnimationsEnabled.current
    return animateFloatAsState(
        targetValue = if (animationsEnabled && pressed) 0.98f else 1f,
        animationSpec = when {
            !animationsEnabled -> snap()
            pressed -> tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing)
            else -> DesignTokens.Motion.standardSpring()
        },
        label = "writerActionPress"
    )
}
