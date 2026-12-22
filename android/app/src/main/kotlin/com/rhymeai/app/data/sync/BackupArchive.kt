package com.rhymeai.app.data.sync

import com.rhymeai.app.data.recording.RecordingTransitions

import com.rhymeai.app.data.repository.OneLinersStore
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.util.LyricsExporter
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.time.Instant
import java.time.ZoneId
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

/**
 * "Export all songs…" / "Import from file…": one zip that any storage provider can
 * hold. Layout: `manifest.json` (v4), `songs/<title or id>.txt`, `songs/<id>.json`,
 * `recordings/<projectId>/<fileName>`, `one-liners/<audioFileName>` (A42). Import reads only paths the verified
 * manifest names, so zip entry names never become file paths, and rejects any
 * archive holding an entry outside that layout.
 */
object BackupArchive {
    const val MANIFEST_ENTRY = "manifest.json"
    const val MIME_TYPE = "application/zip"
    private val unsafeFileNameCharacters = Regex("""[\\/:*?"<>|\p{Cntrl}]""")

    class Contents internal constructor(
        val manifest: SyncBlob,
        private val suppliedRecordings: Map<String, ByteArray>,
        internal val sourceZip: File? = null,
        private val recordingPaths: Map<String, String> = emptyMap(),
        /** A42: One Liner id to its audio entry, for each listed take the archive holds. */
        private val oneLinerAudioPaths: Map<String, String> = emptyMap(),
        private val suppliedOneLinerAudio: Map<String, ByteArray> = emptyMap()
    ) {
        private val manifestById = manifest.recordings.associateBy { it.id }

        fun readRecording(id: String, zip: ZipFile?): ByteArray? {
            if (zip == null) return suppliedRecordings[id]
            val path = recordingPaths[id] ?: return null
            return readAudio(zip, path, manifestById.getValue(id))
        }

        // Inspection uses the same verification as import and never caches audio payloads.
        val recordings: Map<String, ByteArray> = if (sourceZip == null) suppliedRecordings else
            object : AbstractMap<String, ByteArray>() {
                override fun get(key: String): ByteArray? =
                    if (key in recordingPaths) ZipFile(sourceZip).use { readRecording(key, it) } else null

                override val entries: Set<Map.Entry<String, ByteArray>> = object : AbstractSet<Map.Entry<String, ByteArray>>() {
                    override val size: Int get() = recordingPaths.size - damagedRecordings

                    override fun iterator(): Iterator<Map.Entry<String, ByteArray>> =
                        recordingPaths.keys.asSequence().mapNotNull { id ->
                            get(id)?.let { java.util.AbstractMap.SimpleImmutableEntry(id, it) }
                        }.iterator()
                }
            }

        val damagedIds: Set<String>
            get() = sourceZip?.let { file ->
                ZipFile(file).use { zip -> recordingPaths.keys.filterTo(HashSet()) { readRecording(it, zip) == null } }
            }.orEmpty()

        val damagedRecordings: Int get() = damagedIds.size

        /** The take's bytes when the archive holds them with the listed size and digest; null otherwise. */
        fun readOneLinerAudio(entry: SyncOneLiner, zip: ZipFile?): ByteArray? {
            val bytes = if (zip == null) suppliedOneLinerAudio[entry.id] else {
                val path = oneLinerAudioPaths[entry.id] ?: return null
                val zipEntry = zip.getEntry(path) ?: return null
                try {
                    zip.getInputStream(zipEntry).use { it.readBytesBounded(entry.audioBytes ?: return null) }
                } catch (_: IOException) {
                    return null
                } catch (_: DriveNetworkException) {
                    return null
                }
            }
            return bytes?.takeIf { it.size.toLong() == entry.audioBytes && BackupManifest.sha256Hex(it) == entry.audioSha256 }
        }
    }

