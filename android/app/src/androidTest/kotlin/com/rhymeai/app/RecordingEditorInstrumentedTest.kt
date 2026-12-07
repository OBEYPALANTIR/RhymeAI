package com.rhymeai.app

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rhymeai.app.data.model.ExportFormat
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.service.AIProvider
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import java.io.File
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.Assert.*

@RunWith(AndroidJUnit4::class)
class RecordingEditorInstrumentedTest {
    @get:Rule val compose = createEmptyComposeRule()
    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var viewModel: MainViewModel

    @Before fun openEditor() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        compose.onNodeWithText("New Song").performClick()
        scenario.onActivity { viewModel = ViewModelProvider(it)[MainViewModel::class.java] }
    }

    @After fun closeEditor() { scenario.close() }

    @Test fun lyricsTypedWhileRecordingSongIsSavingKeepReservedIdentity() {
        lateinit var saving: Deferred<String>
        lateinit var reservedId: String
        compose.runOnIdle {
            saving = viewModel.viewModelScope.async(start = CoroutineStart.UNDISPATCHED) {
                viewModel.ensureProjectForRecording()
            }
            reservedId = requireNotNull(viewModel.currentProjectId)
            viewModel.onLyricsChanged(TextFieldValue("A line typed while the song is saving"))
        }
        assertEquals(reservedId, runBlocking { saving.await() })
        compose.waitUntil(5_000) {
            viewModel.projects.any { it.id == reservedId && it.lyrics == "A line typed while the song is saving" }
        }
        compose.runOnIdle { assertEquals(reservedId, viewModel.currentProjectId) }
    }

    @Test fun navigationDuringRecordingSongSaveDoesNotRestoreOldIdentity() {
        lateinit var saving: Deferred<String>
        lateinit var reservedId: String
        compose.runOnIdle {
            saving = viewModel.viewModelScope.async(start = CoroutineStart.UNDISPATCHED) {
                viewModel.ensureProjectForRecording()
            }
            reservedId = requireNotNull(viewModel.currentProjectId)
            viewModel.newProject {
                viewModel.onLyricsChanged(TextFieldValue("New song after navigation"))
            }
        }
        runBlocking { saving.join() }
        compose.waitUntil(5_000) { viewModel.projects.any { it.lyrics == "New song after navigation" } }
        compose.runOnIdle {
            assertEquals("New song after navigation", viewModel.lyrics)
            assertNotEquals(reservedId, viewModel.currentProjectId)
        }
    }

    @Test fun recordingLibrarySurvivesActivityRecreation() {
        compose.onNodeWithTag("songActionsMenuButton").performClick()
        compose.onNodeWithTag("songRecordings").assertIsDisplayed().performClick()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("importRecording").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("importRecording").assertIsDisplayed()
        scenario.recreate()
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("importRecording").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithTag("importRecording").assertIsDisplayed()
        compose.onNodeWithTag("recordingsDone").assertIsDisplayed()
        compose.onNodeWithText("No recordings yet.").assertIsDisplayed()
        compose.onNodeWithText("Tap the mic in the editor to record a voice memo.").assertIsDisplayed()
    }

    @Test fun recordingSongCannotBeTrashedFromAnotherSongUntilTheTakeStops() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val application = instrumentation.targetContext
        if (application.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            instrumentation.uiAutomation.grantRuntimePermission(application.packageName, Manifest.permission.RECORD_AUDIO)
        }
        fun saveSong(words: String): String {
            lateinit var saving: Deferred<String>
            compose.runOnIdle {
                viewModel.onLyricsChanged(TextFieldValue(words))
                saving = viewModel.viewModelScope.async { viewModel.ensureProjectForRecording() }
            }
            return await(saving)
        }
        val first = saveSong("The song with the active take")
        val recorder = viewModel.voiceMemoService
        runBlocking { recorder.startRecording(first) }
        try {
            val opened = CompletableDeferred<Unit>()
            compose.runOnIdle { viewModel.newProject { opened.complete(Unit) } }
            await(opened)
            val second = saveSong("The song open during recording")
            assertNotEquals(first, second)

            val refused = CompletableDeferred<Boolean>()
            compose.runOnIdle { viewModel.moveProjectToTrash(first) { refused.complete(it) } }
            assertFalse(await(refused))
            compose.runOnIdle {
                assertEquals(second, viewModel.currentProjectId)
                assertTrue(viewModel.projects.any { it.id == first })
                assertTrue(recorder.isRecording)
                assertEquals(first, recorder.recordingProjectId)
                assertEquals("Stop the recording before moving this song to Trash.", viewModel.persistenceError)
                viewModel.persistenceError = null
                viewModel.stopVoiceMemo()
            }
            compose.waitUntil(5_000) { !recorder.isRecording }
            val committed = CompletableDeferred<Boolean>()
            compose.runOnIdle { viewModel.moveProjectToTrash(first) { committed.complete(it) } }
            assertTrue(await(committed))
            assertTrue(viewModel.trashedProjects.any { it.project.id == first })
        } finally {
            if (recorder.isRecording) runBlocking { recorder.stopRecording() }
        }
    }

    @Test fun pendingExportUsesTheOriginalSnapshotAfterActivityRecreation() {
        lateinit var destination: File
        scenario.onActivity {
            destination = File.createTempFile("pending-export-", ".txt", it.cacheDir)
            viewModel.seedEditorForTesting("Export title", "Original lyrics")
            viewModel.prepareSongExport(ExportFormat.TXT)
        }
        try {
            scenario.recreate()
            scenario.onActivity {
                val retained = ViewModelProvider(it)[MainViewModel::class.java]
                retained.onLyricsChanged(TextFieldValue("New lyrics"))
                retained.finishSongExport(Uri.fromFile(destination))
            }
            compose.waitUntil(5_000) { destination.readText() == "Export title\n\nOriginal lyrics" }
            scenario.onActivity {
                val retained = ViewModelProvider(it)[MainViewModel::class.java]
                retained.finishSongExport(Uri.fromFile(destination))
                assertEquals("The song export could not be resumed. Start the export again.", retained.persistenceError)
                retained.persistenceError = null
            }
        } finally {
            destination.delete()
        }
    }

    @Test fun applyingARewriteLeavesSelectedBoundaryNewlinesInTheSong() {
        val cases = listOf(
            Triple("Old words\n", "Old words", "New words"),
            Triple("Old words\r\n", "Old words", "New words"),
            Triple("\nOld words\n", "Old words", "New words"),
            Triple("   \nOld words\n   ", "Old words", "New words"),
            Triple("\r\nOld verse\r\n\r\nOld chorus\r\n", "Old verse\r\n\r\nOld chorus", "New verse\r\n\r\nNew chorus")
        )
        scenario.onActivity {
            viewModel.selectedProvider = AIProvider.LOCAL
            for ((selection, original, replacement) in cases) {
                val before = if (selection.startsWith("\n") || selection.startsWith("\r")) "Before" else "Before\n"
                val lyrics = before + selection + "After"
                viewModel.seedEditorForTesting("Rewrite", lyrics)
                viewModel.onLyricsChanged(TextFieldValue(lyrics, TextRange(before.length, before.length + selection.length)))
                viewModel.requestRewrite(RewriteAction.REPHRASE)
                assertEquals(original, viewModel.rewriteOriginal)
                viewModel.rewritePreview = replacement
                viewModel.applyRewrite()
                assertEquals(before + selection.replace(original, replacement) + "After", viewModel.lyrics)
            }
        }
    }

    private fun <T> await(result: Deferred<T>): T = runBlocking { withTimeout(5_000) { result.await() } }
}
