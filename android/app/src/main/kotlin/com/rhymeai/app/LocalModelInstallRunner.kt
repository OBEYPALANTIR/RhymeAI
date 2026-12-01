package com.rhymeai.app

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * Runs the model installs Settings starts (a custom GGUF import, or "Use" on a downloaded
 * Gemma) one at a time in [scope], the view model's scope, so closing Settings never cancels
 * a multi-gigabyte copy or a running integrity check.
 */
internal class LocalModelInstallRunner(private val scope: CoroutineScope) {
    /** True from [start] until its work returns or fails. */
    var busy by mutableStateOf(false)
        private set

    /** The last failure's message, shown in Settings until cleared or another install starts. */
    var error by mutableStateOf<String?>(null)
        private set

    /** Counts installs that selected their model, so an open Settings page can follow them. */
    var completions by mutableStateOf(0)
        private set

    fun clearError() {
        error = null
    }

    /**
     * Starts [work] unless another install is running, and returns whether it started.
     * [work] returns true when it selected its model. A failure's message is what
     * [onFailure] returns for it; null leaves [error] as it was.
     */
    fun start(
        clearsError: Boolean,
        onFailure: (Exception) -> String?,
        work: suspend () -> Boolean
    ): Boolean {
        if (busy) return false
        busy = true
        if (clearsError) error = null
        scope.launch {
            try {
                if (work()) completions++
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                onFailure(failure)?.let { error = it }
            } finally {
                busy = false
            }
        }
        return true
    }
}
