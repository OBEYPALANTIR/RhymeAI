package com.rhymeai.app

import android.content.ContentValues
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextRange
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.ViewModelProvider
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.util.PronunciationDictionary
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.After
import org.junit.Before
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class NewFeatureUiTest {
    @get:Rule
    val composeRule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null
    private var previousFontScale: String? = null
    private var previousAnimatorDurationScale: String? = null

    @Before
    fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        if (PronunciationDictionary.shared.wordCount == 0) {
            context.assets.open("cmudict-rhymeai.tsv").use(PronunciationDictionary::initialize)
        }
        scenario = ActivityScenario.launch(MainActivity::class.java)
    }

    @After
    fun tearDown() {
        try {
            scenario?.close()
        } finally {
            scenario = null
            restoreFontScale()
            restoreAnimatorDurationScale()
        }
    }

    @Test
    fun songLibraryEntersFromAndReturnsToLeftEdge() {
        openNewSong()
        composeRule.mainClock.autoAdvance = false
        try {
            composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
            composeRule.mainClock.advanceTimeBy(64)
            val enteringBounds = composeRule.onNodeWithContentDescription("Close drawer")
                .getUnclippedBoundsInRoot()
            captureRootScreenshot("library-motion-entry.png")
            composeRule.mainClock.advanceTimeBy(240)
            val settledBounds = composeRule.onNodeWithContentDescription("Close drawer")
                .getUnclippedBoundsInRoot()
            captureRootScreenshot("library-motion-settled.png")
            assertTrue(
                "The song library must enter from its left-edge origin",
                enteringBounds.left.value < settledBounds.left.value
            )

            composeRule.onNodeWithContentDescription("Close drawer").performClick()
            composeRule.mainClock.advanceTimeBy(96)
            val exitingBounds = composeRule.onNodeWithContentDescription("Close drawer")
                .assertExists()
                .getUnclippedBoundsInRoot()
            captureRootScreenshot("library-motion-exit.png")
            assertTrue(
                "The song library must return toward the left edge",
                exitingBounds.left.value < settledBounds.left.value
            )
            composeRule.mainClock.advanceTimeBy(240)
            composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
            composeRule.onNodeWithTag("lyricsEditor").assertIsDisplayed()
        } finally {
            composeRule.mainClock.autoAdvance = true
        }
    }

    @Test
    fun songLibraryChangesImmediatelyWhenAnimationsAreDisabled() {
        setAnimatorDurationScale(0f)
        relaunchActivity()
        openNewSong()
        composeRule.mainClock.autoAdvance = false
        try {
            composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.onNodeWithContentDescription("Close drawer").assertIsDisplayed()

            composeRule.onNodeWithContentDescription("Close drawer").performClick()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
        } finally {
            composeRule.mainClock.autoAdvance = true
        }
    }

    @Test
    fun trashNavigationObservesRemoveAnimationsWithoutRelaunch() {
        createSavedSong(title = "Reduced Motion Trash")
        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
        composeRule.onNodeWithText("Select").performClick()
        composeRule.onNodeWithContentDescription("Reduced Motion Trash", substring = true).performClick()
        composeRule.onNodeWithText("Delete 1").performClick()
        composeRule.openLibraryTrash()
        composeRule.onNodeWithText("Trash").assertIsDisplayed()

        setAnimatorDurationScale(0f)
        composeRule.waitForIdle()
        composeRule.mainClock.autoAdvance = false
        try {
            composeRule.onNodeWithContentDescription("Back to songs drawer").performClick()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.onNodeWithText("Trash").assertDoesNotExist()
        } finally {
            composeRule.mainClock.autoAdvance = true
        }
    }

    @Test
    fun songNotebookTabsKeepOneInsetAwareHeight() {
        openNewSong()
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Song Notebook").performClick()
        composeRule.waitForIdle()

        val alternatesBounds = composeRule.onNodeWithTag("songNotebookSheetContent")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        assertTrue(
            "Notebook content must remain below the status-bar edge",
            alternatesBounds.top.value > 0f
        )

        composeRule.onNodeWithText("Draft History").performClick()
        composeRule.waitForIdle()
        val historyBounds = composeRule.onNodeWithTag("songNotebookSheetContent")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        assertEquals(alternatesBounds.top.value, historyBounds.top.value, 1f)
        assertEquals(alternatesBounds.bottom.value, historyBounds.bottom.value, 1f)
    }

    @Test
    fun selectingSongReplacesEditorWithoutWaitingForDismissal() {
        createSavedSong(title = "Library Selection Test")
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java].newProject()
        }
        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
        composeRule.waitForIdle()
        composeRule.mainClock.autoAdvance = false
        try {
            composeRule.onNodeWithContentDescription("Library Selection Test", substring = true).performClick()
            composeRule.mainClock.advanceTimeByFrame()
            composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
            // The song loads from storage (after New Song's own save): wait for it in real time,
            // one frame at a time, without letting the drawer's dismissal play out first.
            var frames = 0
            while (frames < 50 && composeRule.onNodeWithTag("songTitleEditor").fetchSemanticsNode()
                    .config.getOrNull(androidx.compose.ui.semantics.SemanticsProperties.EditableText)?.text != "Library Selection Test") {
                Thread.sleep(50)
                composeRule.mainClock.advanceTimeByFrame()
                frames++
            }
            composeRule.onNodeWithTag("songTitleEditor").assertTextEquals("Library Selection Test")
        } finally {
            composeRule.mainClock.autoAdvance = true
        }
    }

    @Test
    fun editorTopBarProvidesSectionMenu() {
        composeRule.openNewSongFromLibrary()

        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithTag("sectionMenuButton")
            .assertIsDisplayed()
            .assertHasClickAction()
            .performClick()
        composeRule.onNodeWithTag("sectionMenuVerse").assertIsDisplayed().performClick()
        assertEquals(
            "[Verse]\n",
            composeRule.onNodeWithTag("lyricsEditor")
                .fetchSemanticsNode()
                .config[SemanticsProperties.EditableText]
                .text
        )
    }

    @Test
    fun longEditorTitleKeepsTopBarActionsReachable() {
        // Given
        val title = "A Very Long Song Title That Still Needs Useful Context"
        val nonEmptyLyrics = "A line that keeps Share enabled"

        // When
        composeRule.openNewSongFromLibrary()
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedEditorForTesting(title, nonEmptyLyrics)
        }
        composeRule.waitForIdle()
        composeRule.mainClock.advanceTimeBy(1_500)
        composeRule.waitForIdle()

        // Then
        val rootBounds = composeRule.onRoot().getUnclippedBoundsInRoot()
        val sectionBounds = composeRule.onNodeWithTag("songActionsMenuButton")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        assertTrue(
            "Section menu needs positive geometry",
            sectionBounds.right.value > sectionBounds.left.value &&
                sectionBounds.bottom.value > sectionBounds.top.value
        )
        val savedBounds = composeRule.onNodeWithContentDescription("Saved")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        assertTrue(
            "Saved status must have positive geometry",
            savedBounds.right.value > savedBounds.left.value &&
                savedBounds.bottom.value > savedBounds.top.value
        )
        assertTrue(
            "Saved status must remain inside the root",
            savedBounds.left.value >= rootBounds.left.value &&
                savedBounds.top.value >= rootBounds.top.value &&
                savedBounds.right.value <= rootBounds.right.value &&
                savedBounds.bottom.value <= rootBounds.bottom.value
        )
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Export")
            .assertIsDisplayed()
            .assertHasClickAction()
        composeRule.onNodeWithText("Settings")
            .assertIsDisplayed()
            .assertHasClickAction()
            .performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()
        composeRule.onNodeWithText("Syllable Guide").performScrollTo().assertIsOn()
        composeRule.onNodeWithText("Rhyme Families").performScrollTo().assertIsOn()
        composeRule.onNodeWithContentDescription("Rhyme Families help").performScrollTo().performClick()
        composeRule.onNodeWithText(
            "Colors matching rhyme sounds throughout the current lyric. " +
                "Each color represents one rhyme family; this does not change generated suggestions."
        ).assertIsDisplayed()
    }

    @Test
    fun sectionMenuRemainsReachableAfterEditorScroll() {
        composeRule.openNewSongFromLibrary()
        val longLyrics = (1..60).joinToString("\n") { line -> "Lyric line $line" }
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedEditorForTesting("Long Song", longLyrics)
        }
        composeRule.waitForIdle()

        composeRule.onNodeWithTag("editorScrollContainer").performTouchInput { swipeUp() }

        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithTag("sectionMenuButton")
            .assertIsDisplayed()
            .assertHasClickAction()
            .performClick()
        composeRule.onNodeWithTag("sectionMenuBridge").assertIsDisplayed()
    }

    @Test
    fun songLibraryOpensSavedSongAndBothEditorBackActionsReturn() {
        val title = "Library round trip ${System.nanoTime()}"
        createSavedSong(title)

        scenario!!.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        composeRule.waitUntil(5_000) {
            composeRule.onAllNodesWithContentDescription("New").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
        composeRule.onNodeWithContentDescription(title).assertIsDisplayed().performClick()
        composeRule.waitUntil(5_000) {
            composeRule.onAllNodesWithTag("songTitleEditor").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithTag("songTitleEditor").assertTextEquals(title)

        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Back to Song Library").performClick()
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
        composeRule.onNodeWithContentDescription(title).assertIsDisplayed()
        composeRule.onNodeWithTag("songTitleEditor").assertDoesNotExist()
    }

    @Test
    fun startScreenBackClosesLibraryControlsBeforeLeaving() {
        fun back() = scenario!!.onActivity { it.onBackPressedDispatcher.onBackPressed() }

        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
        composeRule.onNodeWithContentDescription("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").assertIsDisplayed()
        back()
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("New").performClick()
        composeRule.onNodeWithContentDescription("Template").assertIsDisplayed()
        back()
        composeRule.onNodeWithContentDescription("Template").assertDoesNotExist()
        composeRule.onNodeWithContentDescription("New").assertIsDisplayed()

        composeRule.openLibraryTrash()
        composeRule.onNodeWithText("Trash").assertIsDisplayed()
        back()
        composeRule.onNodeWithText("Trash").assertDoesNotExist()
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()

        composeRule.onNodeWithText("Select").performClick()
        composeRule.onNodeWithText("Select songs").assertIsDisplayed()
        back()
        composeRule.onNodeWithText("Select songs").assertDoesNotExist()

        composeRule.onNodeWithText("Search songs").performTextInput("test query")
        composeRule.onNodeWithContentDescription("Clear search").assertIsDisplayed()
        back()
        composeRule.onNodeWithContentDescription("Clear search").assertDoesNotExist()
        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
    }

    @Test
    fun songLibraryActionsRemainHittableAtLargeFontScale() {
        setFontScale(2.0f)
        relaunchActivity()

        composeRule.onNodeWithText("Song Library").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close drawer").assertDoesNotExist()
        composeRule.onNodeWithContentDescription("Settings").assertIsDisplayed().assertHasClickAction()
        composeRule.onNodeWithContentDescription("New").assertIsDisplayed().performClick()
        listOf("New Song", "Import Song", "Template", "One Liners").forEach { action ->
            composeRule.onNodeWithContentDescription(action).assertIsDisplayed().assertHasClickAction()
        }
    }

    @Test
    fun undoRedoButtonsRestoreLyrics() {
        // Given
        composeRule.openNewSongFromLibrary()
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        val undoButton = composeRule.onNodeWithTag("undoLyricsButton")
        val redoButton = composeRule.onNodeWithTag("redoLyricsButton")
        undoButton.assertIsNotEnabled()
        redoButton.assertIsNotEnabled()

        // When
        editor.performClick().performTextInput("first line")
        undoButton.assertIsEnabled().performClick()

        // Then
        assertEquals(
            "",
            editor.fetchSemanticsNode().config[SemanticsProperties.EditableText].text
        )
        redoButton.assertIsEnabled()

        // When
        redoButton.performClick()

        // Then
        editor.assertTextEquals("first line")
        captureRootScreenshot("undo-redo-phone.png")
    }

    @Test
    fun editorActionsStayGroupedAtTheRightEdge() {
        composeRule.openNewSongFromLibrary()

        val rootBounds = composeRule.onRoot().getUnclippedBoundsInRoot()
        val unBlockBounds = composeRule.onNodeWithTag("unBlockAction")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val micBounds = composeRule.onNodeWithContentDescription("Voice memos")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val rightInset = rootBounds.right.value - micBounds.right.value
        val unBlockCenter = (unBlockBounds.left.value + unBlockBounds.right.value) / 2f
        val rootCenter = (rootBounds.left.value + rootBounds.right.value) / 2f

        assertTrue(
            "The mic should keep the editor's 21dp right-edge inset",
            kotlin.math.abs(rightInset - DesignTokens.Rhythm.standard.value) <= 1f
        )
        assertTrue("UnBlock should sit on the right half of the editor", unBlockCenter > rootCenter)
    }

    @Test
    fun lyricViewportExtendsBehindFloatingChromeAndLastLineScrollsClear() {
        openNewSong()

        val lyrics = (1..40).joinToString("\n") { line ->
            if (line == 40) "Final lyric line stays clear" else "Floating viewport test line $line"
        }
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput(lyrics)
        composeRule.runOnIdle {
            scenario?.onActivity { activity ->
                activity.window?.decorView?.clearFocus()
            }
        }
        composeRule.waitUntil(timeoutMillis = 3_000) { imeBottomPx() == 0 }

        val viewportBounds = composeRule.onNodeWithTag("editorScrollContainer")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val unBlockBounds = composeRule.onNodeWithTag("unBlockAction")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()

        assertTrue(
            "The lyric scroll viewport must extend behind the floating UnBlock button with no opaque band",
            viewportBounds.bottom.value > unBlockBounds.top.value
        )

        repeat(4) {
            composeRule.onNodeWithTag("editorScrollContainer").performTouchInput { swipeUp() }
        }
        val editorBottomAfterScroll = editor.getUnclippedBoundsInRoot().bottom.value
        assertTrue(
            "Scrolling to the bottom must bring the last lyric line clear above UnBlock",
            editorBottomAfterScroll <= unBlockBounds.top.value
        )
    }

    @Test
    fun focusModeKeepsLyricViewportAboveKeyboard() {
        openNewSong()
        composeRule.onNodeWithTag("lyricsEditor")
            .performClick()
            .performTextInput("first line\nsecond line\nthird line")
        composeRule.waitUntil(timeoutMillis = 3_000) { imeBottomPx() > 0 }

        composeRule.onNodeWithTag("focusWritingToggle").performClick()
        composeRule.onNodeWithTag("unBlockAction").assertDoesNotExist()
        composeRule.onNodeWithTag("focusWritingToggle").performClick()
        composeRule.onNodeWithTag("unBlockAction").assertIsDisplayed()
        composeRule.onNodeWithTag("focusWritingToggle").performClick()
        composeRule.onNodeWithTag("unBlockAction").assertDoesNotExist()
        assertTrue("The keyboard must stay open across the Focus toggle sequence", imeBottomPx() > 0)

        val viewportBounds = composeRule.onNodeWithTag("editorScrollContainer")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val keyboardTop = decorHeightPx() - imeBottomPx()
        assertTrue(
            "Focus mode must keep the lyric viewport above the keyboard",
            viewportBounds.bottom.value <= keyboardTop
        )
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun longLyricsStayAboveUnBlockAndKeyboard() {
        openNewSong()
        val lyrics = (1..24).joinToString("\n") { line ->
            "Synthetic lyric context line $line"
        }
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput(lyrics)
        editor.performTextInputSelection(TextRange(lyrics.length))
        composeRule.waitUntil(timeoutMillis = 3_000) { imeBottomPx() > 0 }

        val viewportBounds = composeRule.onNodeWithTag("editorScrollContainer")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val unBlockBounds = composeRule.onNodeWithTag("unBlockAction")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val keyboardTop = decorHeightPx() - imeBottomPx()
        assertTrue(
            "The lyric viewport must extend behind UnBlock above the keyboard",
            viewportBounds.bottom.value > unBlockBounds.top.value
        )
        assertTrue(
            "The lyric viewport must stop above the keyboard",
            viewportBounds.bottom.value <= keyboardTop
        )
        assertTrue(
            "UnBlock must remain above the keyboard",
            unBlockBounds.bottom.value <= keyboardTop
        )
        captureRootScreenshot("editor-long-keyboard.png")
    }

    @Test
    fun lyricStatsSitBelowTheEditableTitle() {
        composeRule.openNewSongFromLibrary()

        val topBarSection = composeRule.onNodeWithTag("songActionsMenuButton")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val title = composeRule.onNodeWithTag("songTitleEditor")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot()
        val stats = composeRule.onNodeWithTag("editorStats")
            .assertTextEquals("0w · 0s")
            .getUnclippedBoundsInRoot()

        assertTrue(
            "Stats must leave the top-bar action cluster",
            stats.top.value > topBarSection.bottom.value
        )
        assertTrue(
            "Stats must follow the editable title",
            stats.top.value >= title.bottom.value
        )
    }

    @Test
    fun movingSongToTrashShowsFullPageTrashBinAndRestoreActions() {
        createSavedSong(title = "UI Trash Song")

        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
        composeRule.onNodeWithText("Select").performClick()
        composeRule.onNodeWithContentDescription("UI Trash Song", substring = true).performClick()
        composeRule.onNodeWithText("Delete 1").performClick()
        // The snackbar follows the stored move, which Compose idling does not wait for.
        composeRule.waitUntil(timeoutMillis = 5_000) {
            composeRule.onAllNodesWithText("UI Trash Song deleted").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.openLibraryTrash()

        composeRule.onNodeWithText("Trash").assertIsDisplayed()
        composeRule.onNodeWithText("UI Trash Song").assertIsDisplayed()
        // The header states the retention rule; each row carries its own countdown.
        composeRule.onNodeWithText("Deleted songs stay here for 30 days.").assertIsDisplayed()
        composeRule.onNode(hasText("30 days left", substring = true)).assertDoesNotExist()
        composeRule.onNode(hasText("Deletes in 30 days", substring = true)).assertIsDisplayed()

        val trashSelection = composeRule.onNodeWithText("UI Trash Song")
        val semantics = trashSelection.fetchSemanticsNode().config
        assertEquals(Role.Checkbox, semantics[SemanticsProperties.Role])
        assertEquals(ToggleableState.Off, semantics[SemanticsProperties.ToggleableState])
        trashSelection.assertIsOff().performClick().assertIsOn()
        composeRule.onNodeWithText("Restore").assertIsEnabled()
        composeRule.onNodeWithText("Delete Forever").assertIsEnabled()
    }

    @Test
    fun editorSettingsSwitchesExposeAccessibleNames() {
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()

        listOf(
            "Syllable Guide",
            "Rhyme Families",
            "Whole Song Context",
            "Stress + IPA",
            "Highlight Suggestion Rhymes",
            "Beat Grid"
        ).forEach { label ->
            composeRule.onNodeWithText(label).assertExists()
        }
        composeRule.onNodeWithContentDescription("Rhyme Families help").performScrollTo().performClick()
        composeRule.onNodeWithText(
            "Colors matching rhyme sounds throughout the current lyric. " +
                "Each color represents one rhyme family; this does not change generated suggestions."
        ).assertIsDisplayed()
    }

    @Test
    fun trashSelectorsExposeCheckboxSemanticsAndSingleEntryNode() {
        val title = "UI Semantics ${System.currentTimeMillis()}"
        createSavedSong(title)

        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
        assertEquals(
            1,
            composeRule.onAllNodesWithContentDescription(
                "Recordings and Trash",
                useUnmergedTree = true
            ).fetchSemanticsNodes().size
        )
        composeRule.onNodeWithText("Select").performClick()
        composeRule.onNodeWithContentDescription("$title", substring = true).performClick()
        composeRule.onNodeWithText("Delete 1").performClick()
        composeRule.onNodeWithText("$title deleted").assertIsDisplayed()
        composeRule.openLibraryTrash()
        composeRule.waitUntil(timeoutMillis = 3_000) {
            composeRule.onAllNodesWithText(title).fetchSemanticsNodes().isNotEmpty()
        }

        val selector = composeRule.onNodeWithText(title)
        val before = selector.fetchSemanticsNode().config
        assertEquals(Role.Checkbox, before[SemanticsProperties.Role])
        assertEquals(ToggleableState.Off, before[SemanticsProperties.ToggleableState])
        selector.assertIsOff().performClick().assertIsOn()
    }

    @Test
    fun drawerExposesSeparateClearAndCloseActions() {
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()

        composeRule.onNodeWithContentDescription("Close drawer").assertExists()
        composeRule.onNodeWithText("Search songs").performTextInput("UI")
        composeRule.onNodeWithContentDescription("Clear search").assertExists()
        composeRule.onNodeWithContentDescription("Close drawer").assertExists()

        composeRule.onNodeWithContentDescription("Clear search").performClick()
        composeRule.onNodeWithContentDescription("New").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close drawer").performClick()
        composeRule.onNodeWithContentDescription("Open songs drawer").assertIsDisplayed()
    }

    @Test
    fun assistantExposesExplicitCloseAction() {
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithText("UnBlock").performClick()

        composeRule.onNodeWithContentDescription("Close assistant").assertIsDisplayed().performClick()
        composeRule.onNodeWithTag("unBlockAction").assertIsDisplayed()
    }

    @Test
    fun assistantSheetFlingDismissesWhileSlowShortDragSettlesBack() {
        composeRule.openNewSongFromLibrary()
        composeRule.onNodeWithText("UnBlock").performClick()
        // A quarter of the screen: well short of the half-travel dismiss threshold.
        val travel = composeRule.onRoot().fetchSemanticsNode().size.height * 0.25f
        val restingTop = composeRule.onNodeWithContentDescription("Close assistant").getUnclippedBoundsInRoot().top

        composeRule.onNodeWithContentDescription("Close assistant").performTouchInput {
            swipe(center, center + Offset(0f, travel), durationMillis = 2_000)
        }
        composeRule.waitForIdle()
        // Settled back to rest, not stopped at the release point.
        val settledTop = composeRule.onNodeWithContentDescription("Close assistant")
            .assertIsDisplayed()
            .getUnclippedBoundsInRoot().top
        assertTrue("Sheet must settle back: $restingTop -> $settledTop", kotlin.math.abs((settledTop - restingTop).value) < 1f)

        // The same distance at a medium flick (~750 dp/s): the projection stays short, the velocity threshold dismisses.
        val mediumFlickMillis = (travel / composeRule.density.density / 750f * 1_000f).toLong()
        composeRule.onNodeWithContentDescription("Close assistant").performTouchInput {
            swipe(center, center + Offset(0f, travel), durationMillis = mediumFlickMillis)
        }
        composeRule.waitForIdle()
        composeRule.onNodeWithContentDescription("Close assistant").assertDoesNotExist()

        // The same distance flung fast: the projected release passes the threshold.
        composeRule.onNodeWithText("UnBlock").performClick()
        composeRule.onNodeWithContentDescription("Close assistant").performTouchInput {
            swipe(center, center + Offset(0f, travel), durationMillis = 60)
        }
        composeRule.waitForIdle()
        composeRule.onNodeWithContentDescription("Close assistant").assertDoesNotExist()
        composeRule.onNodeWithTag("unBlockAction").assertIsDisplayed()
    }

    @Test
    fun stressAndIpaToggleRendersProsodyPreviewInAssistant() {
        // Stress + IPA lives in Settings → Editor & Analysis.
        // Enable it there first, then open the assistant panel to verify prosody renders.
        openNewSong()
        composeRule.onNodeWithTag("lyricsEditor").performClick()
        // One lyric line: the next line is the second "A" of AABB, so the target line is "yellow music".
        composeRule.onNodeWithTag("lyricsEditor").performTextInput("[Verse]\nyellow music")

        // Open Settings and navigate to Editor & Analysis.
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()

        // Enable Stress + IPA.
        composeRule.onNodeWithText("Stress + IPA").performScrollTo().performClick()

        // Dismiss Settings.
        composeRule.onNodeWithContentDescription("Close").performClick()

        // Now open the assistant panel and verify prosody preview is rendered.
        composeRule.onNodeWithText("UnBlock").performClick()
        composeRule.onNodeWithText("ˈDA da | ˈDA da").performScrollTo().assertIsDisplayed()
        composeRule.onNode(hasText("jɛloʊ", substring = true)).performScrollTo().assertIsDisplayed()
    }

    @Test
    fun assistantStopCancelsSuggestionRequest() {
        assumeTrue(
            "Skipping assistant cancellation gate: android/local.properties has no geminiTestKey.",
            BuildConfig.GEMINI_TEST_KEY.isNotBlank()
        )
        openNewSong()
        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput("[Verse]\nyellow music\nfollow music")

        composeRule.onNodeWithText("UnBlock").performClick()
        composeRule.onNodeWithText("Suggest Next Line").performScrollTo().performClick()
        composeRule.waitUntil(timeoutMillis = 5_000) {
            composeRule.onAllNodesWithText("Stop").fetchSemanticsNodes().isNotEmpty()
        }

        composeRule.onNodeWithText("Stop").performClick()

        composeRule.onNodeWithText("Suggest Next Line").performScrollTo().assertIsDisplayed()
    }

    @Test
    fun assistantOfflineFailureShowsConnectionMessage() {
        assumeTrue(
            "Skipping offline provider gate: android/local.properties has no geminiTestKey.",
            BuildConfig.GEMINI_TEST_KEY.isNotBlank()
        )
        setEmulatorNetworkEnabled(false)
        try {
            openNewSong()
            composeRule.onNodeWithTag("lyricsEditor").performClick()
            composeRule.onNodeWithTag("lyricsEditor").performTextInput("[Verse]\nyellow music\nfollow music")

            composeRule.onNodeWithText("UnBlock").performClick()
            composeRule.onNodeWithText("Suggest Next Line").performScrollTo().performClick()

            composeRule.waitUntil(timeoutMillis = 45_000) {
                composeRule.onAllNodesWithText("Provider request failed — check your connection and try again.")
                    .fetchSemanticsNodes()
                    .isNotEmpty()
            }
            composeRule.onNodeWithText("Suggest Next Line").performScrollTo().assertIsDisplayed()
        } finally {
            setEmulatorNetworkEnabled(true)
        }
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun selectedRewriteDockPreservesNativeSelectionAndRootSafe() {
        composeRule.openNewSongFromLibrary()

        val lyrics = (1..20).joinToString("\n") { line ->
            "Testing selected rewrite placement line $line"
        }
        val selectionStart = lyrics.indexOf("line 20")
        val selectionEnd = selectionStart + "line 20".length

        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(
            TextRange(selectionStart, selectionEnd)
        )

        composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        val fieldSelection = composeRule.onNodeWithTag("lyricsEditor")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.TextSelectionRange)
        assertTrue(
            "Native text selection must stay expanded so both selection handles remain available",
            fieldSelection != null &&
                !fieldSelection.collapsed &&
                fieldSelection.start == selectionStart &&
                fieldSelection.end == selectionEnd
        )
        val rewriteBounds = composeRule.onNodeWithTag("rewriteChipBar").getUnclippedBoundsInRoot()
        val rootBounds = composeRule.onRoot().getUnclippedBoundsInRoot()
        assertTrue("Rewrite dock must stay within the visible root", rewriteBounds.bottom <= rootBounds.bottom)

        // The swipe-to-collapse-keyboard NestedScrollConnection gates on the IME
        // being visible, which doesn't happen in instrumented Compose tests
        // (performTextInput bypasses the soft keyboard). Manual QA covers it.
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun rewriteChipBarReplacesFloatingActionsUntilSelectionClears() {
        composeRule.openNewSongFromLibrary()

        val lyrics = "The harbor lights are burning low"
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput(lyrics)
        composeRule.onNodeWithTag("unBlockAction").assertIsDisplayed()
        composeRule.onNodeWithTag("micButton").assertIsDisplayed()

        editor.performTextInputSelection(TextRange(4, 10))
        composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        composeRule.onNodeWithTag("unBlockAction").assertDoesNotExist()
        composeRule.onNodeWithTag("micButton").assertDoesNotExist()

        editor.performTextInputSelection(TextRange(lyrics.length))
        composeRule.onNodeWithTag("rewriteChipBar").assertDoesNotExist()
        composeRule.onNodeWithTag("unBlockAction").assertIsDisplayed()
        composeRule.onNodeWithTag("micButton").assertIsDisplayed()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun selectionInAScrolledSongKeepsKeyboardUntilTheEditorIsDragged() {
        openNewSong()
        val lyrics = (1..14).joinToString("\n") { line -> "line $line goes here" }
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput(lyrics)
        composeRule.waitUntil(timeoutMillis = 3_000) { imeBottomPx() > 0 }

        // The chip bar takes the floating actions' place and the editor brings the selection into
        // view; that scroll is not a drag and must not collapse the keyboard.
        val start = lyrics.indexOf("goes here\nline 7")
        val selection = TextRange(start, start + "goes".length)
        editor.performTextInputSelection(selection)
        composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        composeRule.waitForIdle()
        assertTrue("The lyrics must keep focus after a selection", lyricsEditorFocused())
        assertEquals(
            selection,
            editor.fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextSelectionRange)
        )

        // From mid-page: the top edge of the page lies under the top bar, which takes the touch.
        composeRule.onNodeWithTag("editorScrollContainer").performTouchInput { swipeDown(startY = centerY) }
        composeRule.waitUntil(timeoutMillis = 3_000) { !lyricsEditorFocused() }
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun singleWordSelectionShowsRewriteChipWithLookupIntoInspector() {
        composeRule.openNewSongFromLibrary()

        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput("Yellow mellow fellow")
        // Select just the single word "Yellow".
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(TextRange(0, 6))

        // A single-word selection raises the punch-up/rewrite chip together with
        // the leading look-up (magnifying glass) button.
        composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        composeRule.onNodeWithTag("inspectAction").assertIsDisplayed()
        captureRootScreenshot("rewrite-chip-single-word.png")

        // Tapping look-up opens the Word Inspector sheet.
        composeRule.onNodeWithTag("inspectAction").performClick()
        composeRule.onNodeWithTag("wordInspectorSheet").assertIsDisplayed()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun rewriteActionsOpenReviewBarAndCancelBackToChipBar() {
        // On-device rewrites: a cloud provider left selected would ask for sharing consent first.
        // Pinned once loading has applied the stored choice, and that choice is put back afterwards.
        lateinit var vm: MainViewModel
        scenario?.onActivity { vm = ViewModelProvider(it)[MainViewModel::class.java] }
        composeRule.waitUntil(timeoutMillis = 10_000) { vm.aiSettingsLoaded }
        val repo = ProjectRepository(InstrumentationRegistry.getInstrumentation().targetContext)
        val providerBefore = runBlocking { repo.selectedProviderFlow.first() }
        val modelBefore = runBlocking { repo.modelIdFlow.first() }
        composeRule.runOnIdle { vm.saveProvider(AIProvider.LOCAL) }
        try {
            composeRule.openNewSongFromLibrary()

            val lyrics = "yellow music\nfollow music"
            val selection = TextRange(0, "yellow music".length)
            composeRule.onNodeWithTag("lyricsEditor").performClick()
            composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)
            composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(selection)

            listOf("Rephrase", "Harder Rhyme", "Punch Up").forEach { action ->
                composeRule.onNodeWithText(action).performScrollTo().assertIsDisplayed().performClick()
                composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
                if (action == "Punch Up") {
                    captureRootScreenshot("rewrite-review-punch-up.png")
                }
                composeRule.onNode(hasText("Cancel") and hasAnyAncestor(hasTestTag("inlineRewriteReviewBar"))).performClick()
                composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
            }
        } finally {
            try {
                // The pin's own writes land first, so the restore is the last word.
                composeRule.waitUntil(timeoutMillis = 5_000) {
                    runBlocking { repo.selectedProviderFlow.first() == AIProvider.LOCAL.name && repo.modelIdFlow.first() == vm.selectedModel.id }
                }
            } finally {
                // Closing the Activity clears the ViewModel, so a write still in flight after a
                // timed-out wait cannot land on top of the restore.
                scenario?.close()
                scenario = null
                runBlocking {
                    repo.saveSelectedProvider(providerBefore)
                    repo.saveModelId(modelBefore)
                }
            }
        }
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun liveGemini35FlashSelectedRewriteActionsReachReviewPreview() {
        verifyLiveGeminiSelectedRewriteActions(AIModel.GEMINI_35_FLASH)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun liveGemini31ProSelectedRewriteActionsReachReviewPreview() {
        verifyLiveGeminiSelectedRewriteActions(AIModel.GEMINI_31_PRO)
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun harderRhymeSingleWordPreviewRejectsReality() {
        composeRule.openNewSongFromLibrary()

        val lyrics = """
            We're lost
            We don't even know what's real
            We're lost
            We go with what we feel
        """.trimIndent()
        val selectionStart = lyrics.indexOf("real")
        val selection = TextRange(selectionStart, selectionStart + "real".length)

        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(selection)

        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedRewritePreviewForTesting(
                    action = RewriteAction.HARDER_RHYME,
                    range = selection,
                    original = "real",
                    preview = "feel"
                )
        }

        composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
        assertTrue(
            "Harder Rhyme preview must not show the rejected E2B expansion",
            composeRule.onAllNodesWithText("reality", substring = true).fetchSemanticsNodes().isEmpty()
        )
        composeRule.onNode(hasText("feel", substring = true)).assertIsDisplayed()
        captureRootScreenshot("harder-rhyme-real-feel-preview.png")
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun rewriteLoadingShowsMotionOverSelection() {
        composeRule.openNewSongFromLibrary()

        val lyrics = """
            [Verse]
            yellow music
            follow music
        """.trimIndent()
        val selectedText = "yellow music"
        val selectionStart = lyrics.indexOf(selectedText)
        val selection = TextRange(selectionStart, selectionStart + selectedText.length)

        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(selection)
        composeRule.mainClock.autoAdvance = false

        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedRewriteLoadingForTesting(
                    action = RewriteAction.PUNCH_UP,
                    range = selection,
                    original = selectedText
                )
        }

        composeRule.mainClock.advanceTimeBy(600)
        composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
        composeRule.onNodeWithTag("lyricsEditor").assertIsDisplayed()
        val editorBounds = composeRule.onNodeWithTag("lyricsEditor").getUnclippedBoundsInRoot()
        captureRootScreenshot("rewrite-loading-${BuildConfig.REWRITE_MOTION_STYLE}-start.png")

        composeRule.mainClock.advanceTimeBy(300)
        captureRootScreenshot("rewrite-loading-${BuildConfig.REWRITE_MOTION_STYLE}.png")

        composeRule.mainClock.advanceTimeBy(300)
        assertEquals(editorBounds, composeRule.onNodeWithTag("lyricsEditor").getUnclippedBoundsInRoot())
        captureRootScreenshot("rewrite-loading-${BuildConfig.REWRITE_MOTION_STYLE}-loop-end.png")
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun harderRhymeReportedExamplesRenderSafePreviewAndRefusal() {
        composeRule.openNewSongFromLibrary()

        val lyrics = """
            In the land of make believe
            Where we claim to be free
            Hypnotized by TVs
            Personalized social feeds

            Cold corporate walls
            Birds chirping in phone calls
        """.trimIndent()
        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)

        val wallsStart = lyrics.indexOf("walls")
        val wallsRange = TextRange(wallsStart, wallsStart + "walls".length)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(wallsRange)
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedRewritePreviewForTesting(
                    action = RewriteAction.HARDER_RHYME,
                    range = wallsRange,
                    original = "walls",
                    preview = "calls"
                )
        }

        composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
        composeRule.onNode(hasText("calls", substring = true)).assertIsDisplayed()
        captureRootScreenshot("harder-rhyme-walls-calls-preview.png")

        composeRule.onNodeWithText("Cancel").performClick()
        val callsStart = lyrics.indexOf("calls")
        val callsRange = TextRange(callsStart, callsStart + "calls".length)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(callsRange)
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedRewriteErrorForTesting(
                    action = RewriteAction.HARDER_RHYME,
                    range = callsRange,
                    original = "calls",
                    error = "No safe rhyme. Select the line."
                )
        }

        composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
        composeRule.onNode(hasText("No safe rhyme", substring = true)).assertIsDisplayed()
        captureRootScreenshot("harder-rhyme-no-safe-single-word.png")
    }

    @OptIn(ExperimentalTestApi::class)
    private fun verifyLiveGeminiSelectedRewriteActions(model: AIModel) {
        assumeTrue(
            "Skipping live Gemini UI rewrite gate: android/local.properties has no geminiTestKey.",
            BuildConfig.GEMINI_TEST_KEY.isNotBlank()
        )

        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java].run {
                saveProvider(AIProvider.GEMINI)
                saveModel(model)
            }
        }

        composeRule.openNewSongFromLibrary()

        val lyrics = "yellow music\nfollow music"
        val selection = TextRange(0, "yellow music".length)
        composeRule.onNodeWithTag("lyricsEditor").performClick()
        composeRule.onNodeWithTag("lyricsEditor").performTextInput(lyrics)
        composeRule.onNodeWithTag("lyricsEditor").performTextInputSelection(selection)
        composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        captureRootScreenshot("live-gemini-${model.screenshotSlug()}-rewrite-chip.png")

        listOf(RewriteAction.REPHRASE, RewriteAction.HARDER_RHYME, RewriteAction.PUNCH_UP).forEach { action ->
            composeRule.onNodeWithText(action.label).performScrollTo().assertIsDisplayed().performClick()
            composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()
            composeRule.waitUntil(timeoutMillis = 120_000) {
                composeRule.onAllNodesWithText("Previewing ${action.label}", substring = true)
                    .fetchSemanticsNodes().isNotEmpty() ||
                    composeRule.onAllNodesWithText("Provider", substring = true)
                        .fetchSemanticsNodes().isNotEmpty()
            }
            val providerErrors = composeRule.onAllNodesWithText("Provider", substring = true)
                .fetchSemanticsNodes()
            assertTrue(
                "Live Gemini selected rewrite produced a provider error for ${model.id} ${action.label}",
                providerErrors.isEmpty()
            )
            captureRootScreenshot("live-gemini-${model.screenshotSlug()}-${action.name.lowercase()}-preview.png")
            composeRule.onNodeWithText("Cancel").performClick()
            composeRule.onNodeWithTag("rewriteChipBar").assertIsDisplayed()
        }
    }

    private fun captureRootScreenshot(name: String) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val uniqueName = name.substringBeforeLast('.') +
            "-${System.currentTimeMillis()}." +
            name.substringAfterLast('.')
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, uniqueName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/RhymeAI-Test")
        }
        val uri = context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: error("Could not create screenshot media row for $uniqueName")
        context.contentResolver.openOutputStream(uri).use { output ->
            requireNotNull(output) { "Could not open screenshot output stream for $uniqueName" }
            composeRule.onRoot().captureToImage().asAndroidBitmap()
                .compress(android.graphics.Bitmap.CompressFormat.PNG, 100, output)
        }
        println("SCREENSHOT_PATH /sdcard/Pictures/RhymeAI-Test/$uniqueName")
    }

    private fun AIModel.screenshotSlug(): String =
        id.replace(Regex("[^A-Za-z0-9_-]"), "_")

    private fun lyricsEditorFocused(): Boolean {
        return composeRule.onNodeWithTag("lyricsEditor")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Focused) == true
    }

    private fun createSavedSong(title: String) {
        openNewSong()
        composeRule.onNodeWithTag("songTitleEditor").performTextInput(title)
        composeRule.waitUntil(timeoutMillis = 3_000) {
            var projectSaved = false
            scenario?.onActivity { activity ->
                projectSaved = ViewModelProvider(activity)[MainViewModel::class.java]
                    .projects
                    .any { it.title == title }
            }
            projectSaved
        }
    }

    private fun openNewSong() {
        composeRule.openNewSongFromLibrary()
        composeRule.waitUntil(timeoutMillis = 5_000) {
            composeRule.onAllNodesWithTag("lyricsEditor").fetchSemanticsNodes().isNotEmpty()
        }
        // New Song focuses the title and raises the keyboard; measure once the actions have settled above it.
        var last = composeRule.onNodeWithTag("unBlockAction").getUnclippedBoundsInRoot()
        var stableFrames = 0
        val deadline = System.currentTimeMillis() + 3_000
        while (stableFrames < 3 && System.currentTimeMillis() < deadline) {
            Thread.sleep(50)
            val now = composeRule.onNodeWithTag("unBlockAction").getUnclippedBoundsInRoot()
            stableFrames = if (now == last) stableFrames + 1 else 0
            last = now
        }
    }

    private fun setEmulatorNetworkEnabled(enabled: Boolean) {
        if (enabled) {
            shell("cmd connectivity airplane-mode disable")
            shell("svc wifi enable")
            shell("svc data enable")
        } else {
            shell("svc wifi disable")
            shell("svc data disable")
            shell("cmd connectivity airplane-mode enable")
        }
    }

    private fun setFontScale(scale: Float) {
        check(previousFontScale == null) { "Font scale was already changed by this test" }
        previousFontScale = shell("settings get system font_scale").trim()
        shell("settings put system font_scale $scale")
    }

    private fun restoreFontScale() {
        val previous = previousFontScale ?: return
        if (previous == "null") {
            shell("settings delete system font_scale")
        } else {
            shell("settings put system font_scale $previous")
        }
        previousFontScale = null
    }

    private fun setAnimatorDurationScale(scale: Float) {
        check(previousAnimatorDurationScale == null) {
            "Animator duration scale was already changed by this test"
        }
        previousAnimatorDurationScale = shell("settings get global animator_duration_scale").trim()
        shell("settings put global animator_duration_scale $scale")
    }

    private fun restoreAnimatorDurationScale() {
        val previous = previousAnimatorDurationScale ?: return
        if (previous == "null") {
            shell("settings delete global animator_duration_scale")
        } else {
            shell("settings put global animator_duration_scale $previous")
        }
        previousAnimatorDurationScale = null
    }

    private fun relaunchActivity() {
        scenario?.close()
        scenario = ActivityScenario.launch(MainActivity::class.java)
        composeRule.waitForIdle()
    }

    private fun imeBottomPx(): Int {
        var bottom = 0
        scenario?.onActivity { activity ->
            bottom = ViewCompat.getRootWindowInsets(activity.window.decorView)
                ?.getInsets(WindowInsetsCompat.Type.ime())
                ?.bottom ?: 0
        }
        return bottom
    }

    private fun decorHeightPx(): Int {
        var height = 0
        scenario?.onActivity { activity -> height = activity.window.decorView.height }
        return height
    }

    private fun shell(command: String): String {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        return ParcelFileDescriptor.AutoCloseInputStream(automation.executeShellCommand(command)).use {
            it.readBytes().toString(Charsets.UTF_8)
        }
    }
}
