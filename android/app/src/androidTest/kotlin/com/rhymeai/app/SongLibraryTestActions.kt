package com.rhymeai.app

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick

internal fun ComposeTestRule.chooseLibraryAction(action: String) {
    onNodeWithContentDescription("New").performClick()
    onNodeWithContentDescription(action).performClick()
}

internal fun ComposeTestRule.openNewSongFromLibrary() {
    chooseLibraryAction("New Song")
    waitUntil(10_000) { onAllNodesWithTag("lyricsEditor").fetchSemanticsNodes().isNotEmpty() }
}

internal fun ComposeTestRule.openLibraryTrash() {
    onNodeWithContentDescription("Recordings and Trash").performClick()
    onNode(hasText("Trash") or hasText("Trash (", substring = true)).performClick()
}
