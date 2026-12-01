package com.rhymeai.app

import android.Manifest
import android.content.ContextWrapper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rhymeai.app.data.recording.RecordingCatalog
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.recording.RecordingTransitions
import com.rhymeai.app.data.sync.RecordingRecord
import com.rhymeai.app.service.VoiceMemoService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/** A27/A31: takes waiting in staging, recovered by their start-marker id with real MPEG-4 audio. */
@RunWith(AndroidJUnit4::class)
class WaitingTakeInstrumentedTest {
    @org.junit.Before fun grantMicrophone() {
        InstrumentationRegistry.getInstrumentation().uiAutomation.grantRuntimePermission(context.packageName, Manifest.permission.RECORD_AUDIO)
    }

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val owned = File(context.filesDir, "recording-test-${UUID.randomUUID()}").apply { mkdirs() }
    private val isolated = object : ContextWrapper(context) { override fun getFilesDir(): File = owned }
    private val catalog = Catalog()
    private val service = VoiceMemoService(isolated).also { it.catalog = catalog }
    private val staging = RecordingFiles.stagingDirectory(owned, "song").apply { mkdirs() }

    /** In-memory records; [failWrites] or [failOnWrite] (1-based, changing writes) inject a write failure. */
    private class Catalog : RecordingCatalog {
        var records = listOf<RecordingRecord>()
        var failWrites = false
        var failOnWrite: Int? = null
        private var writes = 0
        override suspend fun recordingRecords() = records
        override suspend fun updateRecordingRecords(transform: (List<RecordingRecord>) -> List<RecordingRecord>) {
            val next = transform(records)
            if (next == records) return
            if (failWrites || ++writes == failOnWrite) throw java.io.IOException("injected metadata write failure")
            records = next
        }
    }

    @After fun cleanUp() {
        service.release()
        owned.deleteRecursively()
    }

    private fun restarted() = VoiceMemoService(isolated).also { it.catalog = catalog }

    /** A finished take in staging, named by its id (A36) with its start marker. */
    private fun take(id: String): File =
        TestRecordings.recordFinalizedM4a(context, File(staging, "$id.m4a")).also { TestRecordings.startMarker(it, id) }

    @Test fun onlyAFinalizedTakePassesAndTruncatedCopiesDoNot() {
        val full = TestRecordings.recordFinalizedM4a(context, File(owned, "full.m4a"))
        assertEquals(VoiceMemoService.Inspection.FINALIZED, service.inspectFinalized(full))
        assertEquals(VoiceMemoService.Inspection.INVALID, service.inspectFinalized(TestRecordings.cutInsideMediaData(full, File(owned, "cut.m4a"))))
        assertEquals(
            VoiceMemoService.Inspection.INVALID,
            service.inspectFinalized(TestRecordings.mediaDataShortenedKeepingIndex(full, File(owned, "short.m4a")))
        )
        // Same length, intact index, every audio byte zeroed: rejected by content.
        assertEquals(VoiceMemoService.Inspection.INVALID, service.inspectFinalized(TestRecordings.zeroedMediaData(full, File(owned, "zeroed.m4a"))))
    }

    @Test fun aFinishedTakeWhoseSaveFailedWaitsAcrossARestartAndALaterTakeUntilRetrySavesIt() = runBlocking<Unit> {
        val first = take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        catalog.failWrites = true
        assertTrue(runCatching { service.finishTake(first, null) }.exceptionOrNull() is VoiceMemoService.RecordingNotSavedException)
        assertTrue(first.exists())

        val after = restarted()
        val waiting = after.waitingTakes("song").single()
        assertTrue(waiting.finished)
        catalog.failWrites = false
        after.finishTake(take("7d6c5b4a-3e2f-4a1b-9c8d-e7f6a5b4c3d2"), null)
        assertEquals(listOf(waiting.id), after.waitingTakes("song").map { it.id })

        assertEquals(1, after.retryWaitingTakes("song"))
        assertTrue(after.waitingTakes("song").isEmpty())
        assertEquals(2, after.memosForProject("song").size)
        // A31: the save uses the finish time the marker recorded, not the retry time.
        assertEquals(waiting.recordedAt, catalog.records.single { it.id == "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b" }.uploadedAt)
        after.release()
    }

    @Test fun aRetryAfterTheTakeMovedButItsFinalRecordFailedCountsAsSaved() = runBlocking {
        val file = take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        // Write 1 is the intent; write 2, the final record, fails after the file moved.
        catalog.failOnWrite = 2
        assertTrue(runCatching { service.finishTake(file, null) }.exceptionOrNull() is VoiceMemoService.RecordingNotSavedException)
        assertFalse(file.exists())
        // The committed intent is kept.
        assertEquals("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", catalog.records.single().id)

        assertEquals(1, service.retryWaitingTakes("song"))
        assertTrue(service.waitingTakes("song").isEmpty())
        assertEquals(listOf("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a"), service.memosForProject("song").map { it.file.name })
        assertNull(catalog.records.single().pendingOp)
    }