    /**
     * A36/A39: export is the only place a display name becomes a file name, by the one
     * allocator both platforms share (pinned by `shared/fixtures/archive-names-v1.json`).
     * Within each song, recordings are visited by precedence time, then id; each takes its
     * sanitized display name ("/" and "\\" and leading dots become "_"), or else
     * "<stem> 2<ext>", "<stem> 3<ext>", … (the first free counter); "taken" compares NFC,
     * lowercased names; nothing is reserved ahead of its turn; the stem is cut so the
     * whole name fits 240 UTF-8 bytes. The reader applies the same rule to find each
     * recording's audio by id; these names never feed back into the recordings.
     */
    internal fun exportNames(entries: List<RecordingManifestEntry>): Map<String, String> {
        val names = HashMap<String, String>()
        for ((_, song) in entries.groupBy { it.projectId }) {
            val taken = HashSet<String>()
            for (entry in song.sortedWith(compareBy<RecordingManifestEntry> { it.precedenceTime }.thenBy { it.id })) {
                val name = sanitizeArchiveName(entry.fileName)
                // The extension is the text after the last dot only when it is 1-16 UTF-8 bytes and
                // leaves a stem; otherwise the whole name is the stem.
                val dot = name.lastIndexOf('.')
                val after = if (dot > 0) name.substring(dot + 1) else ""
                val (stem, extension) = if (after.isNotEmpty() && after.toByteArray().size <= MAX_EXTENSION_BYTES) {
                    name.substring(0, dot) to name.substring(dot)
                } else {
                    name to ""
                }
                var n = 1
                var candidate: String
                while (true) {
                    val suffix = (if (n == 1) "" else " $n") + extension
                    candidate = fitBytes(stem, SyncIdentity.MAX_RECORDING_FILE_NAME_BYTES - suffix.toByteArray().size) + suffix
                    if (taken.add(archiveNameKey(candidate))) break
                    n++
                }
                names[entry.id] = candidate
            }
        }
        return names
    }

    private fun sanitizeArchiveName(name: String): String {
        val separated = name.replace('/', '_').replace('\\', '_')
        val dots = separated.takeWhile { it == '.' }.length
        return "_".repeat(dots) + separated.substring(dots)
    }

    /** NFC, then Unicode default lowercasing (not full case folding: "İ", "ı" and "i" stay distinct). */
    private fun archiveNameKey(name: String): String =
        java.text.Normalizer.normalize(name, java.text.Normalizer.Form.NFC).lowercase(java.util.Locale.ROOT)

    /** [text] cut to at most [maxBytes] UTF-8 bytes at a whole code point. */
    private fun fitBytes(text: String, maxBytes: Int): String {
        var end = text.length
        // Never below one code point.
        val first = if (text.isEmpty()) 0 else text.offsetByCodePoints(0, 1)
        while (end > first && text.substring(0, end).toByteArray().size > maxBytes) end = text.offsetByCodePoints(end, -1)
        return text.substring(0, end)
    }

    private const val MAX_EXTENSION_BYTES = 16

    data class ExportSummary(val songs: Int, val recordings: Int, val skippedLargeRecordings: Int, val oneLiners: Int = 0)

    data class ImportSummary(
        val songs: Int,
        val recordingsAdded: Int,
        val damagedRecordings: Int,
        val skippedLargeRecordings: Int,
        /** A41: songs (here or in the archive) whose unknown time lost to a deletion, kept aside. */
        val songsSetAside: Int = 0,
        /** A42: One Liners the archive lists (active and in Trash), and takes it added here. */
        val oneLiners: Int = 0,
        val oneLinerAudioAdded: Int = 0
    )

    /**
     * Every entry must be `manifest.json` or sit under `songs/`, `recordings/` or `one-liners/`, with no
     * `..` segment, absolute path, drive letter or backslash; anything else rejects the archive.
     */
    internal fun isAllowedEntryName(name: String): Boolean {
        if (name.isEmpty() || name.startsWith("/") || '\\' in name || Regex("^[A-Za-z]:").containsMatchIn(name)) return false
        if (name.split('/').any { it == ".." || it == "." }) return false
        return name == MANIFEST_ENTRY || name.startsWith("songs/") || name.startsWith("recordings/") ||
            name.startsWith("${OneLinerMerger.ARCHIVE_FOLDER}/")
    }

    fun fileName(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): String =
        "WritersBlock-backup-${Instant.ofEpochMilli(nowMillis).atZone(zone).toLocalDate()}.zip"

    internal fun write(
        output: OutputStream,
        blob: SyncBlob,
        files: List<LocalRecordingFile>,
        savedAtMillis: Long,
        clientId: String,
        oneLinerAudio: Map<String, File> = emptyMap()
    ): ExportSummary = write(blob, files, savedAtMillis, clientId, oneLinerAudio) { output }

