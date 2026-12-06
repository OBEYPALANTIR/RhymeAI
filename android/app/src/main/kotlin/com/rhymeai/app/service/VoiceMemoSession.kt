package com.rhymeai.app.service

import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.dropWhile

/** Presentation and navigation for a song memo that keeps recording outside its editor. */
internal object VoiceMemoSession {
    const val UNTITLED_SONG = "Untitled Song"

    /** What the indicators call a song: its title, or "Untitled Song" when it has none. */
    fun songTitle(title: String?): String = title?.trim().orEmpty().ifEmpty { UNTITLED_SONG }

    /** The song that owns the microphone when a different editor is open. */
    fun otherSong(recordingProjectId: String?, shownProjectId: String?): String? =
        recordingProjectId?.takeIf { it != shownProjectId }

    fun isRecordingHere(isRecording: Boolean, otherSongTitle: String?): Boolean =
        isRecording && otherSongTitle == null

    data class Notification(val projectId: String, val title: String, val startedAtMs: Long)

    fun notifications(current: () -> Notification?) =
        snapshotFlow(current).dropWhile { it == null }

    /** A stale notification is inert. Use normal song loading so switching away saves the current draft. */
    fun openEditor(
        recordingProjectId: String?,
        shownProjectId: String?,
        needsReload: Boolean,
        dismissOverlays: () -> Unit,
        loadProject: (String, () -> Unit) -> Unit,
        onReady: () -> Unit
    ) {
        val id = recordingProjectId ?: return
        dismissOverlays()
        if (id != shownProjectId || needsReload) loadProject(id, onReady) else onReady()
    }
}
