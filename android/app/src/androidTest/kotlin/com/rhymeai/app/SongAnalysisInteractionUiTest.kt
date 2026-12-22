package com.rhymeai.app

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertContentDescriptionContains
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextRange
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.rhymeai.app.data.model.AppAppearance
import com.rhymeai.app.data.model.RewriteAction
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SongAnalysisInteractionUiTest {
    @get:Rule
    val composeRule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null

    @Before
    fun setUp() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        composeRule.waitForIdle()
        if (composeRule.onAllNodesWithText("Song Library").fetchSemanticsNodes().isNotEmpty()) {
            composeRule.openNewSongFromLibrary()
            // New Song saves first and clears the editor when the save lands, then opens the
            // editor; seeding before that lets the late clear wipe the fixture and its preview.
            composeRule.waitUntil(10_000) { composeRule.onAllNodesWithTag("songActionsMenuButton").fetchSemanticsNodes().isNotEmpty() }
        }
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java].apply {
                setAppAppearance(AppAppearance.INK)
                seedEditorForTesting(
                    title = "Analysis Interaction Fixture",
                    lyrics = TEST_LYRICS,
                    selection = TextRange(cursorInSecondLine())
                )
                saveUseWholeSongContext(false)
                isStressPreviewEnabled = false
                isHighlightEnabled = true
                isSyllableColoringEnabled = true
                isRhymeHighlightEnabled = false
                isBeatGridEnabled = false
            }
        }
    }

    @After
    fun tearDown() {
        scenario?.close()
        scenario = null
    }

    @Test
    fun creatingNewSongClearsAnActiveRewritePreview() {
        val start = TEST_LYRICS.indexOf("lanterns")
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java]
                .seedRewritePreviewForTesting(
                    action = RewriteAction.REPHRASE,
                    range = TextRange(start, start + "lanterns".length),
                    original = "lanterns",
                    preview = "headlights"
                )
        }
        composeRule.onNodeWithTag("inlineRewriteReviewBar").assertIsDisplayed()

        composeRule.onNodeWithContentDescription("Open songs drawer").performClick()
        composeRule.chooseLibraryAction("New Song")

        // New Song saves the current draft first, then clears the editor (and the preview) once
        // that save lands; wait for it rather than checking at an arbitrary instant.
        composeRule.waitUntil(10_000) {
            composeRule.onAllNodesWithText("Previewing Rephrase", substring = true).fetchSemanticsNodes().isEmpty()
        }
        composeRule.onNodeWithTag("lyricsEditor").assertIsDisplayed()
    }

    @Test
    fun settingsSeparateLyricToolsFromAssistantToolsAndLabelTapTogglesTheGuide() {
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()

        val settingsPage = composeRule.onNodeWithContentDescription("Settings page")
            .assertIsDisplayed()
            .fetchSemanticsNode()
            .config
        check(settingsPage[SemanticsProperties.PaneTitle] == "Settings")
        check(settingsPage.getOrNull(SemanticsActions.OnClick) == null)
        check(composeRule.onNodeWithText("Lyrics").fetchSemanticsNode().config
            .contains(SemanticsProperties.Heading))
        check(composeRule.onNodeWithText("Assistant").fetchSemanticsNode().config
            .contains(SemanticsProperties.Heading))
        composeRule.onNodeWithTag("analysisStyleSelector").assertDoesNotExist()
        composeRule.onNodeWithText("Ink Marks").assertDoesNotExist()
        composeRule.onNodeWithTag("applyAISettings").assertDoesNotExist()

        composeRule.onNodeWithTag("editorDominantHandExample")
            .performScrollTo()
            .assertIsDisplayed()
            .assertContentDescriptionContains("Right", substring = true)

        val syllableExample = composeRule.onNodeWithTag("editorSyllableGuideExample")
        composeRule.onNodeWithText("Syllable Guide").performScrollTo().assertIsOn()
        syllableExample.performScrollTo().assertIsDisplayed()
            .assertContentDescriptionContains("Syllable Guide example: On", substring = true)

        composeRule.onNodeWithText("Syllable Guide").performScrollTo().performClick()
        composeRule.onNodeWithText("Syllable Guide").assertIsOff()
        syllableExample.performScrollTo()
            .assertContentDescriptionContains("Syllable Guide example: Off", substring = true)

        val rhymeExample = composeRule.onNodeWithTag("editorRhymeFamiliesExample")
        composeRule.onNodeWithText("Rhyme Families").performScrollTo().assertIsOff()
        rhymeExample.performScrollTo().assertIsDisplayed()
            .assertContentDescriptionContains("Rhyme Families example: Off", substring = true)

        composeRule.onNodeWithText("Rhyme Families").performScrollTo().performClick()
        composeRule.onNodeWithText("Rhyme Families").assertIsOn()
        rhymeExample.performScrollTo()
            .assertContentDescriptionContains("Rhyme Families example: On", substring = true)

        composeRule.onNodeWithTag("editorWholeSongContextExample")
            .performScrollTo()
            .assertIsDisplayed()
        composeRule.onNodeWithTag("editorStressIpaExample")
            .performScrollTo()
            .assertIsDisplayed()
        composeRule.onNodeWithTag("editorHighlightRhymesExample")
            .performScrollTo()
            .assertIsDisplayed()

        val beatGridExample = composeRule.onNodeWithTag("editorBeatGridExample")
        beatGridExample.performScrollTo().assertIsDisplayed()
            .assertContentDescriptionContains("Beat Grid example: Off", substring = true)
        composeRule.onNodeWithText("Beat Grid").performScrollTo().performClick()
        composeRule.onNodeWithText("Beat Grid").assertIsOn()
        beatGridExample.performScrollTo()
            .assertContentDescriptionContains("Beat Grid example: On", substring = true)
    }

    @Test
    fun beatGridCommunicatesFitDurationAndNamedTempoControls() {
        scenario?.onActivity { activity ->
            ViewModelProvider(activity)[MainViewModel::class.java].apply {
                isBeatGridEnabled = true
                isStressPreviewEnabled = true
            }
        }

        composeRule.onNodeWithTag("unBlockAction").performClick()
        composeRule.onNodeWithText("BPM").performScrollTo()
        composeRule.onNodeWithContentDescription("Decrease BPM").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Increase BPM").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("BPM, 90").assertIsDisplayed()
        // Each line of the grid speaks as one item.
        composeRule.onAllNodesWithContentDescription("Overflow, 4.7 seconds", substring = true)[0]
            .performScrollTo()
            .assertIsDisplayed()
    }

    @Test
    fun assistantHidesEditorSemanticsAndAnnouncesItsPane() {
        composeRule.onNodeWithTag("unBlockAction").performClick()

        val assistant = composeRule.onNodeWithContentDescription("Assistant panel")
            .assertIsDisplayed()
            .fetchSemanticsNode()
            .config
        check(assistant[SemanticsProperties.PaneTitle] == "Assistant")
        check(composeRule.onAllNodesWithContentDescription("Settings").fetchSemanticsNodes().isEmpty())
        check(composeRule.onAllNodesWithContentDescription("Open songs drawer").fetchSemanticsNodes().isEmpty())
        composeRule.onNodeWithContentDescription("Close assistant").assertIsDisplayed()
    }

    private fun cursorInSecondLine(): Int = TEST_LYRICS.indexOf('\n') + 6

    private companion object {
        val TEST_LYRICS = """
            Paper lanterns mark the road
            Quiet engines hum below
            Silver windows catch the rain
            Morning calls us home again
        """.trimIndent()
    }
}
