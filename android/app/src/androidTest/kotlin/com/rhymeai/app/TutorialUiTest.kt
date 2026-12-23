package com.rhymeai.app

import android.app.Application
import android.view.KeyEvent
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.model.TutorialPage
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.data.repository.dataStore
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The first-run tutorial: who sees it, every page, and each way out. */
@RunWith(AndroidJUnit4::class)
class TutorialUiTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val repo = ProjectRepository(app)
    private var scenario: ActivityScenario<MainActivity>? = null
    private lateinit var vm: MainViewModel
    @get:Rule val compose = createEmptyComposeRule()

    private val projectsBefore = runBlocking { repo.projectsFlow.first() }
    private val trashBefore = runBlocking { repo.trashedProjectsFlow.first() }
    private val storedBefore = runBlocking { app.dataStore.data.first() }
    private val oneLinerKeys = listOf("one_liners_json", "trashed_one_liners_json").map(::stringPreferencesKey)

    @After fun restore() {
        scenario?.close()
        TutorialTestHooks.showsOnLaunch = false
        runBlocking {
            repo.saveProjects(projectsBefore)
            repo.saveTrashedProjects(trashBefore)
            setSeen(storedBefore[ProjectRepository.FIRST_RUN_TUTORIAL_SEEN_KEY] ?: false)
            app.dataStore.edit { stored -> oneLinerKeys.forEach { key -> storedBefore[key]?.let { stored[key] = it } ?: stored.remove(key) } }
        }
    }

    private suspend fun setSeen(seen: Boolean) {
        app.dataStore.edit { it[ProjectRepository.FIRST_RUN_TUTORIAL_SEEN_KEY] = seen }
    }

    private fun launch(showsOnLaunch: Boolean?) {
        TutorialTestHooks.showsOnLaunch = showsOnLaunch
        scenario = ActivityScenario.launch(MainActivity::class.java)
        scenario!!.onActivity { vm = ViewModelProvider(it)[MainViewModel::class.java] }
        compose.waitUntil(10_000) { vm.initialized }
        compose.waitForIdle()
    }

    private fun shown() = compose.onAllNodesWithTag("tutorialTitle").fetchSemanticsNodes().isNotEmpty()
    private fun tap(tag: String) { compose.onNodeWithTag(tag).performClick(); compose.waitForIdle() }
    private fun expect(page: TutorialPage) { compose.onNodeWithTag("tutorialTitle").assertTextEquals(page.title) }
    private fun seen() = runBlocking { repo.firstRunTutorialSeenFlow.first() }

    @Test fun anotherTestsLaunchLeavesTheTutorialOut() {
        // Set by NoTutorialRunListener, not here: it proves the listener is installed.
        assertEquals(false, TutorialTestHooks.showsOnLaunch)
    }

    @Test fun anEmptyLibraryWalksEveryPageOnce() {
        runBlocking {
            repo.saveProjects(emptyList())
            repo.saveTrashedProjects(emptyList())
            // A line another test left behind also counts as someone's work.
            app.dataStore.edit { stored -> oneLinerKeys.forEach { stored.remove(it) } }
            setSeen(false)
        }
        launch(showsOnLaunch = null)
        TutorialPage.entries.forEach { page ->
            expect(page)
            tap("tutorialPrimary")
        }
        assertFalse(shown())
        compose.waitUntil(5_000) { seen() }
        scenario!!.close()
        launch(showsOnLaunch = null)
        assertFalse(shown())
    }

    @Test fun someoneWithSongsNeverSeesItAndIsRemembered() {
        runBlocking { repo.saveProjects(listOf(SongProject(id = "tutorial-existing", title = "Mine", lyrics = "a line"))); setSeen(false) }
        launch(showsOnLaunch = null)
        assertFalse(shown())
        compose.waitUntil(5_000) { seen() }
    }

    @Test fun backStepsThroughPagesThenSkips() {
        launch(showsOnLaunch = true)
        tap("tutorialPrimary")
        expect(TutorialPage.START_SONG)
        tap("tutorialPrevious")
        expect(TutorialPage.WELCOME)
        tap("tutorialPrimary")
        Espresso.pressBack()
        compose.waitForIdle()
        expect(TutorialPage.WELCOME)
        Espresso.pressBack()
        compose.waitUntil(5_000) { !shown() }
    }

    @Test fun aHardwareKeyboardStaysOnTheTutorial() {
        launch(showsOnLaunch = true)
        // The library beneath has no semantics, so focus that leaves shows up as no focused node.
        repeat(12) { press ->
            InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
            compose.waitForIdle()
            val focused = compose.onAllNodes(isFocused() and hasAnyAncestor(hasTestTag("tutorial"))).fetchSemanticsNodes()
            assertEquals("Tab ${press + 1} left the tutorial", 1, focused.size)
        }
    }

    @Test fun thePageSurvivesRecreation() {
        launch(showsOnLaunch = true)
        tap("tutorialPrimary")
        scenario!!.recreate()
        compose.waitForIdle()
        expect(TutorialPage.START_SONG)
    }

    @Test fun aReturningWriterGoesToBackup() {
        launch(showsOnLaunch = true)
        tap("tutorialUsedBefore")
        compose.waitUntil(5_000) { !shown() }
        assertTrue(vm.showSettingsDialog && vm.settingsOpensBackup)
        assertTrue(compose.onAllNodesWithTag("settingsHubBackupRow").fetchSemanticsNodes().isEmpty())
    }

    @Test fun settingsReplaysItOverSettings() {
        launch(showsOnLaunch = false)
        compose.runOnIdle { vm.showSettingsDialog = true }
        compose.onNodeWithTag("settingsHubTutorialRow").performScrollTo().performClick()
        compose.waitUntil(5_000) { shown() }
        assertTrue(compose.onAllNodesWithTag("tutorialUsedBefore").fetchSemanticsNodes().isEmpty())
        tap("tutorialSkip")
        compose.waitUntil(5_000) { !shown() }
        compose.onNodeWithTag("settingsHubTutorialRow").assertIsDisplayed()
    }
}
