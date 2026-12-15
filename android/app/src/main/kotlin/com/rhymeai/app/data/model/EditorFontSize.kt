package com.rhymeai.app.data.model

/**
 * The lyric editor's text size in sp, persisted across launches. Same range, default and
 * step as the Mac's `MacEditorFontScale` (Bigger Text / Smaller Text / Actual Size).
 */
object EditorFontSize {
    const val DEFAULT_SP = 16f
    const val MIN_SP = 12f
    const val MAX_SP = 32f
    const val STEP_SP = 2f

    /** A stored or requested size inside the range; a missing or non-finite one is the default. */
    fun clamped(size: Float?): Float =
        if (size == null || !size.isFinite()) DEFAULT_SP else size.coerceIn(MIN_SP, MAX_SP)

    fun bigger(size: Float): Float = clamped(clamped(size) + STEP_SP)
    fun smaller(size: Float): Float = clamped(clamped(size) - STEP_SP)

    fun canGrow(size: Float): Boolean = clamped(size) < MAX_SP
    fun canShrink(size: Float): Boolean = clamped(size) > MIN_SP
    fun isDefault(size: Float): Boolean = clamped(size) == DEFAULT_SP
}
