package com.rhymeai.app.ui.components

import com.rhymeai.app.data.model.SavedLocalModel
import java.io.File
import java.io.IOException
import kotlin.io.path.createTempDirectory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class LocalModelChoiceTest {
    private val gib = 1024L * 1024L * 1024L
    private val e2b = GEMMA_DOWNLOADS[0]
    private val e4b = GEMMA_DOWNLOADS[1]

    @Test
    fun `a finished E4B download stays unselected on a device under 10 GiB`() {
        assertFalse(installedGemmaTakesSelection(e4b, 8 * gib, explicitUse = false, choiceUnchanged = true))
        assertTrue(installedGemmaTakesSelection(e4b, 12 * gib, explicitUse = false, choiceUnchanged = true))
        // E2B fits every supported phone.
        assertTrue(installedGemmaTakesSelection(e2b, 4 * gib, explicitUse = false, choiceUnchanged = true))
    }

    @Test
    fun `an explicit Use still selects E4B but a newer choice always wins`() {
        assertTrue(installedGemmaTakesSelection(e4b, 8 * gib, explicitUse = true, choiceUnchanged = true))
        assertFalse(installedGemmaTakesSelection(e4b, 12 * gib, explicitUse = false, choiceUnchanged = false))
        assertFalse(installedGemmaTakesSelection(e2b, 12 * gib, explicitUse = true, choiceUnchanged = false))
    }

    @Test
    fun `the fallback selection skips a catalog model the device is short on memory for`() {
        val bigCatalog = saved(e4b.fileName, isCustom = false, name = "A E4B")
        val smallCatalog = saved(e2b.fileName, isCustom = false, name = "B E2B")
        val custom = saved("custom-1.gguf", isCustom = true, name = "C Custom")

        assertEquals(smallCatalog.id, fallbackLocalModelId(listOf(bigCatalog, smallCatalog), 8 * gib))
        assertEquals(custom.id, fallbackLocalModelId(listOf(bigCatalog, custom), 8 * gib))
        assertNull(fallbackLocalModelId(listOf(bigCatalog), 8 * gib))
        assertEquals(bigCatalog.id, fallbackLocalModelId(listOf(bigCatalog, smallCatalog), 12 * gib))
        assertNull(fallbackLocalModelId(emptyList(), 12 * gib))
    }

    @Test
    fun `only imported custom model files resolve for deletion`() {
        val dir = createTempDirectory("rhymeai-custom-models").toFile()
        try {
            assertEquals(File(dir, "custom-abc.gguf"), customLocalModelFile(saved("custom-abc.gguf", isCustom = true), dir))
            assertEquals(File(dir, "local_model.gguf"), customLocalModelFile(saved("local_model.gguf", isCustom = true), dir))
            // Catalog downloads, foreign names and paths that leave the folder are refused.
            assertNull(customLocalModelFile(saved(e2b.fileName, isCustom = false), dir))
            assertNull(customLocalModelFile(saved("custom-abc.gguf", isCustom = false), dir))
            assertNull(customLocalModelFile(saved("other.gguf", isCustom = true), dir))
            assertNull(customLocalModelFile(saved("custom-abc.bin", isCustom = true), dir))
            assertNull(customLocalModelFile(saved("../custom-abc.gguf", isCustom = true), dir))
            assertNull(customLocalModelFile(saved("sub/custom-abc.gguf", isCustom = true), dir))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun `deleting a custom model file removes it and tolerates a missing one`() {
        val dir = createTempDirectory("rhymeai-custom-delete").toFile()
        try {
            val file = File(dir, "custom-abc.gguf").apply { writeBytes(ByteArray(8)) }
            deleteCustomLocalModelFile(file)
            assertFalse(file.exists())
            deleteCustomLocalModelFile(file)
            // A path that cannot be deleted (a non-empty directory) reports instead of passing silently.
            val stuck = File(dir, "custom-stuck.gguf").apply { mkdirs(); File(this, "inner").writeText("x") }
            assertFailsWith<IOException> { deleteCustomLocalModelFile(stuck) }
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun saved(fileName: String, isCustom: Boolean, name: String = fileName) =
        SavedLocalModel(id = fileName, displayName = name, fileName = fileName, isCustom = isCustom)
}
