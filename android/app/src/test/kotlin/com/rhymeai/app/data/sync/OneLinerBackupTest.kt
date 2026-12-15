package com.rhymeai.app.data.sync

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import com.rhymeai.app.data.model.OneLiner
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.model.TRASH_RETENTION_MILLIS
import com.rhymeai.app.data.repository.OneLinersStore
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.util.ProsodyAnalyzer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import java.io.File
import java.util.zip.ZipFile
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertTrue

/** A42: One Liners in manifest v4, the export archive and Drive backup. */
class OneLinerBackupTest {
    private val root = kotlin.io.path.createTempDirectory("rhymeai-one-liner-backup").toFile()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val now = 1_792_702_991_000L

    @AfterTest
    fun tearDown() {
        scope.cancel()
        root.deleteRecursively()
    }

    private inner class Device(val name: String) {
        val filesDir = File(root, "$name-files").also { it.mkdirs() }
        private val dataStore = PreferenceDataStoreFactory.create(scope = scope) { File(root, "$name.preferences_pb") }
        val repository = ProjectRepository(dataStore, BackupServiceTest.MemoryKeyStore())
        val store = OneLinersStore(dataStore, File(filesDir, OneLinersStore.AUDIO_FOLDER))
        fun service(drive: DriveClient) = DriveSyncService(
            filesDir, BackupServiceTest.MemoryKeyStore(), drive, BackupServiceTest.FakeAuthorizer(),
            clientId = { name }, now = { now }, oneLiners = { store }
        )

        /** A saved line with its take, as the recorder leaves it. */
        suspend fun recorded(text: String, audio: ByteArray, createdAt: Long): OneLiner {
            val take = File(store.pendingRoot, "${java.util.UUID.randomUUID()}.m4a").apply { parentFile!!.mkdirs(); writeBytes(audio) }
            return store.add(text, take, audioDurationMs = 1_500L, now = createdAt)
        }
    }

    private fun line(id: String, text: String, createdAt: Long = 1_000L, audio: String? = null) =
        OneLiner(id = id, createdAt = createdAt, audioFileName = audio).withText(text)

    private fun active(id: String, text: String, createdAt: Long = 1_000L) = SyncOneLiner(line(id, text, createdAt))
    private fun trashed(id: String, text: String, trashedAt: Long, createdAt: Long = 1_000L) =
        SyncOneLiner(line(id, text, createdAt), trashedAt = trashedAt)

    private fun encodeWith(oneLiners: List<SyncOneLiner> = emptyList(), trashed: List<SyncOneLiner> = emptyList()) =
        BackupManifest.encode(
            SyncBlob(projects = listOf(SongProject(id = "s", title = "Song", updatedAt = 10L)), oneLiners = oneLiners, trashedOneLiners = trashed),
            savedAtMillis = 1_000L, clientId = "device"
        )

    /** Rewrites one manifest field and re-hashes it, so only the field's own validity is tested. */
    private fun rehashed(bytes: ByteArray, transform: (JsonObject) -> JsonObject): ByteArray {
        val body = transform(JsonObject(Json.parseToJsonElement(bytes.decodeToString()).jsonObject - BackupManifest.HASH_KEY))
        val hash = BackupManifest.sha256Hex(BackupManifest.canonical(body).toByteArray())
        return BackupManifest.canonical(JsonObject(body + (BackupManifest.HASH_KEY to JsonPrimitive(hash)))).toByteArray()
    }

    private fun withItem(bytes: ByteArray, key: String, change: (JsonObject) -> JsonObject) = rehashed(bytes) { body ->
        val items = body.getValue(key).jsonArray
        JsonObject(body + (key to JsonArray(listOf(change(items.first().jsonObject)) + items.drop(1))))
    }

    // --- Manifest ---

    @Test
    fun emptyOneLinersAreLeftOutOfTheManifest() {
        val text = encodeWith().decodeToString()
        assertFalse("oneLiners" in text)
        assertFalse("trashedOneLiners" in text)
        val decoded = BackupManifest.decode(encodeWith())
        assertTrue(decoded.oneLiners.isEmpty() && decoded.trashedOneLiners.isEmpty())
    }

