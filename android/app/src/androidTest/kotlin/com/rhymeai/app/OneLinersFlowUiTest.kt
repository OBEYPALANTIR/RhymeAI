package com.rhymeai.app

import android.Manifest
import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rhymeai.app.data.model.OneLinerInstantAction
import com.rhymeai.app.data.repository.OneLinersStore
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.ui.navigation.OneLinerAction
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class OneLinersFlowUiTest {
    @get:Rule val composeRule = createEmptyComposeRule()
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val repository = ProjectRepository(app)
    private var originalAction = OneLinerInstantAction.KEYBOARD
    private var scenario: ActivityScenario<MainActivity>? = null
    private var store: OneLinersStore? = null
    private val line = "Harbour lights ${System.nanoTime() % 100_000} on a paper sea"

    @Before
    fun launch() {
        runBlocking {
            originalAction = repository.oneLinerInstantActionFlow.first()
            repository.saveOneLinerInstantAction(OneLinerInstantAction.KEYBOARD)
        }
        scenario = ActivityScenario.launch(MainActivity::class.java).onActivity { activity ->
            store = ViewModelProvider(activity)[MainViewModel::class.java].oneLinersStore
        }
    }

    @After
    fun cleanUp() {
        scenario?.onActivity { ViewModelProvider(it)[MainViewModel::class.java].oneLinerCaptures.dismiss() }
        scenario?.close()
        // The device's pool is left as it was: the line this test made goes, Trash and all.
        runBlocking {
            store?.all()?.filter { it.text == line }?.forEach { saved ->
                store?.trash(saved.id)
                store?.permanentlyDelete(saved.id)
            }
            repository.saveOneLinerInstantAction(originalAction)
        }
    }

    @Test
    fun typedLineIsSavedFromTheLibrary() {
        composeRule.chooseLibraryAction("One Liners")
        assertKeyboardCapture()
        composeRule.onNodeWithTag("oneLinerField").performTextInput(line)
        composeRule.onNodeWithText("Save").performClick()

        // The typed words are in the field too, so wait for the sheet to close before looking for the row.
        awaitCaptureClosed()
        composeRule.onNodeWithTag("oneLinersScreen").assertIsDisplayed()
        composeRule.onNodeWithText(line).assertIsDisplayed()
        val saved = runBlocking { store!!.all().single { it.text == line } }
        composeRule.onNodeWithText(saved.prosodyBadge).assertIsDisplayed()
        assertEquals("sea", saved.prosodyBadge.substringAfter("· "))
    }

    @Test
    fun grabTabClosesOneLinersWithoutABackButton() {
        composeRule.chooseLibraryAction("One Liners")
        assertKeyboardCapture()
        closeCapture()
        composeRule.onNodeWithTag("oneLinersScreen").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("Back to songs").assertDoesNotExist()
        composeRule.onNodeWithTag("oneLinersGrabTab").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close One Liners").assertIsDisplayed()

        composeRule.onNodeWithTag("oneLinersGrabTab").performClick()
        composeRule.waitUntil(5_000) { composeRule.onAllNodesWithTag("oneLinersScreen").fetchSemanticsNodes().isEmpty() }
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
    }

    @Test
    fun typeDeepLinkOpensCaptureOverTheStartScreen() {
        scenario?.close()
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(OneLinerAction.TYPE.link), app, MainActivity::class.java)
        scenario = ActivityScenario.launch<MainActivity>(intent).onActivity { activity ->
            store = ViewModelProvider(activity)[MainViewModel::class.java].oneLinersStore
        }
        assertKeyboardCapture()
        closeCapture()
        composeRule.onNodeWithContentDescription("Close One Liners").performClick()
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
    }

    @Test
    fun editorButtonOpensTheSheetWithTheKeyboardUp() {
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithTag("oneLinersButton").performClick()
        assertKeyboardCapture()
    }

    @Test
    fun micSettingUpdatesTheExamplePersistsAndStartsRecordingFromTheEditor() {
        InstrumentationRegistry.getInstrumentation().uiAutomation
            .grantRuntimePermission(app.packageName, Manifest.permission.RECORD_AUDIO)
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()

        val picker = hasAnyAncestor(hasTestTag("oneLinerInstantActionPicker"))
        val example = composeRule.onNodeWithTag("oneLinerInstantActionExample")
        composeRule.onNode(picker and hasText("Keyboard")).performScrollTo().assertIsSelected()
        example.assertContentDescriptionEquals(
            "One Liners example: Keyboard. Opens One Liners ready to type with the keyboard up."
        )
        val mic = composeRule.onNode(picker and hasText("Mic"))
        mic.performScrollTo().performClick().assertIsSelected()
        example.performScrollTo().assertIsDisplayed().assertContentDescriptionEquals(
            "One Liners example: Mic. Opens One Liners recording right away."
        )
        runBlocking {
            withTimeout(5_000) { repository.oneLinerInstantActionFlow.first { it == OneLinerInstantAction.MIC } }
        }

        composeRule.onNodeWithContentDescription("Close").performClick()
        composeRule.onNodeWithTag("oneLinersButton").performClick()
        composeRule.onNodeWithTag("oneLinerCaptureSheet").assertIsDisplayed()
        composeRule.waitUntil(10_000) {
            composeRule.onAllNodesWithContentDescription("Recording, listening").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithContentDescription("Stop recording").assertIsDisplayed()
        closeCapture()

        // An explicit Type action still opens the keyboard with Mic selected.
        composeRule.onNodeWithContentDescription("Type a one liner").performClick()
        assertKeyboardCapture()
    }

    private fun assertKeyboardCapture() {
        composeRule.onNodeWithTag("oneLinerCaptureSheet").assertIsDisplayed()
        composeRule.waitUntil(5_000) { imeVisible() }
        composeRule.onNodeWithTag("oneLinerField").assertIsFocused()
    }

    private fun closeCapture() {
        composeRule.onNode(
            hasContentDescription("Close") and hasAnyAncestor(hasTestTag("oneLinerCaptureSheet"))
        ).performClick()
        awaitCaptureClosed()
        composeRule.waitUntil(5_000) { !imeVisible() }
    }

    private fun awaitCaptureClosed() {
        composeRule.waitUntil(5_000) {
            composeRule.onAllNodesWithTag("oneLinerCaptureSheet").fetchSemanticsNodes().isEmpty()
        }
    }

    private fun imeVisible(): Boolean {
        var visible = false
        scenario!!.onActivity {
            visible = ViewCompat.getRootWindowInsets(it.window.decorView)?.isVisible(WindowInsetsCompat.Type.ime()) == true
        }
        return visible
    }
}
