package com.rhymeai.app.ui.components

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The Song Notebook's "Keep a line for later" field, as Apple `SongNotebookView` keeps a typed alternate. */
class NotebookDraftTest {
    @Test
    fun aBlankDraftCannotBeKeptAndNeverReachesTheNotebook() {
        assertFalse(NotebookDraft.canKeep(""))
        assertFalse(NotebookDraft.canKeep(" \n\t "))
        val kept = mutableListOf<String>()
        assertEquals("  \n", NotebookDraft.submit("  \n") { kept += it; true })
        assertTrue(kept.isEmpty())
    }

    @Test
    fun aKeptLineIsTrimmedAndClearsTheField() {
        val kept = mutableListOf<String>()
        assertTrue(NotebookDraft.canKeep("  a line for later \n"))
        assertEquals("", NotebookDraft.submit("  a line for later \n") { kept += it; true })
        assertEquals(listOf("a line for later"), kept)
    }

    @Test
    fun aLineTheNotebookRefusesStaysInTheField() {
        // A notebook that cannot change now (a restore running, a save failure) must not lose the typed line.
        assertEquals("unsaved idea", NotebookDraft.submit("unsaved idea") { false })
    }
}
