package com.rhymeai.app

import android.app.Application
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.rhymeai.app.data.recording.RecordingCatalog
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.sync.RecordingRecord
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Metadata write failures reach the user through the real editor and recordings UI (A24). */
@RunWith(AndroidJUnit4::class)
class RecordingFailureUiTest {
    @get:Rule val compose = createEmptyComposeRule()
    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var viewModel: MainViewModel
    private var original: RecordingCatalog? = null
    private val failing = FailingCatalog()
    private lateinit var filesDir: File
    private lateinit var projectId: String

    private class FailingCatalog : RecordingCatalog {
        var records = listOf<RecordingRecord>()
        var failWrites = true
        override suspend fun recordingRecords() = records
        override suspend fun updateRecordingRecords(transform: (List<RecordingRecord>) -> List<RecordingRecord>) {
            if (failWrites) throw java.io.IOException("injected metadata write failure")
            records = transform(records)
        }
    }

    @Before fun openEditor() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        compose.onNodeWithText("New Song").performClick()
        scenario.onActivity { viewModel = ViewModelProvider(it)[MainViewModel::class.java] }
        // New Song finishes asynchronously (it clears the current song, then opens the editor);
        // reserving the recording song before that would race it and cancel with "Song changed".
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("songActionsMenuButton").fetchSemanticsNodes().isNotEmpty() }
        projectId = runBlocking(Dispatchers.Main) { viewModel.ensureProjectForRecording() }
        filesDir = viewModel.getApplication<Application>().filesDir
        compose.runOnIdle {
            original = viewModel.voiceMemoService.catalog
            viewModel.voiceMemoService.catalog = failing
        }
    }

    @After fun closeEditor() {
        if (::projectId.isInitialized) {
            compose.runOnIdle { viewModel.voiceMemoService.catalog = original }
            RecordingFiles.memoDirectory(filesDir, projectId).deleteRecursively()
            RecordingFiles.stagingDirectory(filesDir, projectId).deleteRecursively()
        }
        scenario.close()
    }

    /**
     * Steps the Compose clock one frame at a time while polling. With the auto-advancing
     * test clock a snackbar's display delay can elapse between two polls, so the
     * message could come and go unseen.
     */
    private fun awaitManually(what: String, condition: () -> Boolean) {
        compose.mainClock.autoAdvance = false
        val deadline = System.currentTimeMillis() + 10_000
        while (!condition()) {
            check(System.currentTimeMillis() < deadline) { "Timed out waiting for $what" }
            compose.mainClock.advanceTimeByFrame()
            Thread.sleep(20)
        }
    }

    private fun waitForText(text: String) =
        awaitManually(text) { compose.onAllNodesWithText(text).fetchSemanticsNodes().isNotEmpty() }

    @Test fun aTakeThatCannotBeSavedWaitsInTheRecordingsSheetUntilRetrySavesIt() {
        val service = viewModel.voiceMemoService
        val take = File(RecordingFiles.stagingDirectory(filesDir, projectId).apply { mkdirs() }, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a")
            .apply { writeBytes(ByteArray(64) { it.toByte() }) }
        TestRecordings.startMarker(take, "0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b")
        compose.runOnIdle { service.seedRecordingForTesting(take) }

        compose.mainClock.autoAdvance = false
        compose.onAllNodesWithContentDescription("Stop recording").onFirst().performClick()
        waitForText("Couldn't save the recording. Free up storage, then tap Retry.")
        compose.mainClock.autoAdvance = true

        assertTrue(take.exists())
        assertTrue(RecordingFiles.memoDirectory(filesDir, projectId).listFiles().orEmpty().isEmpty())
        assertFalse(service.isRecording)

        // The recordings sheet lists the waiting take and saves it on Retry.
        failing.failWrites = false
        compose.onNodeWithTag("songActionsMenuButton").performClick()
        compose.onNodeWithTag("songRecordings").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithText("1 recording waiting to be saved").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("retryWaitingTakes").performClick()
        compose.waitUntil(10_000) { !take.exists() && runBlocking { service.waitingTakes(projectId) }.isEmpty() }
        // A36: saved under its id; its display name is its finish time.
        assertEquals(listOf("0f8e2d4c-6b1a-4e9d-8c7b-5a3f2e1d0c9b.m4a"), RecordingFiles.memoDirectory(filesDir, projectId).list().orEmpty().toList())
        assertTrue(Regex("[0-9]+\\.m4a").matches(failing.records.single().displayName))
        compose.waitUntil(10_000) { compose.onAllNodesWithText("1 recording waiting to be saved").fetchSemanticsNodes().isEmpty() }
    }

    @Test fun aTakeKeepsRecordingIntoItsSongAfterASongSwitchAndStopSavesItThere() {
        failing.failWrites = false
        val service = viewModel.voiceMemoService
        val id = "3c1b9a7e-2d4f-4b6a-9e8d-7f6a5b4c3d2e"
        val take = File(RecordingFiles.stagingDirectory(filesDir, projectId).apply { mkdirs() }, "$id.m4a")
            .apply { writeBytes(ByteArray(64) { it.toByte() }) }
        TestRecordings.startMarker(take, id)
        compose.runOnIdle { service.seedRecordingForTesting(take) }

        // Another song opens while the take records: the pill names the recording song, and
        // TalkBack reads it as one label on the pill.
        compose.runOnIdle { viewModel.newProject {} }
        compose.waitUntil(10_000) { viewModel.currentProjectId != projectId }
        compose.waitUntil(10_000) {
            compose.onAllNodesWithContentDescription("Stop recording in ", substring = true).fetchSemanticsNodes().isNotEmpty()
        }
        assertEquals(projectId, service.recordingProjectId)

        compose.onAllNodesWithTag("micButton").onFirst().performClick()
        compose.waitUntil(10_000) { !service.isRecording && !take.exists() }
        // Saved to the song it was started in, not the one on screen.
        assertEquals(listOf("$id.m4a"), RecordingFiles.memoDirectory(filesDir, projectId).list().orEmpty().toList())
        assertEquals(projectId, failing.records.single().projectId)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun theRecordingPillStaysAboveTheRewriteChipsWhileTextIsSelected() {
        failing.failWrites = false
        val service = viewModel.voiceMemoService
        val id = "5e2d8c1a-7b3f-4a6e-9d0c-1f2e3d4c5b6a"
        val take = File(RecordingFiles.stagingDirectory(filesDir, projectId).apply { mkdirs() }, "$id.m4a")
            .apply { writeBytes(ByteArray(64) { it.toByte() }) }
        TestRecordings.startMarker(take, id)
        compose.runOnIdle { service.seedRecordingForTesting(take) }

        // A selection raises the chip bar: UnBlock steps aside, but Stop stays reachable above the chips.
        val editor = compose.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput("The harbor lights are burning low")
        editor.performTextInputSelection(TextRange(4, 10))
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("rewriteChipBar").fetchSemanticsNodes().isNotEmpty() }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("unBlockAction").fetchSemanticsNodes().isEmpty() }
        compose.waitForIdle()
        val chips = compose.onNodeWithTag("rewriteChipBar").assertIsDisplayed().getUnclippedBoundsInRoot()
        val pill = compose.onNodeWithTag("micButton")
            .assertIsDisplayed()
            .assertContentDescriptionEquals("Stop recording")
            .getUnclippedBoundsInRoot()
        assertTrue("The recording pill must sit above the rewrite chips", pill.bottom <= chips.top)

        compose.onNodeWithTag("micButton").performClick()
        compose.waitUntil(10_000) { !service.isRecording && !take.exists() }
    }

    @Test fun aRenameWhoseRecordCannotBeWrittenShowsAnErrorAndKeepsTheName() {
        val take = File(RecordingFiles.memoDirectory(filesDir, projectId).apply { mkdirs() }, "Take.m4a")
            .apply { writeBytes(ByteArray(64) { it.toByte() }) }
        compose.onNodeWithTag("songActionsMenuButton").performClick()
        compose.onNodeWithTag("songRecordings").performClick()
        compose.waitUntil(10_000) { compose.onAllNodesWithContentDescription("Rename recording").fetchSemanticsNodes().isNotEmpty() }

        compose.onNodeWithContentDescription("Rename recording").performClick()
        // The dialog composes on the running clock; pause it only once the confirm button is there.
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("renameRecordingConfirm").fetchSemanticsNodes().isNotEmpty() }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("renameRecordingConfirm").performClick()
        waitForText("Couldn't rename recording. Check free storage, then try again.")
        compose.mainClock.autoAdvance = true

        assertTrue(take.exists())
        assertEquals(listOf("Take.m4a"), RecordingFiles.memoDirectory(filesDir, projectId).list().orEmpty().toList())
        assertNull(failing.records.firstOrNull())
    }
}
