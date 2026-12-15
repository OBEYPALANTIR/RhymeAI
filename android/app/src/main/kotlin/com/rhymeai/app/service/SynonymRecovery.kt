package com.rhymeai.app.service

/** What the Word Inspector offers when a synonym request fails (iOS `SynonymRecoveryAction`). */
enum class SynonymRecoveryAction { RETRY, OPEN_SETTINGS }

internal object SynonymRecovery {
    /** A missing API key or local model is fixed in Settings, so Retry alone would fail the same way. */
    fun actionFor(error: Throwable): SynonymRecoveryAction =
        if (error is AIService.SetupRequiredException) SynonymRecoveryAction.OPEN_SETTINGS else SynonymRecoveryAction.RETRY
}