    @Test
    fun oneLinersRoundTripInCanonicalOrderWithOptionalKeysOnlyWhenSet() {
        val digest = "a".repeat(64)
        val withAudio = SyncOneLiner(
            OneLiner(id = "l1", createdAt = 2_000L, audioFileName = "take.m4a", audioDurationMs = 3_200L, usedInProjectId = "s").withText("Coffee gone cold"),
            audioBytes = 42L, audioSha256 = digest
        )
        val typed = active("l2", "Midnight rain", createdAt = 1_000L)
        val binned = trashed("l3", "Gone for now", trashedAt = 5_000L)
        val bytes = encodeWith(listOf(withAudio, typed), listOf(binned))
        val text = bytes.decodeToString()

        assertTrue(
            """"oneLiners":[{"audioBytes":42,"audioDurationMs":3200,"audioFileName":"take.m4a","audioSha256":"$digest","createdAt":2000,"id":"l1","text":"Coffee gone cold","usedInProjectId":"s"},""" +
                """{"audioDurationMs":0,"createdAt":1000,"id":"l2","text":"Midnight rain"}]""" in text,
            text
        )
        assertTrue(""""trashedOneLiners":[{"audioDurationMs":0,"createdAt":1000,"id":"l3","text":"Gone for now","trashedAt":5000}]""" in text, text)

        val decoded = BackupManifest.decode(bytes)
        assertEquals(listOf(withAudio, typed), decoded.oneLiners)
        assertEquals(listOf(binned), decoded.trashedOneLiners)
        // Prosody is recomputed from the words on decode.
        assertEquals(ProsodyAnalyzer.analyzeLine("Coffee gone cold").syllableCount, decoded.oneLiners.first().line.syllableCount)
        assertTrue(decoded.oneLiners.first().line.rhymeKeys.isNotEmpty())
        // The hash is stable: decode and encode give the same bytes.
        assertContentEquals(bytes, BackupManifest.encode(decoded, decoded.savedAt, decoded.savedByClientId))
        assertEquals(BackupManifest.hashOf(bytes), BackupManifest.hashOf(encodeWith(listOf(withAudio, typed), listOf(binned))))
    }

    @Test
    fun malformedOneLinerItemsMakeTheWholeManifestDamaged() {
        val valid = encodeWith(listOf(SyncOneLiner(line("l1", "words", audio = "take.m4a"), 4L, "b".repeat(64))), listOf(trashed("l2", "x", 9L)))
        BackupManifest.decode(valid)
        val broken = listOf(
            withItem(valid, "oneLiners") { JsonObject(it + ("trashedAt" to JsonPrimitive(5L))) },
            withItem(valid, "trashedOneLiners") { JsonObject(it - "trashedAt") },
            withItem(valid, "oneLiners") { JsonObject(it - "audioSha256") },
            withItem(valid, "oneLiners") { JsonObject(it + ("audioSha256" to JsonPrimitive("ABC"))) },
            withItem(valid, "oneLiners") { JsonObject(it + ("audioFileName" to JsonPrimitive("../escape.m4a"))) },
            withItem(valid, "oneLiners") { JsonObject(it + ("audioFileName" to JsonPrimitive("dir/take.m4a"))) },
            withItem(valid, "oneLiners") { JsonObject(it + ("createdAt" to JsonPrimitive("2000"))) },
            withItem(valid, "oneLiners") { JsonObject(it - "text") },
            withItem(valid, "oneLiners") { JsonObject(it + ("audioBytes" to JsonPrimitive(RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES + 1))) },
            withItem(valid, "oneLiners") { JsonObject(it + ("id" to JsonPrimitive(""))) },
            rehashed(valid) { body -> JsonObject(body + ("oneLiners" to JsonPrimitive("nope"))) },
            rehashed(valid) { body ->
                val item = body.getValue("oneLiners").jsonArray.first()
                JsonObject(body + ("oneLiners" to JsonArray(listOf(item, item))))
            }
        )
        broken.forEach { bytes -> assertFailsWith<DamagedBackupException>(bytes.decodeToString()) { BackupManifest.decode(bytes) } }
        // A fractional number cannot even be written canonically.
        assertFailsWith<IllegalArgumentException> {
            BackupManifest.canonical(JsonObject(mapOf("createdAt" to JsonPrimitive(1.5))))
        }
    }

