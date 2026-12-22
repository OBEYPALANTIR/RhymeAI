package com.rhymeai.app.ui.components

import java.io.ByteArrayInputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SafeImportsTest {
    @Test
    fun projectImportRejectsBytesBeyondLimit() {
        val oversized = ByteArray(MAX_PROJECT_IMPORT_BYTES + 1) { 'a'.code.toByte() }

        val error = assertFailsWith<IllegalArgumentException> {
            readProjectText(ByteArrayInputStream(oversized))
        }

        assertEquals("Project files must be 10 MB or smaller.", error.message)
    }

    @Test
    fun modelImportAcceptsExactLimitAndAtomicallyReplacesDestination() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val destination = directory.resolve("model.gguf").apply { writeText("old") }
            val model = ggufHeader(version = 3)

            copyLocalModelAtomically(ByteArrayInputStream(model), destination, maxBytes = model.size.toLong())

            assertEquals(model.toList(), destination.readBytes().toList())
            assertFalse(directory.listFiles().orEmpty().any { it.name.startsWith(".model-import-") })
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun oversizedModelLeavesExistingDestinationUntouched() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val destination = directory.resolve("model.gguf").apply { writeText("old") }
            val oversized = ggufHeader(version = 3) + byteArrayOf(1)

            assertFailsWith<IllegalArgumentException> {
                copyLocalModelAtomically(ByteArrayInputStream(oversized), destination, maxBytes = 24L)
            }

            assertEquals("old", destination.readText())
            assertFalse(directory.listFiles().orEmpty().any { it.name.startsWith(".model-import-") })
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun unsupportedGgufVersionLeavesExistingDestinationUntouched() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val destination = directory.resolve("model.gguf").apply { writeText("old") }

            assertFailsWith<IllegalArgumentException> {
                copyLocalModelAtomically(
                    ByteArrayInputStream(ggufHeader(version = 1)),
                    destination,
                    maxBytes = 24L
                )
            }

            assertEquals("old", destination.readText())
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importNamesTheCopyAndClosesTheStream() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val source = FakeSource(ggufHeader(version = 3), name = "My Model.v2.gguf")

            val imported = importLocalModelFile(source, directory, maxBytes = 1024L)

            assertEquals("My Model.v2", imported.displayName)
            assertEquals(directory, imported.file.parentFile)
            assertTrue(imported.file.name.startsWith("custom-") && imported.file.name.endsWith(".gguf"))
            assertEquals(ggufHeader(version = 3).toList(), imported.file.readBytes().toList())
            assertTrue(source.closed)
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importFallsBackToCustomModelForAMissingOrBlankName() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            assertEquals(
                "Custom Model",
                importLocalModelFile(FakeSource(ggufHeader(3), name = null), directory, maxBytes = 1024L).displayName
            )
            assertEquals(
                "Custom Model",
                importLocalModelFile(FakeSource(ggufHeader(3), name = ".gguf"), directory, maxBytes = 1024L).displayName
            )
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importClosesTheStreamWhenTheDeclaredSizeIsTooLarge() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val source = FakeSource(ggufHeader(3), name = "big.gguf", declared = 4096L)

            val error = assertFailsWith<IllegalArgumentException> {
                importLocalModelFile(source, directory, maxBytes = 1024L)
            }

            assertEquals("Model file is too large for this device.", error.message)
            assertTrue(source.closed, "the stream must close before the copy starts")
            assertTrue(directory.listFiles().orEmpty().isEmpty())
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importClosesTheStreamWhenThereIsNoRoomToCopy() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val source = FakeSource(ggufHeader(3), name = "model.gguf")

            assertFailsWith<IllegalArgumentException> {
                importLocalModelFile(source, directory, maxBytes = 0L)
            }

            assertTrue(source.closed, "copyLocalModelAtomically rejects before it reads the stream")
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importClosesTheStreamWhenTheFileIsNotAModel() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val source = FakeSource(ByteArray(32) { 1 }, name = "notes.txt")

            assertFailsWith<IllegalArgumentException> {
                importLocalModelFile(source, directory, maxBytes = 1024L)
            }

            assertTrue(source.closed)
            assertTrue(directory.listFiles().orEmpty().isEmpty())
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun importReportsAFileThatCannotBeOpened() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-model-import").toFile()
        try {
            val unopenable = object : LocalModelImportSource {
                override fun open(): InputStream? = null
                override fun displayName(): String? = "model.gguf"
                override fun declaredBytes(): Long = -1L
            }

            val error = assertFailsWith<Exception> { importLocalModelFile(unopenable, directory, maxBytes = 1024L) }

            assertEquals("Cannot open file", error.message)
        } finally {
            directory.deleteRecursively()
        }
    }

    private class FakeSource(
        private val bytes: ByteArray,
        private val name: String?,
        private val declared: Long = -1L
    ) : LocalModelImportSource {
        var closed = false
            private set

        override fun open(): InputStream = object : ByteArrayInputStream(bytes) {
            override fun close() {
                closed = true
                super.close()
            }
        }

        override fun displayName(): String? = name
        override fun declaredBytes(): Long = declared
    }

    private fun ggufHeader(version: Int): ByteArray = ByteBuffer.allocate(24)
        .order(ByteOrder.LITTLE_ENDIAN)
        .put("GGUF".toByteArray())
        .putInt(version)
        .putLong(1)
        .putLong(1)
        .array()
}
