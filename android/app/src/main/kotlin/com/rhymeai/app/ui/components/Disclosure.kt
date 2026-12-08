package com.rhymeai.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled

private val motion = DesignTokens.Motion

@Composable
internal fun DisclosureChevron(expanded: Boolean, description: String?, tint: Color) {
    val rotation by animateFloatAsState(
        targetValue = if (expanded) 180f else 0f,
        animationSpec = if (LocalAnimationsEnabled.current) {
            tween(
                if (expanded) motion.settleMillis else motion.dismissMillis,
                easing = if (expanded) motion.standardEasing else motion.exitEasing
            )
        } else {
            snap()
        },
        label = "disclosureChevron"
    )
    Icon(
        Icons.Default.KeyboardArrowDown,
        contentDescription = description,
        tint = tint,
        modifier = Modifier.graphicsLayer { rotationZ = rotation }
    )
}

@Composable
internal fun DisclosureContent(expanded: Boolean, content: @Composable () -> Unit) {
    val animationsEnabled = LocalAnimationsEnabled.current
    AnimatedVisibility(
        visible = expanded,
        enter = if (animationsEnabled) {
            expandVertically(tween(motion.settleMillis, easing = motion.standardEasing), expandFrom = Alignment.Top) +
                fadeIn(tween(motion.standardMillis, easing = motion.standardEasing))
        } else {
            EnterTransition.None
        },
        exit = if (animationsEnabled) {
            shrinkVertically(tween(motion.dismissMillis, easing = motion.exitEasing), shrinkTowards = Alignment.Top) +
                fadeOut(tween(motion.dismissMillis, easing = motion.exitEasing))
        } else {
            ExitTransition.None
        }
    ) {
        content()
    }
}
