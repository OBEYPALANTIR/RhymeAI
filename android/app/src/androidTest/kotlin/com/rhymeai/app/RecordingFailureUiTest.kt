package com.rhymeai.app

import android.Manifest
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.os.Build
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
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.test.platform.app.InstrumentationRegistry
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

        compose.waitUntil(10_000) {
            compose.onAllNodesWithContentDescription("Stop recording").fetchSemanticsNodes().isNotEmpty()
        }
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

    @Test fun busyMicAndNotificationReturnToTheRenamedRecordingSong() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        instrumentation.uiAutomation.grantRuntimePermission(context.packageName, Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= 33) {
            instrumentation.uiAutomation.grantRuntimePermission(context.packageName, Manifest.permission.POST_NOTIFICATIONS)
        }
        val notifications = context.getSystemService(NotificationManager::class.java)
        fun notification(title: String) = notifications.activeNotifications.firstOrNull {
            it.notification.extras.getString(Notification.EXTRA_TITLE) == "Recording voice memo · $title"
        }?.notification
        failing.failWrites = false
        val service = viewModel.voiceMemoService
        compose.onNodeWithTag("micButton").performClick()

        compose.waitUntil(10_000) { notification("Untitled Song") != null }
        val startedAt = notification("Untitled Song")!!.`when`
        compose.runOnIdle { viewModel.onTitleChanged("Midnight Drive") }
        compose.waitUntil(10_000) { notification("Midnight Drive") != null }
        assertEquals(startedAt, notification("Midnight Drive")!!.`when`)

        compose.runOnIdle { viewModel.newProject {} }
        compose.waitUntil(10_000) { viewModel.currentProjectId != projectId }
        compose.onNodeWithTag("micButton").assertIsEnabled()
            .assertContentDescriptionEquals("Record voice memo")
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Recording in Midnight Drive"))
            .performClick()
        assertEquals(projectId, service.recordingProjectId)
        waitForText("Recording in \"Midnight Drive\"")
        compose.onNodeWithText("Open").performClick()
        compose.mainClock.autoAdvance = true
        compose.waitUntil(10_000) {
            viewModel.currentProjectId == projectId &&
                compose.onAllNodesWithContentDescription("Stop recording").fetchSemanticsNodes().isNotEmpty()
        }

        compose.runOnIdle { viewModel.newProject {} }
        compose.waitUntil(10_000) { viewModel.currentProjectId != projectId }
        compose.onNodeWithTag("oneLinersButton").performClick()
        compose.onNodeWithContentDescription("Stop recording").assertDoesNotExist()
        notification("Midnight Drive")!!.contentIntent.send()
        compose.waitUntil(10_000) {
            !viewModel.showOneLiners && viewModel.currentProjectId == projectId &&
                compose.onAllNodesWithContentDescription("Stop recording").fetchSemanticsNodes().isNotEmpty()
        }
        scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        compose.waitUntil(10_000) { compose.onAllNodesWithText("New Song").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithContentDescription("Stop recording").assertDoesNotExist()
        notification("Midnight Drive")!!.contentIntent.send()
        compose.waitUntil(10_000) {
            compose.onAllNodesWithContentDescription("Stop recording").fetchSemanticsNodes().isNotEmpty()
        }
        assertEquals(projectId, viewModel.currentProjectId)
        notification("Midnight Drive")!!.actions.single().actionIntent.send()
        compose.waitUntil(10_000) {
            !service.isRecording && failing.records.size == 1 && notification("Midnight Drive") == null
        }
        val saved = failing.records.single()
        assertEquals(projectId, saved.projectId)
        assertTrue(File(RecordingFiles.memoDirectory(filesDir, projectId), "${saved.id}.m4a").length() > 0)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun selectingLyricsHidesTheRecordingPillUntilTheSelectionCloses() {
        failing.failWrites = false
        val service = viewModel.voiceMemoService
        val id = "5e2d8c1a-7b3f-4a6e-9d0c-1f2e3d4c5b6a"
        val take = File(RecordingFiles.stagingDirectory(filesDir, projectId).apply { mkdirs() }, "$id.m4a")
            .apply { writeBytes(ByteArray(64) { it.toByte() }) }
        TestRecordings.startMarker(take, id)
        compose.runOnIdle { service.seedRecordingForTesting(take) }

        compose.onNodeWithTag("focusWritingToggle").performClick()
        compose.onNodeWithTag("micButton").assertDoesNotExist()
        assertTrue(service.isRecording)
        compose.onNodeWithTag("focusWritingToggle").performClick()
        compose.onNodeWithTag("micButton")
            .assertContentDescriptionEquals("Stop recording")
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Recording"))

        compose.onNodeWithTag("micPauseGlyph", useUnmergedTree = true).assertIsDisplayed()
        compose.onNodeWithTag("unBlockAction")
            .assertContentDescriptionEquals("Open AI suggestions, 0:03")
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "Recording"))
        compose.onNodeWithTag("recordingTimer", useUnmergedTree = true)
            .assertIsDisplayed()
            .assertTextEquals("0:03")

        // A selection replaces the floating actions while the take keeps recording.
        val editor = compose.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput("The harbor lights are burning low")
        editor.performTextInputSelection(TextRange(4, 10))
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("rewriteChipBar").fetchSemanticsNodes().isNotEmpty() }
        compose.waitUntil(10_000) { compose.onAllNodesWithTag("unBlockAction").fetchSemanticsNodes().isEmpty() }
        compose.waitForIdle()
        compose.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        compose.onNodeWithTag("micButton").assertDoesNotExist()
        assertTrue(service.isRecording)

        editor.performTextInputSelection(TextRange(10))
        compose.onNodeWithTag("micButton").assertContentDescriptionEquals("Stop recording").performClick()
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
