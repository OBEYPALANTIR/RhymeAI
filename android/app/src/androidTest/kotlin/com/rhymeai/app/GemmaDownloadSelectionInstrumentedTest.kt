package com.rhymeai.app

import android.app.Application
import android.os.SystemClock
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.test.core.app.ApplicationProvider
import androidx.test.platform.app.InstrumentationRegistry
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import com.rhymeai.app.ui.components.GEMMA_DOWNLOADS
import com.rhymeai.app.ui.components.GemmaDownload
import com.rhymeai.app.ui.components.LocalModelImportSource
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest

/**
 * A finished download installs its model, but only takes over the provider and
 * model selection when the user has not picked something else meanwhile.
 */
class GemmaDownloadSelectionInstrumentedTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val app: Application = ApplicationProvider.getApplicationContext()
    private lateinit var viewModel: MainViewModel
    private val file = File(app.filesDir, "selection-qa.gguf")
    private lateinit var download: GemmaDownload
    // The stored choice as the class found it: a test that applies Gemini must not leave it for later classes.
    private val repo = ProjectRepository(app)
    private val providerBefore = runBlocking { repo.selectedProviderFlow.first() }
    private val modelBefore = runBlocking { repo.modelIdFlow.first() }
    // Owned, so teardown can clear it and no selection write of its own lands after the restore.
    private val store = ViewModelStore()

    @Before
    fun setUp() {
        // Smallest file the download validator accepts: GGUF magic, version 3, 24+ bytes.
        file.writeBytes(ByteBuffer.allocate(32).order(ByteOrder.LITTLE_ENDIAN).put("GGUF".toByteArray()).putInt(3).array())
        val sha256 = MessageDigest.getInstance("SHA-256").digest(file.readBytes()).joinToString("") { "%02x".format(it) }
        download = GemmaDownload(
            label = "Selection QA",
            description = "test fixture",
            fileName = file.name,
            url = "https://example.invalid/selection-qa.gguf",
            expectedBytes = file.length(),
            sha256 = sha256
        )
        onMain { viewModel = ViewModelProvider(store, ViewModelProvider.AndroidViewModelFactory.getInstance(app))[MainViewModel::class.java] }
        waitUntil { viewModel.aiSettingsLoaded }
        onMain { viewModel.saveProvider(AIProvider.LOCAL) }
    }

    @After
    fun tearDown() {
        file.delete()
        try {
            // saveProvider/saveModel write in the background: wait until the store holds the view model's
            // choice, then clear the view model, so the restore below is the last write.
            if (::viewModel.isInitialized) waitUntil("The AI choice reached the store") {
                runBlocking { repo.selectedProviderFlow.first() == viewModel.selectedProvider.name && repo.modelIdFlow.first() == viewModel.selectedModel.id }
            }
        } finally {
            onMain { store.clear() }
            runBlocking {
                repo.saveSelectedProvider(providerBefore)
                repo.saveModelId(modelBefore)
            }
        }
    }

    @Test
    fun completionKeepsAProviderChosenDuringTheDownload() {
        val revisionAtStart = viewModel.modelChoiceRevision
        // The Settings sheet's Apply path.
        runBlocking(Dispatchers.Main) {
            viewModel.applyAISettings(AIProvider.GEMINI, AIModel.modelsForProvider(AIProvider.GEMINI).first(), emptyMap())
        }

        val installed = runBlocking(Dispatchers.Main) { viewModel.useDownloadedGemma(download, revisionAtStart) }

        assertTrue(installed)
        assertEquals(AIProvider.GEMINI, viewModel.selectedProvider)
        assertNotEquals(file.name, viewModel.selectedLocalModelId)
        assertTrue(viewModel.savedLocalModels.any { it.fileName == file.name })
    }

    @Test
    fun completionYieldsToASavedModelStillBeingValidated() {
        // A catalog file name makes selectSavedLocalModel validate asynchronously; the test
        // hook holds that validation, so the selected ID has not moved when the download
        // finishes. The catalog entry's size check then rejects the 32-byte stand-in, which
        // is the newer selection running to its own end instead of being cancelled.
        val pending = File(app.filesDir, GEMMA_DOWNLOADS.first().fileName)
        pending.writeBytes(file.readBytes())
        val gate = CompletableDeferred<Unit>()
        LocalModelTestHooks.beforeSavedModelValidation = gate
        try {
            onMain { viewModel.registerAndSelectLocalModel(pending.absolutePath, "Pending", isCustom = false, select = false) }
            val revisionAtStart = viewModel.modelChoiceRevision
            onMain { viewModel.selectSavedLocalModel(pending.name) }
            waitUntil { viewModel.localModelLoading }

            runBlocking(Dispatchers.Main) { viewModel.useDownloadedGemma(download, revisionAtStart) }

            assertNotEquals(file.name, viewModel.selectedLocalModelId)
            assertTrue(viewModel.savedLocalModels.any { it.fileName == file.name })
            gate.complete(Unit)
            waitUntil { !viewModel.localModelLoading }
            assertTrue(
                "the newer selection's validation should finish on its own: ${viewModel.localModelError}",
                viewModel.localModelError?.contains("download is incomplete") == true
            )
            assertNotEquals(file.name, viewModel.selectedLocalModelId)
        } finally {
            LocalModelTestHooks.beforeSavedModelValidation = null
            gate.complete(Unit)
            pending.delete()
        }
    }

    @Test
    fun completionYieldsToAnInstalledModelTheUserChoseWithUse() {
        val other = File(app.filesDir, "selection-qa-other.gguf")
        other.writeBytes(file.readBytes())
        val otherDownload = download.copy(label = "Other QA", fileName = other.name)
        val gate = CompletableDeferred<Unit>()
        LocalModelTestHooks.beforeUseValidation = gate
        try {
            val revisionAtStart = viewModel.modelChoiceRevision
            // The installed-model "Use" button: an explicit choice that must count before
            // its validation runs, so the hook holds it there while the older download lands.
            val use = MainScope().launch { viewModel.useDownloadedGemma(otherDownload) }
            waitUntil("Use should count as a choice before its validation") { viewModel.modelChoiceRevision > revisionAtStart }
            LocalModelTestHooks.beforeUseValidation = null

            runBlocking(Dispatchers.Main) { viewModel.useDownloadedGemma(download, revisionAtStart) }

            assertNotEquals(file.name, viewModel.selectedLocalModelId)
            assertFalse("the older download must not start loading", viewModel.localModelLoading)
            assertTrue(viewModel.savedLocalModels.any { it.fileName == file.name })

            gate.complete(Unit)
            runBlocking { use.join() }
            assertEquals(other.name, viewModel.selectedLocalModelId)
        } finally {
            LocalModelTestHooks.beforeUseValidation = null
            gate.complete(Unit)
            other.delete()
        }
    }

    @Test
    fun completionSelectsTheModelWhenNothingChanged() {
        val revisionAtStart = viewModel.modelChoiceRevision

        runBlocking(Dispatchers.Main) { viewModel.useDownloadedGemma(download, revisionAtStart) }

        assertEquals(AIProvider.LOCAL, viewModel.selectedProvider)
        assertEquals(file.name, viewModel.selectedLocalModelId)
    }

    @Test
    fun useFromSettingsRunsInTheViewModelAndRefusesASecondStart() {
        // Settings' "Use" is started through the view model, not a composition scope, so
        // closing Settings during its integrity check no longer cancels it.
        val gate = CompletableDeferred<Unit>()
        LocalModelTestHooks.beforeUseValidation = gate
        try {
            var started = false
            onMain { started = viewModel.useDownloadedGemmaFromSettings(download) }
            assertTrue(started)
            assertTrue(viewModel.localModelInstalling)
            var second = true
            onMain { second = viewModel.useDownloadedGemmaFromSettings(download) }
            assertFalse("a second Use must not start while one runs", second)

            gate.complete(Unit)
            waitUntil("Use should finish") { !viewModel.localModelInstalling }

            assertEquals(AIProvider.LOCAL, viewModel.selectedProvider)
            assertEquals(AIModel.LOCAL_MODEL, viewModel.selectedModel)
            assertEquals(file.name, viewModel.selectedLocalModelId)
            assertEquals(1, viewModel.localModelInstallCompletions)
        } finally {
            LocalModelTestHooks.beforeUseValidation = null
            gate.complete(Unit)
        }
    }

    @Test
    fun aProviderAppliedDuringUseKeepsItsSelection() {
        val gate = CompletableDeferred<Unit>()
        LocalModelTestHooks.beforeUseValidation = gate
        try {
            var started = false
            onMain { started = viewModel.useDownloadedGemmaFromSettings(download) }
            assertTrue(started)
            // Settings reopened and a cloud provider applied while the check runs.
            onMain {
                viewModel.saveProvider(AIProvider.GEMINI)
                viewModel.saveModel(AIModel.entries.first { it.provider == AIProvider.GEMINI })
            }
            gate.complete(Unit)
            waitUntil("Use should finish") { !viewModel.localModelInstalling }

            assertEquals(AIProvider.GEMINI, viewModel.selectedProvider)
            assertTrue(
                "the model should still be installed",
                viewModel.savedLocalModels.any { it.fileName == file.name }
            )
            assertEquals(0, viewModel.localModelInstallCompletions)
        } finally {
            LocalModelTestHooks.beforeUseValidation = null
            gate.complete(Unit)
        }
    }

    @Test
    fun importFromSettingsCopiesAndSelectsTheModel() {
        val source = object : LocalModelImportSource {
            override fun open(): InputStream = ByteArrayInputStream(file.readBytes())
            override fun displayName(): String = "Imported QA.gguf"
            override fun declaredBytes(): Long = -1L
        }
        var imported: File? = null
        try {
            var started = false
            onMain { started = viewModel.importLocalModel(source) }
            assertTrue(started)
            waitUntil("the import should finish") { !viewModel.localModelInstalling }

            assertNull(viewModel.localModelImportError)
            val id = viewModel.selectedLocalModelId
            imported = id?.let { File(app.filesDir, it) }
            assertTrue("the copy should be selected: $id", id?.startsWith("custom-") == true)
            assertEquals("Imported QA", viewModel.savedLocalModels.first { it.id == id }.displayName)
            assertEquals(AIProvider.LOCAL, viewModel.selectedProvider)
            assertEquals(AIModel.LOCAL_MODEL, viewModel.selectedModel)
            assertEquals(1, viewModel.localModelInstallCompletions)
        } finally {
            imported?.delete()
        }
    }

    @Test
    fun aProviderAppliedDuringAnImportKeepsItsSelection() {
        val copyMayStart = java.util.concurrent.CountDownLatch(1)
        val source = object : LocalModelImportSource {
            override fun open(): InputStream {
                copyMayStart.await(10, java.util.concurrent.TimeUnit.SECONDS)
                return ByteArrayInputStream(file.readBytes())
            }
            override fun displayName(): String = "Imported Later.gguf"
            override fun declaredBytes(): Long = -1L
        }
        var imported: File? = null
        try {
            var started = false
            onMain { started = viewModel.importLocalModel(source) }
            assertTrue(started)
            // Settings reopened and a cloud provider applied while the copy runs.
            onMain {
                viewModel.saveProvider(AIProvider.GEMINI)
                viewModel.saveModel(AIModel.entries.first { it.provider == AIProvider.GEMINI })
            }
            copyMayStart.countDown()
            waitUntil("the import should finish") { !viewModel.localModelInstalling }

            assertNull(viewModel.localModelImportError)
            val saved = viewModel.savedLocalModels.firstOrNull { it.displayName == "Imported Later" }
            imported = saved?.let { File(app.filesDir, it.fileName) }
            assertTrue("the import should still be saved", saved != null)
            assertEquals(AIProvider.GEMINI, viewModel.selectedProvider)
            assertNotEquals(saved?.id, viewModel.selectedLocalModelId)
            assertEquals(0, viewModel.localModelInstallCompletions)
        } finally {
            copyMayStart.countDown()
            imported?.delete()
        }
    }

    private fun onMain(block: () -> Unit) {
        instrumentation.runOnMainSync(block)
        instrumentation.waitForIdleSync()
    }

    private fun waitUntil(message: String = "Condition", timeoutMillis: Long = 5_000, condition: () -> Boolean) {
        val deadline = SystemClock.uptimeMillis() + timeoutMillis
        while (SystemClock.uptimeMillis() < deadline) {
            instrumentation.waitForIdleSync()
            if (condition()) return
            SystemClock.sleep(50)
        }
        fail("$message was not met within ${timeoutMillis}ms")
    }
}
