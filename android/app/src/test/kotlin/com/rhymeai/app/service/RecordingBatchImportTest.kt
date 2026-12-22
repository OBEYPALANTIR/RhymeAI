package com.rhymeai.app.service

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

/** Several picked recordings import one by one; failures are named and the rest are kept (Mac multi-file import). */
class RecordingBatchImportTest {
    @Test
    fun everyFileIsTriedAndOnlyFailuresAreNamed() = runBlocking {
        val imported = mutableListOf<String>()
        val outcome = RecordingBatchImport.importAll(listOf("a.m4a", "notes.txt", "b.wav", "huge.mp3"), { it }) { name ->
            if (name == "notes.txt" || name == "huge.mp3") throw IllegalArgumentException("not playable")
            imported += name
        }
        assertEquals(listOf("a.m4a", "b.wav"), imported)
        assertEquals(RecordingBatchImport.Outcome(2, listOf("notes.txt", "huge.mp3")), outcome)
        assertEquals("Could not import:\nnotes.txt\nhuge.mp3", RecordingBatchImport.failureMessage(4, outcome))
    }

    @Test
    fun oneFailedFileKeepsTheFormatGuidance() = runBlocking {
        val outcome = RecordingBatchImport.importAll(listOf("x"), { it }) { throw java.io.IOException("cannot open") }
        assertEquals(RecordingBatchImport.SINGLE_FAILURE_MESSAGE, RecordingBatchImport.failureMessage(1, outcome))
    }

    @Test
    fun aCleanBatchReportsNothing() = runBlocking {
        val outcome = RecordingBatchImport.importAll(listOf("a", "b"), { it }) {}
        assertEquals(2, outcome.imported)
        assertNull(RecordingBatchImport.failureMessage(2, outcome))
    }

    @Test
    fun cancellingStopsTheBatch() {
        val tried = mutableListOf<String>()
        assertFailsWith<CancellationException> {
            runBlocking {
                RecordingBatchImport.importAll(listOf("a", "b", "c"), { it }) { name ->
                    tried += name
                    if (name == "b") throw CancellationException("sheet closed")
                }
            }
        }
        assertEquals(listOf("a", "b"), tried)
    }
}
