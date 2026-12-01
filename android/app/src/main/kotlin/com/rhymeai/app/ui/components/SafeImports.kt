package com.rhymeai.app.ui.components

import android.content.ContentResolver
import android.net.Uri
import android.provider.OpenableColumns
import com.rhymeai.app.service.MAX_LOCAL_MODEL_BYTES
import com.rhymeai.app.service.isGgufFile
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.currentCoroutineContext

internal const val MAX_PROJECT_IMPORT_BYTES = 10 * 1024 * 1024

internal fun readProjectText(input: InputStream): String {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
    var copied = 0
    while (true) {
        val read = input.read(buffer)
        if (read == -1) break
        copied += read
        require(copied <= MAX_PROJECT_IMPORT_BYTES) { "Project files must be 10 MB or smaller." }
        output.write(buffer, 0, read)
    }
    return output.toString(Charsets.UTF_8.name())
}

internal fun maxLocalModelImportBytes(destinationDirectory: File): Long =
    minOf(
        MAX_LOCAL_MODEL_BYTES,
        (destinationDirectory.usableSpace - MIN_FREE_SPACE_AFTER_DOWNLOAD_BYTES).coerceAtLeast(0L)
    )

internal suspend fun copyLocalModelAtomically(
    input: InputStream,
    destination: File,
    maxBytes: Long = maxLocalModelImportBytes(requireNotNull(destination.parentFile))
) {
    require(maxBytes > 0L) { "Not enough free storage to import this model." }
    val directory = requireNotNull(destination.parentFile)
    directory.mkdirs()
    val staging = Files.createTempFile(directory.toPath(), ".model-import-", ".tmp").toFile()
    try {
        staging.outputStream().buffered().use { output ->
            input.buffered().use { source ->
                val buffer = ByteArray(DOWNLOAD_BUFFER_BYTES)
                var copied = 0L
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val read = source.read(buffer)
                    if (read == -1) break
                    copied += read
                    require(copied <= maxBytes) {
                        "Model file is too large for this device."
                    }
                    output.write(buffer, 0, read)
                }
            }
        }
        require(staging.isGgufFile()) { "Selected file is not a supported GGUF model." }
        Files.move(
            staging.toPath(),
            destination.toPath(),
            StandardCopyOption.REPLACE_EXISTING,
            StandardCopyOption.ATOMIC_MOVE
        )
    } finally {
        staging.delete()
    }
}

/** A custom model file to import; the app's source is a document the user picked. */
internal interface LocalModelImportSource {
    /** Opens the file's bytes, or returns null when it cannot be opened. */
    fun open(): InputStream?
    fun displayName(): String?
    /** The size the source declares, or -1 when it does not know. */
    fun declaredBytes(): Long
}

internal class ImportedLocalModel(val file: File, val displayName: String)

internal fun contentUriModelSource(resolver: ContentResolver, uri: Uri): LocalModelImportSource =
    object : LocalModelImportSource {
        override fun open(): InputStream? = resolver.openInputStream(uri)

        override fun displayName(): String? =
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }

        override fun declaredBytes(): Long =
            resolver.openAssetFileDescriptor(uri, "r")?.use { descriptor -> descriptor.length } ?: -1L
    }

/**
 * Copies [source] into [directory] under a fresh `custom-<uuid>.gguf` name. The opened
 * stream is closed on every path, including a size rejection before the copy starts.
 */
internal suspend fun importLocalModelFile(
    source: LocalModelImportSource,
    directory: File,
    maxBytes: Long = maxLocalModelImportBytes(directory)
): ImportedLocalModel {
    val input = source.open() ?: throw Exception("Cannot open file")
    input.use {
        val sourceName = source.displayName() ?: "Custom Model.gguf"
        val destination = File(directory, "custom-${java.util.UUID.randomUUID()}.gguf")
        if (source.declaredBytes() > maxBytes) {
            throw IllegalArgumentException("Model file is too large for this device.")
        }
        copyLocalModelAtomically(input, destination, maxBytes)
        return ImportedLocalModel(
            file = destination,
            displayName = sourceName.substringBeforeLast('.').ifBlank { "Custom Model" }
        )
    }
}
