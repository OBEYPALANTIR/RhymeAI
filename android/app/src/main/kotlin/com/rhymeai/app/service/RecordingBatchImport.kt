package com.rhymeai.app.service

import kotlinx.coroutines.CancellationException

/**
 * Imports several picked audio files into one song, as the Mac's multi-file pick does
 * (`MacWorkspaceModel.importRecordings`): each file is imported in turn, a failure does not stop
 * the rest, and the ones that imported stay imported.
 */
internal object RecordingBatchImport {
    const val SINGLE_FAILURE_MESSAGE = "Could not import recording. Choose a playable M4A, MP3, WAV, or AAC file up to 100 MB."

    data class Outcome(val imported: Int, val failedNames: List<String>)

    suspend fun <T> importAll(items: List<T>, nameOf: (T) -> String, import: suspend (T) -> Unit): Outcome {
        var imported = 0
        val failed = mutableListOf<String>()
        for (item in items) {
            try {
                import(item)
                imported++
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                failed += nameOf(item)
            }
        }
        return Outcome(imported, failed)
    }

    /**
     * What the writer is told, or null when everything imported. One picked file keeps the format
     * guidance; several name each file that did not import.
     */
    fun failureMessage(picked: Int, outcome: Outcome): String? = when {
        outcome.failedNames.isEmpty() -> null
        picked == 1 -> SINGLE_FAILURE_MESSAGE
        else -> "Could not import:\n" + outcome.failedNames.joinToString("\n")
    }
}
