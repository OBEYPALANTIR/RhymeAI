package com.rhymeai.app.data.model

/** The first-run tutorial's pages, in order. iOS and Mac's `TutorialPage` carries the same words. */
enum class TutorialPage(val title: String, val body: String, val primaryAction: String) {
    WELCOME(
        "Welcome to Writers Block",
        "A space for your next song. Take a quick look around, or skip straight to writing.",
        "Show me around"
    ),
    START_SONG(
        "Start a song",
        "Tap the feather to start a new song, import one, or pick a template.",
        "Next"
    ),
    ONE_LINERS(
        "Catch a line before it goes",
        "Say it or type it in One Liners. Send it to a song when you’re ready.",
        "Next"
    ),
    UNBLOCK(
        "Stuck? UnBlock it",
        "UnBlock suggests your next line. With an on-device model, your lyrics stay on this device.",
        "Next"
    ),
    BACKUP(
        "Keep your songs safe",
        "Turn on Backup in Settings to save your songs and recordings to your Google Drive.",
        "Start writing"
    );

    val next: TutorialPage? get() = entries.getOrNull(ordinal + 1)
    val previous: TutorialPage? get() = entries.getOrNull(ordinal - 1)
}

/** Whether this launch opens on the tutorial. */
object FirstRunTutorial {
    enum class Decision {
        SHOW,

        /** Someone who already has work here is not new: never offer it by itself. */
        MARK_SEEN,

        /** Something else has the screen, or the library cannot be read; ask again next launch. */
        LEAVE
    }

    /** [libraryCount] is every song and One Liner, Trash included; null when it cannot be read. */
    fun decide(seen: Boolean, libraryCount: Int?, busy: Boolean): Decision = when {
        seen || libraryCount == null -> Decision.LEAVE
        libraryCount > 0 -> Decision.MARK_SEEN
        busy -> Decision.LEAVE
        else -> Decision.SHOW
    }
}