    @Test
    fun audioNamesArchivePathsAndDriveNamesAreSafe() {
        assertEquals("one-liners/take.m4a", OneLinerMerger.archivePath("take.m4a"))
        assertEquals("ol_6f1c2b9e", OneLinerMerger.driveName("6f1c2b9e"))
        listOf("", ".", "..", "../take.m4a", "a/b.m4a", "a\\b.m4a", "take..m4a", "bad\u0000.m4a", "pending", "Deleting").forEach { name ->
            assertFailsWith<IllegalArgumentException>(name) { OneLinerMerger.archivePath(name) }
            assertFalse(OneLinerMerger.isSafeAudioFileName(name))
        }
        assertFailsWith<IllegalArgumentException> { OneLinerMerger.driveName("a/b") }
        assertTrue(BackupArchive.isAllowedEntryName("one-liners/take.m4a"))
        assertFalse(BackupArchive.isAllowedEntryName("one-liners/../manifest.json"))
    }

    // --- Merge rules ---

    private fun merge(
        local: SyncBlob,
        remote: SyncBlob,
        ledger: OneLinerLedger = OneLinerLedger(),
        heldHere: Set<String> = local.trashedOneLiners.mapTo(HashSet()) { it.id }
    ) = OneLinerMerger.resolve(SyncMerger.gather(local, remote), ledger, now, heldHere)

    @Test
    fun thisDevicesWordsWinAndRemoteOnlyLinesArrive() {
        val merged = merge(
            SyncBlob(oneLiners = listOf(active("a", "edited here"))),
            SyncBlob(oneLiners = listOf(active("a", "older words"), active("b", "from the other phone", createdAt = 2_000L)))
        )
        assertEquals(listOf("from the other phone", "edited here"), merged.oneLiners.map { it.line.text })
    }

    @Test
    fun trashWinsOverActiveUnlessRestoredHereLater() {
        val local = SyncBlob(oneLiners = listOf(active("a", "line")))
        val remote = SyncBlob(trashedOneLiners = listOf(trashed("a", "line", trashedAt = now - 1_000L)))
        val binned = merge(local, remote)
        assertTrue(binned.oneLiners.isEmpty())
        assertEquals(listOf("a"), binned.trashedOneLiners.map { it.id })

        val restored = merge(local, remote, OneLinerLedger(restoredAt = mapOf("a" to now - 500L)))
        assertEquals(listOf("a"), restored.oneLiners.map { it.id })
        assertTrue(restored.trashedOneLiners.isEmpty())

        // A Trash time after that restore wins again.
        val trashedAgain = merge(local, SyncBlob(trashedOneLiners = listOf(trashed("a", "line", trashedAt = now - 100L))),
            OneLinerLedger(restoredAt = mapOf("a" to now - 500L)))
        assertTrue(trashedAgain.oneLiners.isEmpty())
    }

    @Test
    fun remoteTrashBinsThisDevicesEditWithoutReplacingItsWords() {
        val merged = merge(
            SyncBlob(oneLiners = listOf(active("a", "edited here"))),
            SyncBlob(trashedOneLiners = listOf(trashed("a", "older words", trashedAt = now - 1_000L)))
        )
        assertTrue(merged.oneLiners.isEmpty())
        assertEquals(listOf(Triple("a", "edited here", now - 1_000L)), merged.trashedOneLiners.map { Triple(it.id, it.line.text, it.trashedAt) })

        // A newer remote Trash time over this device's own Trash copy keeps this device's words too.
        val rebinned = merge(
            SyncBlob(trashedOneLiners = listOf(trashed("a", "edited here", trashedAt = now - 2_000L))),
            SyncBlob(trashedOneLiners = listOf(trashed("a", "older words", trashedAt = now - 1_000L)))
        )
        assertEquals(listOf("edited here" to now - 1_000L), rebinned.trashedOneLiners.map { it.line.text to it.trashedAt })
    }