    internal fun write(
        blob: SyncBlob,
        files: List<LocalRecordingFile>,
        savedAtMillis: Long,
        clientId: String,
        /** A42: One Liner id to the file its listed audio digest describes. */
        oneLinerAudio: Map<String, File> = emptyMap(),
        openOutput: () -> OutputStream
    ): ExportSummary {
        // Entries come from snapshotLocalRecordings, so each carries its stored precedence time.
        val included = files.filter { !it.inTrash && it.entry.isTransferable }
        // A42: a take is listed as backed up only when its audio goes into this archive.
        fun withArchivedAudio(entry: SyncOneLiner) = if (entry.hasBackedUpAudio && entry.id in oneLinerAudio) entry else entry.withoutAudio()
        val manifest = blob.copy(
            recordings = included.map { it.entry },
            oneLiners = blob.oneLiners.map(::withArchivedAudio),
            trashedOneLiners = blob.trashedOneLiners.map(::withArchivedAudio)
        )
        val manifestBytes = BackupManifest.encode(manifest, savedAtMillis, clientId)
        if (manifestBytes.size > DriveSyncService.MAX_SYNC_BLOB_BYTES) {
            throw IOException("The backup manifest exceeds 16 MiB. Export individual songs instead.")
        }
        val names = exportNames(manifest.recordings)
        ZipOutputStream(openOutput()).use { zip ->
            zip.putNextEntry(ZipEntry(MANIFEST_ENTRY))
            zip.write(manifestBytes)
            zip.closeEntry()
            val usedNames = HashSet<String>()
            for (project in blob.projects) {
                val base = project.title.replace(unsafeFileNameCharacters, "_").trim().take(80).ifBlank { project.id }
                val name = generateSequence(1) { it + 1 }
                    .map { if (it == 1) base else "$base ($it)" }
                    .first { usedNames.add(it.lowercase()) }
                zip.putNextEntry(ZipEntry("songs/$name.txt"))
                zip.write(LyricsExporter.buildTxt(project))
                zip.closeEntry()
                zip.putNextEntry(ZipEntry("songs/${project.id}.json"))
                zip.write(LyricsExporter.buildJson(project))
                zip.closeEntry()
            }
            for (recording in included) {
                zip.putNextEntry(ZipEntry("recordings/${recording.entry.projectId}/${names.getValue(recording.entry.id)}"))
                zip.write(RecordingFileStore.readForUpload(recording.file, recording.entry))
                zip.closeEntry()
            }
            // One entry per audio file, verified against the digest the manifest lists.
            val written = HashSet<String>()
            for (entry in manifest.oneLiners + manifest.trashedOneLiners) {
                if (!entry.hasBackedUpAudio) continue
                val path = OneLinerMerger.archivePath(entry.line.audioFileName!!)
                if (!written.add(path)) continue
                val bytes = oneLinerAudio.getValue(entry.id).readBytes()
                if (bytes.size.toLong() != entry.audioBytes || BackupManifest.sha256Hex(bytes) != entry.audioSha256) {
                    throw IOException("A One Liner's audio changed while it was exported. Export again.")
                }
                zip.putNextEntry(ZipEntry(path))
                zip.write(bytes)
                zip.closeEntry()
            }
        }
        return ExportSummary(
            blob.projects.size, included.size, files.count { !it.inTrash } - included.size,
            oneLiners = manifest.oneLiners.size + manifest.trashedOneLiners.size
        )
    }

    /** Accepts an exported zip or a bare v4 `manifest.json`; throws [DamagedBackupException] otherwise. */
    fun read(file: File): Contents {
        val isZip = file.inputStream().use { input ->
            val magic = ByteArray(2)
            input.read(magic) == 2 && magic[0] == 'P'.code.toByte() && magic[1] == 'K'.code.toByte()
        }
        if (!isZip) {
            if (file.length() > DriveSyncService.MAX_SYNC_BLOB_BYTES) throw DamagedBackupException()
            return Contents(BackupManifest.decode(file.readBytes()), emptyMap())
        }
        return try {
            ZipFile(file).use { zip ->
                zip.entries().asSequence().forEach { if (!isAllowedEntryName(it.name)) throw DamagedBackupException() }
                val manifestEntry = zip.getEntry(MANIFEST_ENTRY) ?: throw DamagedBackupException()
                val manifest = BackupManifest.decode(
                    zip.getInputStream(manifestEntry).use { it.readBytesBounded(DriveSyncService.MAX_SYNC_BLOB_BYTES) }
                )
                val names = exportNames(manifest.recordings)
                val recordingPaths = HashMap<String, String>()
                for (entry in manifest.recordings.filter { it.isTransferable }) {
                    val path = "recordings/${entry.projectId}/${names.getValue(entry.id)}"
                    if (zip.getEntry(path) != null) recordingPaths[entry.id] = path
                }
                // A42: names were validated as safe basenames when the manifest was decoded.
                val oneLinerPaths = (manifest.oneLiners + manifest.trashedOneLiners)
                    .filter { it.hasBackedUpAudio }
                    .associate { it.id to OneLinerMerger.archivePath(it.line.audioFileName!!) }
                    .filterValues { zip.getEntry(it) != null }
                Contents(manifest, emptyMap(), file, recordingPaths, oneLinerPaths)
            }
        } catch (e: DamagedBackupException) {
            throw e
        } catch (e: UnsupportedBackupVersionException) {
            throw e
        } catch (e: Exception) {
            throw DamagedBackupException(e)
        }
    }

