package com.rhymeai.app.service

/**
 * The rules for a song memo that keeps recording while the writer moves around the app (or
 * leaves it): which song the indicators name, and when the recording notification's foreground
 * service starts and stops. Pure, so the JVM tests pin them.
 */
internal object VoiceMemoSession {
    const val UNTITLED_SONG = "Untitled Song"

    /** What the indicators call a song: its title, or "Untitled Song" when it has none. */
    fun songTitle(title: String?): String = title?.trim().orEmpty().ifEmpty { UNTITLED_SONG }

    /**
     * The song the editor's recording pill names: the recording song when the editor shows a
     * different one, else null (the pill shows its level meter). The take is saved to the
     * recording song either way.
     */
    fun otherSong(recordingProjectId: String?, shownProjectId: String?): String? =
        recordingProjectId?.takeIf { it != shownProjectId }

    enum class ForegroundCommand { START, STOP, NONE }

    /**
     * What the foreground service does when the recording song changes from [previous] to
     * [current] (null: nothing records). A take starting puts the notification up; the take
     * ending, by Stop, cancel or teardown, takes it down.
     */
    fun foregroundCommand(previous: String?, current: String?): ForegroundCommand = when {
        current != null && current != previous -> ForegroundCommand.START
        current == null && previous != null -> ForegroundCommand.STOP
        else -> ForegroundCommand.NONE
    }
}