    @Test
    fun newestTrashTimeWinsAndExpiredRemoteTrashIsDropped() {
        val merged = merge(
            SyncBlob(trashedOneLiners = listOf(trashed("a", "line", trashedAt = now - 2_000L))),
            SyncBlob(trashedOneLiners = listOf(trashed("a", "line", trashedAt = now - 1_000L), trashed("old", "long gone", trashedAt = now - TRASH_RETENTION_MILLIS - 1L)))
        )
        assertEquals(listOf("a" to now - 1_000L), merged.trashedOneLiners.map { it.id to it.trashedAt })

        // Held here, an expired copy waits for this device's purge (which removes its audio too).
        val held = merge(SyncBlob(trashedOneLiners = listOf(trashed("old", "long gone", trashedAt = now - TRASH_RETENTION_MILLIS - 1L))), SyncBlob())
        assertEquals(listOf("old"), held.trashedOneLiners.map { it.id })
    }

    @Test
    fun deletedForeverHereKeepsOlderCopiesAwayButNotNewerOnes() {
        val ledger = OneLinerLedger(deletedAt = mapOf("a" to now - 1_000L, "b" to now - 1_000L))
        val merged = merge(
            SyncBlob(),
            SyncBlob(
                oneLiners = listOf(active("b", "made again later", createdAt = now - 10L)),
                trashedOneLiners = listOf(trashed("a", "deleted", trashedAt = now - 5_000L))
            ),
            ledger
        )
        assertTrue(merged.trashedOneLiners.isEmpty())
        assertEquals(listOf("b"), merged.oneLiners.map { it.id })
    }

    @Test
    fun audioMetadataIsCarriedFromAnotherCopyOfTheSameTake() {
        val digest = "c".repeat(64)
        val merged = merge(
            SyncBlob(oneLiners = listOf(SyncOneLiner(line("a", "mine", audio = "take.m4a")))),
            SyncBlob(oneLiners = listOf(SyncOneLiner(line("a", "theirs", audio = "take.m4a"), 9L, digest)))
        )
        val kept = merged.oneLiners.single()
        assertEquals("mine", kept.line.text)
        assertEquals(digest, kept.audioSha256)
        assertEquals(9L, kept.audioBytes)
    }

    @Test
    fun ledgerEntriesLapseOnceEveryTrashCopyTheyBeatHasExpired() {
        val ledger = OneLinerLedger(restoredAt = mapOf("a" to now - TRASH_RETENTION_MILLIS - 1L, "b" to now), deletedAt = mapOf("c" to now))
        assertEquals(OneLinerLedger(restoredAt = mapOf("b" to now), deletedAt = mapOf("c" to now)), ledger.prune(now))
    }

    // --- Store ---

    @Test
    fun applyKeepsNewerLocalEditsAndRecomputedProsody() = runBlocking<Unit> {
        val device = Device("apply")
        val mine = device.store.add("edited on this phone", now = 1_000L)
        val incoming = SyncOneLiner(mine.copy(text = "stale words"), trashedAt = null)
        val other = active("other", "brand new line", createdAt = 2_000L)

        val (lines, trash) = device.store.applySync(listOf(incoming, other), emptyList(), now)

        assertEquals(listOf("edited on this phone", "brand new line"), lines.map { it.text })
        assertTrue(trash.isEmpty())
        val stored = device.store.all().first { it.id == "other" }
        assertEquals(ProsodyAnalyzer.analyzeLine("brand new line").syllableCount, stored.syllableCount)
    }

    @Test
    fun applyKeepsTheLocalEditWhenARemoteTrashCopyWins() = runBlocking<Unit> {
        val device = Device("apply-trash")
        val mine = device.store.add("edited on this phone", now = 1_000L)
        val incoming = SyncOneLiner(mine.copy(text = "stale words"), trashedAt = now - 1_000L)

        val (lines, trash) = device.store.applySync(emptyList(), listOf(incoming), now)

        assertTrue(lines.isEmpty())
        assertEquals(listOf(Triple(mine.id, "edited on this phone", now - 1_000L)), trash.map { Triple(it.line.id, it.line.text, it.deletedAt) })
        assertTrue(device.store.all().none { it.id == mine.id })
    }

