package com.rhymeai.app

import android.app.Application
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.DpRect
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.repository.ProjectRepository
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class DominantHandUiTest {
    @get:Rule
    val composeRule = createEmptyComposeRule()

    private val app: Application = ApplicationProvider.getApplicationContext()
    private val repository = ProjectRepository(app)
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun tearDown() {
        scenario?.close()
        scenario = null
        runBlocking { repository.saveDominantHand(DominantHand.RIGHT) }
    }

    @Test
    fun leftHandPutsTheRoundButtonsOutermostOnTheLeft() {
        launchWith(DominantHand.LEFT)
        openEditor()
        assertCluster(DominantHand.LEFT, round = bounds(tag = "micButton"), pill = bounds(tag = "unBlockAction"))
        assertStatsHug(DominantHand.LEFT)
        openOneLiners()
        assertCluster(DominantHand.LEFT, round = bounds(description = "Type a one liner"), pill = bounds(description = "Record a one liner"))
    }

    @Test
    fun rightHandPutsTheRoundButtonsOutermostOnTheRight() {
        launchWith(DominantHand.RIGHT)
        openEditor()
        assertCluster(DominantHand.RIGHT, round = bounds(tag = "micButton"), pill = bounds(tag = "unBlockAction"))
        assertStatsHug(DominantHand.RIGHT)
        openOneLiners()
        assertCluster(DominantHand.RIGHT, round = bounds(description = "Type a one liner"), pill = bounds(description = "Record a one liner"))
    }

    @Test
    fun settingsControlMovesTheEditorChromeAndPersists() {
        launchWith(DominantHand.RIGHT)
        openEditor()
        composeRule.onNodeWithTag("songActionsMenuButton").performClick()
        composeRule.onNodeWithText("Settings").performClick()
        composeRule.onNodeWithTag("settingsHubEditorRow").performScrollTo().performClick()
        val left = composeRule.onNode(hasText("Left") and hasClickAction())
        val right = composeRule.onNode(hasText("Right") and hasClickAction()).getUnclippedBoundsInRoot()
        assertTrue("Left should read before Right", left.getUnclippedBoundsInRoot().right <= right.left)
        left.performClick()
        composeRule.onNodeWithContentDescription("Close").performClick()
        waitFor { composeRule.onAllNodesWithTag("micButton").fetchSemanticsNodes().isNotEmpty() }

        assertCluster(DominantHand.LEFT, round = bounds(tag = "micButton"), pill = bounds(tag = "unBlockAction"))
        assertStatsHug(DominantHand.LEFT)
        runBlocking { withTimeout(5_000) { repository.dominantHandFlow.first { it == DominantHand.LEFT } } }
    }

    @Test
    fun leftHandLastLyricLineScrollsClearOfTheCluster() {
        launchWith(DominantHand.LEFT)
        openEditor()
        val editor = composeRule.onNodeWithTag("lyricsEditor")
        editor.performClick().performTextInput((1..40).joinToString("\n") { "Left hand clearance line $it" })
        composeRule.runOnIdle { scenario?.onActivity { it.window?.decorView?.clearFocus() } }
        waitFor { imeBottomPx() == 0 }

        repeat(4) { composeRule.onNodeWithTag("editorScrollContainer").performTouchInput { swipeUp() } }
        val lyricsBottom = editor.getUnclippedBoundsInRoot().bottom
        val clusterTop = minOf(bounds(tag = "micButton").top, bounds(tag = "unBlockAction").top)
        assertTrue("The last line ($lyricsBottom) should rest above the cluster ($clusterTop)", lyricsBottom <= clusterTop)
    }

    private fun launchWith(hand: DominantHand) {
        runBlocking { repository.saveDominantHand(hand) }
        scenario = ActivityScenario.launch(MainActivity::class.java)
    }

    private fun openEditor() {
        composeRule.onNodeWithText("New Song").performClick()
        waitFor { composeRule.onAllNodesWithTag("micButton").fetchSemanticsNodes().isNotEmpty() }
    }

    private fun openOneLiners() {
        composeRule.onNodeWithContentDescription("One Liners").performClick()
        waitFor { composeRule.onAllNodesWithTag("oneLinerCaptureSheet").fetchSemanticsNodes().isNotEmpty() }
        composeRule.onNode(
            hasContentDescription("Close") and hasAnyAncestor(hasTestTag("oneLinerCaptureSheet"))
        ).performClick()
        waitFor { composeRule.onAllNodesWithContentDescription("Type a one liner").fetchSemanticsNodes().isNotEmpty() }
    }

    private fun waitFor(condition: () -> Boolean) = composeRule.waitUntil(timeoutMillis = 5_000, condition = condition)

    private fun bounds(tag: String? = null, description: String? = null): DpRect =
        (if (tag != null) composeRule.onNodeWithTag(tag) else composeRule.onNodeWithContentDescription(description!!))
            .getUnclippedBoundsInRoot()

    private fun imeBottomPx(): Int {
        var bottom = 0
        scenario?.onActivity { activity ->
            bottom = ViewCompat.getRootWindowInsets(activity.window.decorView)
                ?.getInsets(WindowInsetsCompat.Type.ime())?.bottom ?: 0
        }
        return bottom
    }

    /** The word and syllable counts end at the hand's edge of their full-width line. */
    private fun assertStatsHug(hand: DominantHand) {
        val layouts = mutableListOf<TextLayoutResult>()
        composeRule.onNodeWithTag("editorStats").fetchSemanticsNode()
            .config[SemanticsActions.GetTextLayoutResult].action?.invoke(layouts)
        val layout = layouts.single()
        if (hand == DominantHand.LEFT) {
            assertTrue("stats should start at the left, began at ${layout.getLineLeft(0)}", layout.getLineLeft(0) < 1f)
        } else {
            val gap = layout.size.width - layout.getLineRight(0)
            assertTrue("stats should end at the right, $gap px short", gap < 1f)
        }
    }

    /** The round button sits outside the pill, within 40dp of the hand's edge, fully on screen. */
    private fun assertCluster(hand: DominantHand, round: DpRect, pill: DpRect) {
        val width = composeRule.onRoot().getUnclippedBoundsInRoot().right
        listOf(round, pill).forEach {
            assertTrue("$it should be on screen (width $width)", it.left.value >= 0f && it.right <= width)
        }
        if (hand == DominantHand.LEFT) {
            assertTrue("round $round should sit left of pill $pill", round.right <= pill.left)
            assertTrue("round should hug the left edge, was at ${round.left}", round.left.value < 40f)
        } else {
            assertTrue("round $round should sit right of pill $pill", round.left >= pill.right)
            assertTrue("round should hug the right edge, ended at ${round.right} of $width", (width - round.right).value < 40f)
        }
    }
}
