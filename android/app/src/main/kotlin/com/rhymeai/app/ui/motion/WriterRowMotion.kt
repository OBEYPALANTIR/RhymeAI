package com.rhymeai.app.ui.motion

import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.tween
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.IntOffset
import com.rhymeai.app.ui.theme.DesignTokens

internal fun Modifier.writerRowMotion(scope: LazyItemScope, enabled: Boolean): Modifier = if (enabled) {
    with(scope) {
        animateItem(
            fadeInSpec = null,
            fadeOutSpec = tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing),
            placementSpec = DesignTokens.Motion.standardSpring(IntOffset.VisibilityThreshold)
        )
    }
} else {
    this
}