    @Test
    fun restoreHereOutlivesAnOlderTrashCopyAndDeleteForeverIsNotUndone() = runBlocking<Unit> {
        // The ledger keeps real times (it lapses by the wall clock), so this test uses them too.
        val base = System.currentTimeMillis() - 10_000L
        val device = Device("ledger")
        val kept = device.store.add("bring me back", now = base)
        val gone = device.store.add("delete me", now = base)
        device.store.trash(kept.id, now = base + 2_000L)
        device.store.restore(kept.id, now = base + 3_000L)
        device.store.trash(gone.id, now = base + 2_000L)
        assertTrue(device.store.permanentlyDelete(gone.id))

        // Another device still holds both in Trash, from before the restore and the delete.
        device.store.applySync(
            emptyList(),
            listOf(SyncOneLiner(kept, trashedAt = base + 2_500L), SyncOneLiner(gone, trashedAt = base + 2_000L)),
            now = System.currentTimeMillis()
        )

        assertEquals(listOf(kept.id), device.store.all().map { it.id })
        assertTrue(device.store.trashed().isEmpty())
    }

    @Test
    fun applyNeverRemovesAudioAndPlacingAudioNeverReplacesOrAcceptsWrongBytes() = runBlocking<Unit> {
        val device = Device("audio")
        val line = device.recorded("with a take", "take-bytes".toByteArray(), createdAt = 1_000L)
        val file = device.store.audioFile(line.audioFileName!!)
        device.store.applySync(emptyList(), listOf(SyncOneLiner(line, trashedAt = 2_000L)), now = 3_000L)
        assertTrue(file.isFile)
        assertEquals(listOf(line.id), device.store.trashed().map { it.line.id })

        val other = "other".toByteArray()
        assertFalse(device.store.placeAudio(line.audioFileName!!, other, BackupManifest.sha256Hex(other)))
        assertEquals("take-bytes", file.readText())
        assertFailsWith<java.io.IOException> { device.store.placeAudio("new.m4a", other, "0".repeat(64)) }
        assertFalse(device.store.hasAudio("new.m4a"))
        assertFailsWith<IllegalArgumentException> { device.store.placeAudio("../x.m4a", other, BackupManifest.sha256Hex(other)) }
    }

    // --- Drive ---

    @Test
    fun driveBackupCarriesOneLinersAndTheirAudioToAnotherDevice() = runBlocking<Unit> {
        val drive = BackupServiceTest.FakeDrive()
        val phone = Device("phone")
        val audio = "riff-take".toByteArray()
        val withTake = phone.recorded("Coffee gone cold", audio, createdAt = 1_000L)
        val binned = phone.store.add("Old idea", now = 900L)
        phone.store.trash(binned.id, now = now - 1_000L)

        assertIs<SyncResult.Success>(phone.service(drive).backUp(phone.repository))

        val manifest = BackupManifest.decode(drive.bytes(BackupManifest.FILE_NAME)!!)
        assertEquals(listOf(withTake.id), manifest.oneLiners.map { it.id })
        assertEquals(BackupManifest.sha256Hex(audio), manifest.oneLiners.single().audioSha256)
        assertEquals(listOf(binned.id to now - 1_000L), manifest.trashedOneLiners.map { it.id to it.trashedAt })
        val stored = drive.file("ol_${withTake.id}")!!
        assertContentEquals(audio, stored.bytes)
        assertEquals(withTake.id, stored.appProperties["id"])

        val tablet = Device("tablet")
        assertIs<SyncResult.Success>(tablet.service(drive).restore(tablet.repository))
        val restored = tablet.store.all().single()
        assertEquals(withTake.copy(), restored)
        assertContentEquals(audio, tablet.store.audioFile(restored.audioFileName!!).readBytes())
        assertEquals(listOf(binned.id), tablet.store.trashed().map { it.line.id })

        // A backup from the tablet uploads nothing new: the take is already in Drive, and the manifest is updated in place.
        val uploads = drive.uploads
        assertIs<SyncResult.Success>(tablet.service(drive).backUp(tablet.repository))
        assertEquals(1, drive.count("ol_${withTake.id}"))
        assertEquals(uploads, drive.uploads)
    }