    @Test fun anUnreadableStartMarkerIsNeverReplacedAndTheTakeIsSavedUnderItOnceReadable() = runBlocking {
        val file = take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        val marker = File(staging, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a.take")
        marker.setReadable(false)
        org.junit.Assume.assumeFalse("permissions are not enforced here", marker.canRead())
        try {
            assertTrue(runCatching { service.finishTake(file, null) }.exceptionOrNull() is VoiceMemoService.RecordingNotSavedException)
            assertTrue(catalog.records.isEmpty())
            assertNull(service.waitingTakes("song").single().id)
        } finally {
            marker.setReadable(true)
        }
        assertEquals(1, service.retryWaitingTakes("song"))
        assertEquals("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", catalog.records.single().id)
    }

    @Test fun aTakeWhoseFinishWasNeverRecordedIsSavedOnlyIfFinalizedAndACutOneIsListedUntilSetAside() = runBlocking<Unit> {
        // As after a crash: start markers only; one take finalized, one cut short.
        val complete = take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        val cut = TestRecordings.cutInsideMediaData(complete, File(staging, "7d6c5b4a-3e2f-4a1b-9c8d-e7f6a5b4c3d2.m4a"))
        TestRecordings.startMarker(cut, "7d6c5b4a-3e2f-4a1b-9c8d-e7f6a5b4c3d2")
        val after = restarted()
        assertTrue(after.memosForProject("song").isEmpty())
        assertEquals(listOf(false, false), after.waitingTakes("song").map { it.finished })

        // The finalized take is saved under its own id; the cut one never is: it is marked failed.
        assertTrue(runCatching { after.retryWaitingTakes("song") }.exceptionOrNull() is VoiceMemoService.RecordingNotSavedException)
        assertEquals(listOf("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a"), after.memosForProject("song").map { it.file.name })
        assertEquals("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", catalog.records.single().id)

        // T5.8: the failed take stays listed (never disappears unannounced), Retry skips it, and
        // setting it aside keeps its bytes in quarantine.
        val failed = after.waitingTakes("song").single()
        assertTrue(failed.failed)
        assertEquals(0, after.retryWaitingTakes("song"))
        val cutBytes = cut.readBytes()
        assertEquals(1, after.setAsideFailedTakes("song"))
        assertTrue(after.waitingTakes("song").isEmpty())
        assertFalse(cut.exists())
        val kept = RecordingFiles.quarantineDirectory(owned, "song").walk().single { it.isFile }
        assertEquals("7d6c5b4a-3e2f-4a1b-9c8d-e7f6a5b4c3d2.m4a", kept.name)
        assertTrue(kept.readBytes().contentEquals(cutBytes))
        after.release()
    }

    @Test fun aFinalizedTakeThatCannotBeReadNowStaysWaitingNotFailed() = runBlocking<Unit> {
        val complete = take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        val after = restarted()
        complete.setReadable(false)
        try {
            org.junit.Assume.assumeFalse("permissions are not enforced here", complete.canRead())
            assertTrue(runCatching { after.retryWaitingTakes("song") }.exceptionOrNull() is VoiceMemoService.RecordingNotSavedException)
            val waiting = after.waitingTakes("song").single()
            assertFalse(waiting.failed)
            assertTrue(catalog.records.isEmpty())
        } finally {
            complete.setReadable(true)
        }
        assertEquals(1, after.retryWaitingTakes("song"))
        assertEquals("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", catalog.records.single().id)
        after.release()
    }

    @Test fun aTakeInterruptedBetweenItsJournalAndItsMoveIsSavedByRetry() = runBlocking<Unit> {
        // Any size goes through the same journal: the finish (marker) and the publish intent
        // (record) are written, then the process died before the move.
        val take = File(staging, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a").apply { writeBytes(ByteArray(64) { it.toByte() }) }
        File(staging, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a.take").writeText("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b\nfinished\n1700000000500\n")
        val target = File(RecordingFiles.memoDirectory(owned, "song").apply { mkdirs() }, take.name)
        catalog.records = listOf(RecordingRecord("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", "song", "1700000000500.m4a", 1_700_000_000_500L,
            com.rhymeai.app.data.sync.RecordingFileStore.sha256Hex(take), take.length(), RecordingRecord.RECORDED,
            path = com.rhymeai.app.data.recording.RecordingTransitions.relativePath(owned, target),
            pendingFrom = com.rhymeai.app.data.recording.RecordingTransitions.relativePath(owned, take),
            pendingOp = RecordingRecord.OP_PUBLISH))

        val after = restarted()
        assertEquals(1, after.retryWaitingTakes("song"))

        // Saved only once its file is really in place, with its id and finish time.
        assertTrue(target.exists())
        assertFalse(take.exists())
        assertEquals("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b", catalog.records.single().id)
        assertEquals(1_700_000_000_500L, catalog.records.single().uploadedAt)
        assertNull(catalog.records.single().pendingOp)
        after.release()
    }

    @Test fun aFailedLaunchCheckHidesBothListsUntilARetrySucceeds() = runBlocking<Unit> {
        assertTrue(service.finishTake(take("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b"), null) != null)
        var failing = true
        service.maintenance = { if (failing) throw java.io.IOException("injected launch check failure") }

        assertTrue(runCatching { service.runMaintenance() }.isFailure)
        assertTrue(service.maintenanceFailed)
        // Neither list shows anything while the check keeps failing.
        assertTrue(runCatching { service.memosForProject("song") }.isFailure)
        assertTrue(runCatching { service.trashedMemos() }.isFailure)

        // Opening a list retries the check; once it succeeds both lists are back.
        failing = false
        assertEquals(1, service.memosForProject("song").size)
        assertFalse(service.maintenanceFailed)
        assertTrue(service.trashedMemos().isEmpty())
    }

    @Test fun waitingTakesUnderPreA36NamesMoveToTheirIdsWithTheirMarkersThroughTheJournal() = runBlocking<Unit> {
        val a = "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b"
        val b = "7d6c5b4a-3e2f-4a1b-9c8d-e7f6a5b4c3d2"
        TestRecordings.recordFinalizedM4a(context, File(staging, "1700000000000.m4a"))
        File(staging, "1700000000000.m4a.take").writeText("$a\nfinished\n1700000000500\n")
        // An earlier run journaled and moved this take, then died before its marker followed.
        val moved = TestRecordings.recordFinalizedM4a(context, File(staging, "$b.m4a"))
        File(staging, "1700000009000.m4a.take").writeText("$b\nfinished\n1700000000600\n")
        File(staging, "$b.m4a.migrate").writeText(
            "1700000009000.m4a\n$b.m4a\n${com.rhymeai.app.data.sync.RecordingFileStore.sha256Hex(moved)}\n${moved.length()}\n"
        )

        assertTrue(service.migrateStaging().isEmpty())
        assertTrue(service.migrateStaging().isEmpty())

        assertEquals(setOf("$a.m4a", "$a.m4a.take", "$b.m4a", "$b.m4a.take"), staging.list()!!.toSet())
        val waiting = service.waitingTakes("song")
        assertEquals(setOf(a, b), waiting.map { it.id }.toSet())
        assertTrue(waiting.all { it.finished })
        assertEquals(2, service.retryWaitingTakes("song"))
        assertEquals(1_700_000_000_500L, catalog.records.single { it.id == a }.uploadedAt)
        assertEquals(1_700_000_000_600L, catalog.records.single { it.id == b }.uploadedAt)
    }

    @Test fun aRetryOfATakeListedBeforeItsMigrationSavesItWhereItIsNow() = runBlocking<Unit> {
        val a = "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b"
        TestRecordings.recordFinalizedM4a(context, File(staging, "1700000000000.m4a"))
        File(staging, "1700000000000.m4a.take").writeText("$a\nfinished\n1700000000500\n")
        // Listed under its old name; then migration moves it before the save runs.
        val listed = service.waitingTakes("song").single()
        assertEquals("1700000000000.m4a", listed.file.name)
        assertTrue(service.migrateStaging().isEmpty())

        assertTrue(service.saveListedTake(listed))

        assertEquals(a, catalog.records.single().id)
        assertEquals(listOf("$a.m4a"), service.memosForProject("song").map { it.file.name })
        assertTrue(service.waitingTakes("song").isEmpty())
    }

    @Test fun aRetryInspectingATakeWhileMigrationMovesItStillSavesItOnce() = runBlocking<Unit> {
        // T6.19: the save's inspection enters its locked section first (acknowledged); migration is
        // then started and may move the take only after the inspection has left; the save then
        // saves it once, where it is now.
        val a = "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b"
        TestRecordings.recordFinalizedM4a(context, File(staging, "1700000000000.m4a"))
        // Its finish was never recorded: Retry must inspect it before saving.
        File(staging, "1700000000000.m4a.take").writeText("$a\nrecording\n0\n")
        val listed = service.waitingTakes("song").single()
        assertFalse(listed.finished)
        assertEquals("1700000000000.m4a", listed.file.name)

        val events = java.util.Collections.synchronizedList(mutableListOf<String>())
        val inspecting = java.util.concurrent.CountDownLatch(1)
        val migrationStarted = java.util.concurrent.CountDownLatch(1)
        val moved = java.util.concurrent.CountDownLatch(1)
        service.duringInspectionForTest = {
            if (events.none { it == "inspection entered" }) {
                events += "inspection entered"
                inspecting.countDown()
                migrationStarted.await(10, java.util.concurrent.TimeUnit.SECONDS)
                // An unlocked migration would move the take now; a locked one cannot.
                moved.await(1, java.util.concurrent.TimeUnit.SECONDS)
                events += "inspection leaving"
            }
        }
        RecordingTransitions.beforeBytesMove = { ids -> if (a in ids && events.none { it == "migration moving" }) { events += "migration moving"; moved.countDown() } }
        try {
            val saving = async(Dispatchers.IO) { service.saveListedTake(listed) }
            assertTrue(inspecting.await(10, java.util.concurrent.TimeUnit.SECONDS))
            val migrating = async(Dispatchers.IO) { migrationStarted.countDown(); service.migrateStaging() }
            assertTrue(migrating.await().isEmpty())
            assertTrue(saving.await())
            assertEquals(listOf("inspection entered", "inspection leaving", "migration moving"), events.take(3))
        } finally {
            service.duringInspectionForTest = null
            RecordingTransitions.beforeBytesMove = null
        }

        assertEquals(a, catalog.records.single().id)
        assertEquals(listOf("$a.m4a"), service.memosForProject("song").map { it.file.name })
        assertTrue(service.waitingTakes("song").isEmpty())
        assertTrue(staging.list().orEmpty().none { it.endsWith(".take") || it.endsWith(".migrate") })
    }

    @Test fun aCancelDuringAStartWaitsForItAndThenCancelsIt() = runBlocking<Unit> {
        // T4.5: the cancel is called while the start is inside its critical section (both
        // acknowledged); it may only act once the start has left it, and then cancels the take.
        val events = java.util.Collections.synchronizedList(mutableListOf<String>())
        val startInside = java.util.concurrent.CountDownLatch(1)
        val cancelCalled = java.util.concurrent.CountDownLatch(1)
        val cancelInside = java.util.concurrent.CountDownLatch(1)
        service.duringStartForTest = {
            events += "start inside"
            startInside.countDown()
            // Hold the start until the cancel has been called, and give an unlocked cancel the
            // chance to act inside the start (a locked one cannot).
            cancelCalled.await(10, java.util.concurrent.TimeUnit.SECONDS)
            cancelInside.await(1, java.util.concurrent.TimeUnit.SECONDS)
            events += "start leaving"
        }
        service.cancelCalledForTest = { events += "cancel called"; cancelCalled.countDown() }
        service.insideCancelForTest = { events += "cancel inside"; cancelInside.countDown() }
        try {
            val start = async(Dispatchers.IO) { service.startRecording("song") }
            assertTrue(startInside.await(10, java.util.concurrent.TimeUnit.SECONDS))
            val cancel = async(Dispatchers.IO) { service.cancelRecording() }
            val take = start.await()
            cancel.await()
            assertEquals(listOf("start inside", "cancel called", "start leaving", "cancel inside"), events.toList())
            assertFalse(service.isRecording)
            assertFalse(take.exists())
            assertFalse(File(take.parentFile, take.name + ".take").exists())
        } finally {
            service.duringStartForTest = null
            service.cancelCalledForTest = null
            service.insideCancelForTest = null
        }
    }

    @Test fun teardownWhileRecordingFinishesAndSavesTheTakeInsteadOfDeletingIt() = runBlocking<Unit> {
        // The app going away mid-take (ViewModel.onCleared) keeps the take, saved to its song.
        val take = service.startRecording("song")
        assertEquals("song", service.recordingProjectId)
        kotlinx.coroutines.delay(1_500)
        val saving = service.release()
        // The recorder is stopped and the microphone free before release returns.
        assertFalse(service.isRecording)
        assertNull(service.recordingProjectId)
        assertNull(com.rhymeai.app.service.MicrophoneOwner.current)
        requireNotNull(saving) { "A take was recording, so teardown must save it" }.join()
        val saved = RecordingFiles.memoDirectory(owned, "song").listFiles().orEmpty().toList()
        assertEquals(listOf(take.name), saved.map { it.name })
        assertEquals(VoiceMemoService.Inspection.FINALIZED, service.inspectFinalized(saved.single()))
        assertEquals(1, catalog.records.size)
        assertFalse(take.exists())
        assertFalse(File(take.parentFile, take.name + ".take").exists())
    }
}
