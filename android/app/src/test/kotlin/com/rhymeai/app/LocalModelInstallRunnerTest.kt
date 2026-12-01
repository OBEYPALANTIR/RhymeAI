package com.rhymeai.app

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Settings' custom import and "Use" run in the view model's scope: closing Settings (its
 * composition scope going away) must not cancel a copy or a verification part way.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class LocalModelInstallRunnerTest {
    private fun TestScope.ownerScope() = CoroutineScope(SupervisorJob() + StandardTestDispatcher(testScheduler))

    @Test
    fun workStartedFromSettingsFinishesAfterSettingsCloses() = runTest {
        val owner = ownerScope()
        val runner = LocalModelInstallRunner(owner)
        val settings = CoroutineScope(Job() + StandardTestDispatcher(testScheduler))
        val copying = CompletableDeferred<Unit>()
        var selected = false

        settings.launch {
            runner.start(clearsError = true, onFailure = { it.message }) {
                copying.await()
                selected = true
                true
            }
        }
        runCurrent()
        assertTrue(runner.busy)

        settings.cancel() // Back or Close disposes the Settings composition.
        copying.complete(Unit)
        advanceUntilIdle()

        assertTrue(selected, "the install should finish after Settings closed")
        assertFalse(runner.busy)
        assertEquals(1, runner.completions)
        assertNull(runner.error)
        owner.cancel()
    }

    @Test
    fun aSecondInstallCannotStartWhileOneRuns() = runTest {
        val owner = ownerScope()
        val runner = LocalModelInstallRunner(owner)
        val gate = CompletableDeferred<Unit>()
        var secondRan = false

        assertTrue(runner.start(clearsError = true, onFailure = { it.message }) { gate.await(); true })
        assertFalse(runner.start(clearsError = true, onFailure = { it.message }) { secondRan = true; true })
        gate.complete(Unit)
        advanceUntilIdle()

        assertFalse(secondRan)
        assertEquals(1, runner.completions)
        assertTrue(runner.start(clearsError = true, onFailure = { it.message }) { false })
        advanceUntilIdle()
        assertEquals(1, runner.completions, "work that selected nothing is not a completion")
        owner.cancel()
    }

    @Test
    fun aFailureReportsItsMessageAndFreesTheRunner() = runTest {
        val owner = ownerScope()
        val runner = LocalModelInstallRunner(owner)

        runner.start(clearsError = true, onFailure = { "Failed to load file: ${it.message}" }) {
            throw IllegalArgumentException("Model file is too large for this device.")
        }
        advanceUntilIdle()

        assertEquals("Failed to load file: Model file is too large for this device.", runner.error)
        assertFalse(runner.busy)
        assertEquals(0, runner.completions)

        // A failure reported elsewhere (a "Use" on the download row) keeps the shown error.
        runner.start(clearsError = false, onFailure = { null }) { error("verification failed") }
        advanceUntilIdle()
        assertEquals("Failed to load file: Model file is too large for this device.", runner.error)

        // A new import clears it as it starts.
        runner.start(clearsError = true, onFailure = { it.message }) { true }
        assertNull(runner.error)
        advanceUntilIdle()
        owner.cancel()
    }

    @Test
    fun cancellingTheOwnerIsNotReportedAsAFailure() = runTest {
        val owner = ownerScope()
        val runner = LocalModelInstallRunner(owner)
        val never = CompletableDeferred<Unit>()

        runner.start(clearsError = true, onFailure = { "Failed: ${it.message}" }) { never.await(); true }
        runCurrent()
        owner.cancel() // The view model is cleared.
        advanceUntilIdle()

        assertNull(runner.error)
        assertFalse(runner.busy)
        assertEquals(0, runner.completions)
    }
}