    @Test
    fun aDeviceWithoutOneLinersKeepsDrivesOneLinersInTheManifest() = runBlocking<Unit> {
        val drive = BackupServiceTest.FakeDrive()
        val phone = Device("keeper")
        phone.store.add("Keep me", now = 1_000L)
        assertIs<SyncResult.Success>(phone.service(drive).backUp(phone.repository))

        val legacyDevice = Device("legacy")
        val service = DriveSyncService(
            legacyDevice.filesDir, BackupServiceTest.MemoryKeyStore(), drive, BackupServiceTest.FakeAuthorizer(),
            clientId = { "legacy" }, now = { now }
        )
        legacyDevice.repository.saveProjects(listOf(SongProject(id = "s", title = "Song", updatedAt = 5L)))
        assertIs<SyncResult.Success>(service.backUp(legacyDevice.repository))
        assertEquals(listOf("Keep me"), BackupManifest.decode(drive.bytes(BackupManifest.FILE_NAME)!!).oneLiners.map { it.line.text })
    }

    // --- Archive ---

    @Test
    fun exportArchiveCarriesOneLinerAudioAndImportPlacesIt() = runBlocking<Unit> {
        val phone = Device("export")
        val audio = "archived-take".toByteArray()
        val withTake = phone.recorded("Neon on the wet street", audio, createdAt = 1_000L)
        phone.store.add("Typed only", now = 2_000L)
        val snapshot = phone.store.syncSnapshot()
        val archive = File(root, "backup.zip")
        val summary = archive.outputStream().use { output ->
            BackupArchive.write(
                output, SyncBlob(oneLiners = snapshot.active, trashedOneLiners = snapshot.trashed), emptyList(),
                savedAtMillis = now, clientId = "export", oneLinerAudio = snapshot.audioFiles
            )
        }
        assertEquals(2, summary.oneLiners)
        ZipFile(archive).use { zip ->
            assertContentEquals(audio, zip.getInputStream(zip.getEntry("one-liners/${withTake.audioFileName}")).readBytes())
        }

        val fresh = Device("import")
        val result = BackupArchive.import(BackupArchive.read(archive), fresh.repository, fresh.filesDir, fresh.store)
        assertEquals(2, result.oneLiners)
        assertEquals(1, result.oneLinerAudioAdded)
        assertEquals(listOf("Typed only", "Neon on the wet street"), fresh.store.all().map { it.text })
        assertContentEquals(audio, fresh.store.audioFile(withTake.audioFileName!!).readBytes())
    }

    @Test
    fun anArchiveTakeThatDoesNotMatchItsDigestIsNotPlaced() = runBlocking<Unit> {
        val phone = Device("tampered-export")
        val withTake = phone.recorded("Line", "good".toByteArray(), createdAt = 1_000L)
        val snapshot = phone.store.syncSnapshot()
        val archive = File(root, "tampered.zip")
        archive.outputStream().use { output ->
            BackupArchive.write(output, SyncBlob(oneLiners = snapshot.active), emptyList(), now, "x", snapshot.audioFiles)
        }
        // Swap the take's bytes for others of the same length.
        val rewritten = File(root, "rewritten.zip")
        ZipFile(archive).use { zip ->
            java.util.zip.ZipOutputStream(rewritten.outputStream()).use { out ->
                zip.entries().asSequence().forEach { entry ->
                    out.putNextEntry(java.util.zip.ZipEntry(entry.name))
                    out.write(if (entry.name.startsWith("one-liners/")) "evil".toByteArray() else zip.getInputStream(entry).readBytes())
                    out.closeEntry()
                }
            }
        }
        val fresh = Device("tampered-import")
        val result = BackupArchive.import(BackupArchive.read(rewritten), fresh.repository, fresh.filesDir, fresh.store)
        assertEquals(1, result.damagedRecordings)
        assertEquals(0, result.oneLinerAudioAdded)
        assertFalse(fresh.store.hasAudio(withTake.audioFileName!!))
        // The row is kept and still names its take; only the unverified bytes stay out.
        assertEquals(withTake.audioFileName, fresh.store.all().single().audioFileName)
    }
}
