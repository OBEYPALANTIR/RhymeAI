package com.rhymeai.app.ui.theme

import android.provider.Settings
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.SpringSpec
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext

object RhymeMotion {
    private const val FastDampingRatio = 0.9f
    private const val FastStiffness = 800f
    private const val DefaultDampingRatio = 0.85f
    private const val DefaultStiffness = 380f
    private const val SlowDampingRatio = 0.85f
    private const val SlowStiffness = 200f

    fun <T> springFast(visibilityThreshold: T? = null): SpringSpec<T> = spring(
        dampingRatio = FastDampingRatio,
        stiffness = FastStiffness,
        visibilityThreshold = visibilityThreshold
    )

    fun <T> springDefault(visibilityThreshold: T? = null): SpringSpec<T> = spring(
        dampingRatio = DefaultDampingRatio,
        stiffness = DefaultStiffness,
        visibilityThreshold = visibilityThreshold
    )

    fun <T> springSlow(visibilityThreshold: T? = null): SpringSpec<T> = spring(
        dampingRatio = SlowDampingRatio,
        stiffness = SlowStiffness,
        visibilityThreshold = visibilityThreshold
    )

    fun <T> snapSpec(): FiniteAnimationSpec<T> = snap()

    fun <T> fastSpec(
        reduceMotion: Boolean,
        visibilityThreshold: T? = null
    ): FiniteAnimationSpec<T> = if (reduceMotion) {
        snapSpec()
    } else {
        springFast(visibilityThreshold)
    }

    fun <T> defaultSpec(
        reduceMotion: Boolean,
        visibilityThreshold: T? = null
    ): FiniteAnimationSpec<T> = if (reduceMotion) {
        snapSpec()
    } else {
        springDefault(visibilityThreshold)
    }

    fun <T> slowSpec(
        reduceMotion: Boolean,
        visibilityThreshold: T? = null
    ): FiniteAnimationSpec<T> = if (reduceMotion) {
        snapSpec()
    } else {
        springSlow(visibilityThreshold)
    }
}

@Composable
fun rememberReduceMotionEnabled(): Boolean {
    val contentResolver = LocalContext.current.contentResolver
    return try {
        Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE) == 0f
    } catch (_: Exception) {
        false
    }
}