    private fun readAudio(zip: ZipFile, path: String, entry: RecordingManifestEntry): ByteArray? {
        val zipEntry = zip.getEntry(path) ?: return null
        if (zipEntry.size >= 0L && zipEntry.size != entry.sizeBytes) return null
        val bytes = try {
            zip.getInputStream(zipEntry).use { it.readBytesBounded(entry.sizeBytes) }
        } catch (_: IOException) {
            return null
        } catch (_: DriveNetworkException) {
            return null
        }
        return bytes.takeIf { it.size.toLong() == entry.sizeBytes && BackupManifest.sha256Hex(it) == entry.sha256 }
    }

    /** Merges imported songs, trash and tombstones; adds recordings this device lacks and never replaces one. */
    internal suspend fun import(
        contents: Contents,
        repository: ProjectRepository,
        filesDir: File,
        oneLiners: OneLinersStore? = null
    ): ImportSummary {
        // Finish or roll back an interrupted restore before reading what is on disk.
        RecordingFileStore.recoverInterruptedRestores(filesDir)
        val setAsideBefore = repository.recoveredSongs().size
        val base = repository.snapshotLocalSyncBase()
        val localFiles = snapshotLocalRecordings(repository, filesDir, base.pendingIds)
        // Gather this device (live and Trash recordings) and the archive, then resolve once.
        // A32: missing precedence times are fixed (and persisted) before anything is compared.
        val inputs = repository.establishPrecedence(
            listOf(base.blob.copy(recordings = localFiles.map { it.entry }), contents.manifest), System.currentTimeMillis()
        )
        val gathered = SyncMerger.gather(*inputs.toTypedArray())
        val merged = SyncMerger.resolve(gathered)
        // A recording held here, live or in Trash, is never imported again.
        val local = localFiles.mapTo(HashSet()) { it.entry.id }
        val imported = contents.manifest.recordings.associateBy { it.id }
        // The merged entry, with its established time, is published as `<id>.<ext>` with its
        // display name; its audio is found by id and verified on publication.
        val wanted = merged.recordings.filter { it.id in imported && it.id !in local }
        var added = 0
        var damagedOrMissing = 0
        contents.sourceZip?.let(::ZipFile).use { zip ->
            for (entry in wanted) {
                if (!imported.getValue(entry.id).isTransferable) continue
                val bytes = contents.readRecording(entry.id, zip)
                if (bytes == null) {
                    damagedOrMissing++
                    continue
                }
                // Publish each verified payload before reading the next one.
                if (RecordingFileStore.importVerified(repository, filesDir, entry, bytes, RecordingRecord.IMPORTED)) added++
            }
        }
        // The apply needs the last reconciliation to still hold (it throws otherwise).
        RecordingTransitions.reconcile(repository, filesDir)
        // A41: every losing repaired version is kept (and read back) before the apply removes any.
        repository.setAsideRepairedLosers(gathered, merged, heldHere = null)
        repository.applySyncResult(gathered, base)
        quarantineDeletedRecordings(repository, filesDir)
        // A42: takes this device lacks are placed (verified, never replacing a file) before the rows.
        var oneLinerAudioAdded = 0
        if (oneLiners != null) {
            val listed = contents.manifest.oneLiners + contents.manifest.trashedOneLiners
            contents.sourceZip?.let(::ZipFile).use { zip ->
                for (entry in listed) {
                    val name = entry.line.audioFileName ?: continue
                    if (!entry.hasBackedUpAudio || oneLiners.hasAudio(name)) continue
                    val bytes = contents.readOneLinerAudio(entry, zip)
                    if (bytes == null) {
                        damagedOrMissing++
                        continue
                    }
                    if (oneLiners.placeAudio(name, bytes, entry.audioSha256!!)) oneLinerAudioAdded++
                }
            }
            oneLiners.applySync(contents.manifest.oneLiners, contents.manifest.trashedOneLiners)
        }
        return ImportSummary(
            songs = contents.manifest.projects.size,
            recordingsAdded = added,
            damagedRecordings = damagedOrMissing,
            skippedLargeRecordings = contents.manifest.recordings.count { !it.isTransferable },
            songsSetAside = repository.recoveredSongs().size - setAsideBefore,
            oneLiners = contents.manifest.oneLiners.size + contents.manifest.trashedOneLiners.size,
            oneLinerAudioAdded = oneLinerAudioAdded
        )
    }
}
