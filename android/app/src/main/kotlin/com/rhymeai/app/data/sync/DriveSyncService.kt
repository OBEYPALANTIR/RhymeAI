package com.rhymeai.app.data.sync

import android.app.PendingIntent
import android.content.Context
import android.util.Log
import com.google.android.gms.auth.GoogleAuthUtil
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Scope
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.repository.ProjectRepository
import com.rhymeai.app.data.repository.SecureKeyStore
import com.rhymeai.app.data.recording.RecordingCatalog
import com.rhymeai.app.data.recording.RecordingFiles
import com.rhymeai.app.data.recording.RecordingTransitions
import com.rhymeai.app.data.repository.OneLinersStore
import com.rhymeai.app.service.VoiceMemoService
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import java.io.IOException
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.io.File
import java.net.URLEncoder
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.nio.file.StandardOpenOption
import java.security.MessageDigest
import kotlin.coroutines.resume

/**
 * Typed result of one backup, restore or migration. Callers never see partial
 * state; they get exactly one of these and render it.
 */
sealed class SyncResult {
    /**
     * Drive holds the merged library. `merged` is the snapshot written there (and,
     * for a restore or migration, applied locally). `skippedLargeRecordings` counts
     * recordings over [RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES];
     * `damagedRecordings` counts downloads whose bytes did not match the manifest.
     */
    data class Success(
        val merged: SyncBlob,
        val skippedLargeRecordings: Int = 0,
        val damagedRecordings: Int = 0,
        val legacyBackupPresent: Boolean = false,
        val migratedLegacyBackup: Boolean = false,
        val unmovedLegacySongs: Int = 0,
        val unmovedLegacyRecordings: Int = 0,
        /** Recordings left out because they still await their A36 rename (done at launch). */
        val unmigratedRecordings: Int = 0,
        /** A40: recordings not uploaded because Drive holds other audio under the same id. */
        val conflictingRecordings: Int = 0,
        /** A41: songs (here or in Drive) whose unknown time lost to a deletion: removed, their content kept aside. */
        val songsSetAside: Int = 0,
        /** A41: deleted recordings whose time was unknown: unlisted, but their raw audio stays in Drive. */
        val deletedRecordingsKeptInDrive: Int = 0,
        /** Restore: listed recordings this device lacks whose raw file is not in Drive; nothing to download. */
        val missingRecordings: Int = 0,
        /** Restore: the merged library's recordings that are now on this device (live), counted after the apply. */
        val restoredRecordings: Int = 0
    ) : SyncResult()

    /** The user must approve Drive access; launch [pendingIntent], then retry. */
    data class AuthorizationRequired(val pendingIntent: PendingIntent) : SyncResult()

    /** The passphrase did not open the older encrypted backup; nothing changed. */
    data object WrongPassphrase : SyncResult()

    /** Drive authorization is unavailable on this device. */
    data object NotConfigured : SyncResult()

    /** Google refused or could not finish sign-in; [reason] is the sentence shown to the user. */
    data class AuthorizationFailed(val reason: String, val retryable: Boolean) : SyncResult()

    /** A restore found no backup in Drive. */
    data object NoBackup : SyncResult()

    /** Any recoverable network / HTTP failure. */
    data class NetworkError(val message: String) : SyncResult()

    data object LocalStorageError : SyncResult()

    /** The manifest failed its hash or shape checks; it was neither merged nor overwritten. */
    data object CorruptRemote : SyncResult()

    /** The manifest comes from a newer app version; it was neither merged nor overwritten. */
    data object UnsupportedVersion : SyncResult()

    /** Unexpected error (programming fault, storage failure, etc.). */
    data class UnknownError(val cause: Throwable) : SyncResult()
}

/** What a connected Drive holds, read without changing anything. */
data class BackupProbe(
    val projectCount: Int,
    val recordingCount: Int,
    val legacyBackupPresent: Boolean
)

sealed class ProbeResult {
    data class Ready(val probe: BackupProbe) : ProbeResult()
    data class Failed(val result: SyncResult) : ProbeResult()
}

/** One earlier version of the Drive manifest file [fileId] that Drive still keeps (listed without downloading it). */
data class BackupRevision(
    val fileId: String,
    val revisionId: String,
    val modifiedTime: String?,
    val sizeBytes: Long?,
    /** Drive keeps it forever (an earlier recovery pinned it). */
    val kept: Boolean = false
)

/**
 * A recovered song's or take's id: UUID v3 (lowercase) of
 * "writersblock-recovery/<file id>/<revision id>/<old id>". The same on iOS (shared fixed vector in the tests).
 */
internal fun recoveredId(revision: BackupRevision, oldId: String): String =
    java.util.UUID.nameUUIDFromBytes("writersblock-recovery/${revision.fileId}/${revision.revisionId}/$oldId".toByteArray()).toString()

sealed class RevisionsResult {
    /** Newest first: the [DriveSyncService.MAX_LISTED_REVISIONS] newest plus every kept one. */
    data class Ready(val revisions: List<BackupRevision>) : RevisionsResult()
    data class Failed(val result: SyncResult) : RevisionsResult()
}

/** What a recovery created on this device; nothing in Drive changed except the revision being kept forever. */
data class RecoverySummary(
    val songsAdded: Int,
    val recordingsAdded: Int,
    /** Songs of the revision this device or the current backup already holds, by their id or their recovered id. */
    val alreadyHere: Int,
    /** Recovered songs deleted after an earlier recovery of this revision (here or in the backup): they stay deleted. */
    val deletedSongs: Int = 0,
    /** Of [deletedSongs], those an earlier interrupted run left on this device (kept out of the backup by the newer deletion unless edited here). */
    val deletedSongsStillHere: Int = 0,
    /** Recovered takes deleted after an earlier recovery of this revision: they stay deleted. */
    val deletedRecordings: Int = 0,
    /** Recovered songs and takes left out because a deletion of unknown date names them (suspended, not confirmed). */
    val unknownDateDeletions: Int = 0,
    /** Recordings whose raw file is no longer in Drive. */
    val missingRecordings: Int = 0,
    /** Recordings whose downloaded bytes did not match the revision's hash and size. */
    val damagedRecordings: Int = 0,
    /** Recordings over [RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES], never downloaded here. */
    val skippedLargeRecordings: Int = 0
)

sealed class RecoveryResult {
    data class Recovered(val summary: RecoverySummary) : RecoveryResult()
    data class Failed(val result: SyncResult) : RecoveryResult()
}



sealed class DriveAuthorization {
    data class Granted(val accessToken: String) : DriveAuthorization()
    data class NeedsConsent(val pendingIntent: PendingIntent) : DriveAuthorization()
    data object Unavailable : DriveAuthorization()

    /** Play Services answered with an error; [reason] is the sentence shown to the user. */
    data class Failed(val reason: String, val retryable: Boolean) : DriveAuthorization()
}

const val DRIVE_SIGN_IN_CANCELLED = "Google sign-in was cancelled."

const val DRIVE_SIGN_IN_NOT_GRANTED = "Google closed sign-in without granting access. If you didn't cancel it, " +
    "this build's signing certificate or OAuth client is not registered: check the Android OAuth client " +
    "(package com.rhymeai.app and this build's SHA-1) in the Google Cloud console."

/**
 * Why the consent screen finished with RESULT_CANCELED; [auth] is a fresh [DriveAuthorizer.authorize] taken
 * right after it closed. Play Services also cancels when it refused the request (UNREGISTERED_ON_API_CONSOLE),
 * so only its own status may say "cancelled"; [DriveAuthorization.Granted] is not a failure and never reaches here.
 */
fun consentDismissedFailure(auth: DriveAuthorization): DriveAuthorization.Failed = when (auth) {
    is DriveAuthorization.Failed -> auth
    is DriveAuthorization.Granted, is DriveAuthorization.NeedsConsent, DriveAuthorization.Unavailable ->
        DriveAuthorization.Failed(DRIVE_SIGN_IN_NOT_GRANTED, retryable = false)
}

/** User-facing sentence for a Play Services status code; see docs/CLOUD_BACKUP_SETUP.md. */
fun driveAuthorizationFailure(statusCode: Int): DriveAuthorization.Failed = when (statusCode) {
    CommonStatusCodes.DEVELOPER_ERROR -> DriveAuthorization.Failed(
        "Google rejected this build's signing certificate or OAuth setup. Check the Android OAuth client " +
            "(package com.rhymeai.app and this build's SHA-1) and the consent screen's drive.appdata scope.",
        retryable = false
    )
    CommonStatusCodes.CANCELED -> DriveAuthorization.Failed(DRIVE_SIGN_IN_CANCELLED, retryable = false)
    CommonStatusCodes.NETWORK_ERROR -> DriveAuthorization.Failed(
        "Couldn't reach Google — check your connection and try again.",
        retryable = true
    )
    else -> DriveAuthorization.Failed("Google sign-in failed (code $statusCode).", retryable = false)
}

/** Classifies a failed authorization; [playServicesAvailability] is [GoogleApiAvailability]'s answer for this device. */
fun driveAuthorizationFailure(error: Throwable, playServicesAvailability: Int): DriveAuthorization = when {
    error is ApiException -> driveAuthorizationFailure(error.statusCode)
    playServicesAvailability == ConnectionResult.SERVICE_MISSING -> DriveAuthorization.Unavailable
    else -> DriveAuthorization.Failed("Google sign-in failed (${error.javaClass.simpleName}).", retryable = false)
}

/** Supplies a `drive.appdata` access token; the Play Services one is [PlayServicesDriveAuthorizer]. */
interface DriveAuthorizer {
    suspend fun authorize(): DriveAuthorization

    /** Drops a token this device may still cache after it was revoked. */
    suspend fun forget(accessToken: String) {}
}

/**
 * Play Services authorization for the Drive appData scope. No token is stored by
 * the app; Play Services identifies the caller by its signing certificate, which
 * must be registered as an Android OAuth client (see docs/CLOUD_BACKUP_SETUP.md).
 */
class PlayServicesDriveAuthorizer(
    private val context: Context,
    private val driveClientId: String = ""
) : DriveAuthorizer {
    override suspend fun authorize(): DriveAuthorization = suspendCancellableCoroutine { cont ->
        val request = AuthorizationRequest.Builder()
            .setRequestedScopes(listOf(DRIVE_APPDATA_SCOPE))
            .apply { if (driveClientId.isNotBlank()) requestOfflineAccess(driveClientId) }
            .build()
        Identity.getAuthorizationClient(context)
            .authorize(request)
            .addOnSuccessListener { result ->
                val pendingIntent = result.pendingIntent
                val token = result.accessToken
                cont.resume(
                    when {
                        result.hasResolution() && pendingIntent != null -> DriveAuthorization.NeedsConsent(pendingIntent)
                        token != null -> DriveAuthorization.Granted(token)
                        else -> {
                            Log.w(TAG, "Drive authorization returned neither a consent intent nor a token")
                            DriveAuthorization.Failed("Google sign-in failed (no access token).", retryable = false)
                        }
                    }
                )
            }
            .addOnFailureListener { error ->
                val statusCode = (error as? ApiException)?.statusCode
                Log.w(TAG, "Drive authorization failed: status=${statusCode ?: "none"} ${error.message}")
                cont.resume(
                    driveAuthorizationFailure(error, GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context))
                )
            }
    }

    override suspend fun forget(accessToken: String) {
        withContext(Dispatchers.IO) {
            runCatching { GoogleAuthUtil.clearToken(context, accessToken) }
        }
    }

    private companion object {
        const val TAG = "RhymeAI"
        val DRIVE_APPDATA_SCOPE = Scope("https://www.googleapis.com/auth/drive.appdata")
    }
}

data class DriveRevision(val id: String, val modifiedTime: String?, val sizeBytes: Long? = null, val keepForever: Boolean = false)

data class DriveFileMetadata(
    val id: String,
    val name: String,
    val modifiedTime: String? = null,
    val version: String? = null,
    val appProperties: Map<String, String> = emptyMap()
)

/**
 * The HTTP boundary, so backup orchestration is testable without a network.
 * Implementations use Drive REST v3 in `appDataFolder` via a Bearer token.
 */
interface DriveClient {
    suspend fun findFileByName(accessToken: String, name: String): DriveFileMetadata?
    suspend fun listFilesByNamePrefix(accessToken: String, namePrefix: String): List<DriveFileMetadata>
    suspend fun downloadFile(accessToken: String, fileId: String, maxBytes: Long): ByteArray
    suspend fun uploadNewFile(
        accessToken: String,
        name: String,
        mimeType: String,
        content: ByteArray,
        appProperties: Map<String, String> = emptyMap()
    ): String
    suspend fun updateFile(
        accessToken: String,
        fileId: String,
        mimeType: String,
        content: ByteArray,
        appProperties: Map<String, String> = emptyMap()
    )
    suspend fun deleteFile(accessToken: String, fileId: String)

    /** Drive's stored revisions of a file (an in-place update keeps the earlier ones for about 30 days). */
    suspend fun listRevisions(accessToken: String, fileId: String): List<DriveRevision>
    /**
     * revisions.update `keepForever: true`. Drive serves an earlier blob revision's content only
     * once it is kept forever, and keeps at most 200 such revisions per file.
     */
    suspend fun keepRevisionForever(accessToken: String, fileId: String, revisionId: String)
    /** Fails unless the revision is kept forever ([keepRevisionForever]). */
    suspend fun downloadRevision(accessToken: String, fileId: String, revisionId: String, maxBytes: Long): ByteArray

    /** Revokes the grant behind [token] at Google (`oauth2.googleapis.com/revoke`). */
    suspend fun revokeToken(token: String)
}

/**
 * Production [DriveClient] over plain HttpURLConnection, the idiom AIService
 * already uses, so the app needs no Google API client library.
 */
class RealDriveClient internal constructor(
    private val driveBase: String,
    private val uploadBase: String,
    private val revokeUrl: String
) : DriveClient {
    constructor() : this(
        "https://www.googleapis.com/drive/v3",
        "https://www.googleapis.com/upload/drive/v3",
        "https://oauth2.googleapis.com/revoke"
    )


    private companion object {
        private const val CONNECT_TIMEOUT_MS = 20_000
        private const val READ_TIMEOUT_MS = 30_000
        private const val MULTIPART_BOUNDARY = "rhymeai_boundary_g91hf"
        private const val KEEP_REVISION = "Keeping the earlier backup"
        private val driveJson = Json { ignoreUnknownKeys = true }
    }

    override suspend fun findFileByName(accessToken: String, name: String): DriveFileMetadata? = withContext(Dispatchers.IO) {
        listFiles(accessToken, exactName = name, namePrefix = null).firstOrNull()
    }

    override suspend fun listFilesByNamePrefix(
        accessToken: String,
        namePrefix: String
    ): List<DriveFileMetadata> = withContext(Dispatchers.IO) {
        listFiles(accessToken, exactName = null, namePrefix = namePrefix)
            .filter { it.name.startsWith(namePrefix) }
    }

    override suspend fun downloadFile(accessToken: String, fileId: String, maxBytes: Long): ByteArray =
        download("$driveBase/files/$fileId?alt=media", accessToken, maxBytes)

    override suspend fun downloadRevision(accessToken: String, fileId: String, revisionId: String, maxBytes: Long): ByteArray =
        download(revisionUrl(fileId, revisionId) + "?alt=media", accessToken, maxBytes, revision = true)

    override suspend fun keepRevisionForever(accessToken: String, fileId: String, revisionId: String) = withContext(Dispatchers.IO) {
        mapIoFailure("Drive keep revision") {
            val conn = openRequest(revisionUrl(fileId, revisionId) + "?fields=id,keepForever", "PATCH", accessToken)
            conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8")
            conn.doOutput = true
            conn.outputStream.use { it.write("""{"keepForever":true}""".toByteArray(Charsets.UTF_8)) }
            try {
                val code = conn.responseCode
                if (code !in 200..299) throwRevisionFailure(KEEP_REVISION, code, conn.errorBody())
            } finally {
                conn.disconnect()
            }
        }
    }

    private fun revisionUrl(fileId: String, revisionId: String) =
        "$driveBase/files/$fileId/revisions/${URLEncoder.encode(revisionId, "UTF-8")}"

    override suspend fun listRevisions(accessToken: String, fileId: String): List<DriveRevision> = withContext(Dispatchers.IO) {
        val revisions = mutableListOf<DriveRevision>()
        var pageToken: String? = null
        do {
            val page = pageToken?.let { "&pageToken=${URLEncoder.encode(it, "UTF-8")}" } ?: ""
            val url = "$driveBase/files/$fileId/revisions?pageSize=1000&fields=nextPageToken,revisions(id,modifiedTime,size,keepForever)$page"
            pageToken = mapIoFailure("Drive revisions") {
                val conn = openRequest(url, "GET", accessToken)
                try {
                    val code = conn.responseCode
                    if (code !in 200..299) throwRevisionFailure("Listing earlier backups", code, conn.errorBody())
                    val body = driveJson.parseToJsonElement(conn.inputStream.bufferedReader().use { it.readText() }).jsonObject
                    body["revisions"]?.jsonArray.orEmpty().forEach { element ->
                        val obj = element.jsonObject
                        val id = obj["id"]?.jsonPrimitive?.content ?: return@forEach
                        revisions += DriveRevision(
                            id, obj["modifiedTime"]?.jsonPrimitive?.content, obj["size"]?.jsonPrimitive?.content?.toLongOrNull(),
                            keepForever = obj["keepForever"]?.jsonPrimitive?.content == "true"
                        )
                    }
                    body["nextPageToken"]?.jsonPrimitive?.content
                } finally {
                    conn.disconnect()
                }
            }
        } while (pageToken != null)
        revisions
    }

    private suspend fun download(url: String, accessToken: String, maxBytes: Long, revision: Boolean = false): ByteArray =
        withContext(Dispatchers.IO) {
            mapIoFailure("Drive download") {
                require(maxBytes in 0..Int.MAX_VALUE.toLong()) { "Invalid Drive download limit" }
                val conn = openRequest(url, "GET", accessToken)
                try {
                    val code = conn.responseCode
                    if (code !in 200..299) {
                        if (revision) throwRevisionFailure("Opening the earlier backup", code, conn.errorBody())
                        throwHttpFailure("Drive download", code, conn.errorBody())
                    }
                    val contentLength = conn.contentLengthLong
                    if (contentLength > maxBytes) {
                        throw DriveDownloadTooLargeException()
                    }
                    conn.inputStream.readBytesBounded(maxBytes)
                } finally {
                    conn.disconnect()
                }
            }
        }

    override suspend fun uploadNewFile(
        accessToken: String,
        name: String,
        mimeType: String,
        content: ByteArray,
        appProperties: Map<String, String>
    ): String = withContext(Dispatchers.IO) {
        mapIoFailure("Drive upload") {
            val metadata = buildJsonObject {
                put("name", name)
                putJsonArray("parents") { add(kotlinx.serialization.json.JsonPrimitive("appDataFolder")) }
                put("mimeType", mimeType)
                if (appProperties.isNotEmpty()) {
                    putJsonObject("appProperties") { appProperties.forEach { (key, value) -> put(key, value) } }
                }
            }.toString()
            val conn = openMultipart("$uploadBase/files?uploadType=multipart&fields=id", "POST", accessToken)
            try {
                conn.writeMultipart(metadata.toByteArray(Charsets.UTF_8), mimeType, content)
                val code = conn.responseCode
                if (code !in 200..299) {
                    throwHttpFailure("Drive upload", code, conn.errorBody())
                }
                val respBody = conn.inputStream.bufferedReader().use { it.readText() }
                driveJson.parseToJsonElement(respBody).jsonObject["id"]?.jsonPrimitive?.content
                    ?: throw DriveNetworkException("Drive upload response missing file id")
            } finally {
                conn.disconnect()
            }
        }
    }

    override suspend fun updateFile(
        accessToken: String,
        fileId: String,
        mimeType: String,
        content: ByteArray,
        appProperties: Map<String, String>
    ) = withContext(Dispatchers.IO) {
        mapIoFailure("Drive update") {
            val metadata = buildJsonObject {
                put("mimeType", mimeType)
                if (appProperties.isNotEmpty()) {
                    putJsonObject("appProperties") { appProperties.forEach { (key, value) -> put(key, value) } }
                }
            }.toString()
            val conn = openMultipart("$uploadBase/files/$fileId?uploadType=multipart", "PATCH", accessToken)
            try {
                conn.writeMultipart(metadata.toByteArray(Charsets.UTF_8), mimeType, content)
                val code = conn.responseCode
                if (code !in 200..299) {
                    throwHttpFailure("Drive update", code, conn.errorBody())
                }
            } finally {
                conn.disconnect()
            }
        }
    }

    override suspend fun deleteFile(accessToken: String, fileId: String) = withContext(Dispatchers.IO) {
        mapIoFailure("Drive delete") {
            val conn = openRequest("$driveBase/files/$fileId", "DELETE", accessToken)
            try {
                val code = conn.responseCode
                if (code !in 200..299 && code != 404) {
                    throwHttpFailure("Drive delete", code, conn.errorBody())
                }
            } finally {
                conn.disconnect()
            }
        }
    }

    override suspend fun revokeToken(token: String) = withContext(Dispatchers.IO) {
        mapIoFailure("Google revoke") {
            val conn = URL(revokeUrl).openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = CONNECT_TIMEOUT_MS
            conn.readTimeout = READ_TIMEOUT_MS
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            conn.outputStream.use { it.write("token=${URLEncoder.encode(token, "UTF-8")}".toByteArray(Charsets.UTF_8)) }
            try {
                val code = conn.responseCode
                if (code !in 200..299) {
                    throw DriveHttpException(code, "Google could not revoke access ($code)")
                }
            } finally {
                conn.disconnect()
            }
        }
    }

    private fun listFiles(
        accessToken: String,
        exactName: String?,
        namePrefix: String?
    ): List<DriveFileMetadata> {
        val query = when {
            exactName != null -> "name = '${driveQueryLiteral(exactName)}' and trashed = false"
            namePrefix != null -> "name contains '${driveQueryLiteral(namePrefix)}' and trashed = false"
            else -> "trashed = false"
        }
        val files = mutableListOf<DriveFileMetadata>()
        var pageToken: String? = null
        do {
            val encodedQuery = URLEncoder.encode(query, "UTF-8")
            val page = pageToken?.let { "&pageToken=${URLEncoder.encode(it, "UTF-8")}" } ?: ""
            val url = "$driveBase/files?spaces=appDataFolder&pageSize=1000" +
                "&fields=nextPageToken,files(id,name,modifiedTime,version,appProperties)&q=$encodedQuery$page"
            pageToken = mapIoFailure("Drive list") {
                val conn = openRequest(url, "GET", accessToken)
                try {
                    val code = conn.responseCode
                    if (code !in 200..299) {
                        throwHttpFailure("Drive list", code, conn.errorBody())
                    }
                    val body = driveJson.parseToJsonElement(conn.inputStream.bufferedReader().use { it.readText() }).jsonObject
                    files += parseDriveFiles(body)
                    body["nextPageToken"]?.jsonPrimitive?.content
                } finally {
                    conn.disconnect()
                }
            }
        } while (pageToken != null)
        return files
    }

    private inline fun <T> mapIoFailure(operation: String, block: () -> T): T =
        try {
            block()
        } catch (e: java.net.SocketTimeoutException) {
            throw DriveNetworkException("$operation timed out — check your connection.", e)
        } catch (e: IOException) {
            throw DriveNetworkException("$operation failed — check your connection.", e)
        }

    private fun throwHttpFailure(operation: String, code: Int, body: String): Nothing {
        when (code) {
            401 -> throw DriveAuthException("Drive authorization expired (401)")
            403, 429 -> throw DriveHttpException(code, "Drive quota or rate limit reached — try again later.")
            in 500..599 -> throw DriveHttpException(code, "Drive server error ($code) — try again later.")
            else -> throw DriveHttpException(code, "$operation failed ($code): $body")
        }
    }

    /** Revision calls: a 403 is Drive refusing that revision (for example not kept forever, or 200 already kept), not a quota. */
    private fun throwRevisionFailure(operation: String, code: Int, body: String): Nothing {
        val reason = runCatching {
            driveJson.parseToJsonElement(body).jsonObject["error"]?.jsonObject?.get("message")?.jsonPrimitive?.content
        }.getOrNull() ?: body.take(200)
        when (code) {
            401 -> throw DriveAuthException("Drive authorization expired (401)")
            404 -> throw DriveHttpException(code, "This earlier backup is no longer in Google Drive.")
            403 -> throw DriveHttpException(
                code,
                "Google Drive refused: $operation failed (403): $reason" +
                    if (operation == KEEP_REVISION) " Google Drive keeps at most 200 earlier versions of a file forever." else ""
            )
            429 -> throw DriveHttpException(code, "Drive rate limit reached — try again later.")
            in 500..599 -> throw DriveHttpException(code, "Drive server error ($code) — try again later.")
            else -> throw DriveHttpException(code, "$operation failed ($code): $reason")
        }
    }

    private fun HttpURLConnection.errorBody(): String =
        errorStream?.bufferedReader()?.use { it.readText() } ?: ""

    private fun openRequest(url: String, method: String, accessToken: String): HttpURLConnection {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.requestMethod = method
        conn.connectTimeout = CONNECT_TIMEOUT_MS
        conn.readTimeout = READ_TIMEOUT_MS
        conn.setRequestProperty("Authorization", "Bearer $accessToken")
        return conn
    }

    private fun openMultipart(url: String, method: String, accessToken: String): HttpURLConnection {
        val conn = openRequest(url, method, accessToken)
        conn.setRequestProperty("Content-Type", "multipart/related; boundary=$MULTIPART_BOUNDARY")
        return conn
    }

    private fun HttpURLConnection.writeMultipart(metadataBytes: ByteArray, mimeType: String, contentBytes: ByteArray) {
        val nl = "\r\n"
        val prefix = "--$MULTIPART_BOUNDARY${nl}Content-Type: application/json; charset=UTF-8$nl$nl".toByteArray(Charsets.UTF_8)
        val middle = "$nl--$MULTIPART_BOUNDARY$nl".toByteArray(Charsets.UTF_8)
        val contentHeader = "Content-Type: $mimeType$nl$nl".toByteArray(Charsets.UTF_8)
        val suffix = "$nl--$MULTIPART_BOUNDARY--$nl".toByteArray(Charsets.UTF_8)
        val parts = arrayOf(prefix, metadataBytes, middle, contentHeader, contentBytes, suffix)
        doOutput = true
        setFixedLengthStreamingMode(parts.sumOf { it.size.toLong() })
        outputStream.use { stream -> parts.forEach { stream.write(it) } }
    }

    private fun parseDriveFiles(body: kotlinx.serialization.json.JsonObject): List<DriveFileMetadata> {
        val files = body["files"]?.jsonArray ?: return emptyList()
        return files.mapNotNull { element ->
            val obj = element.jsonObject
            val id = obj["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val name = obj["name"]?.jsonPrimitive?.content ?: return@mapNotNull null
            DriveFileMetadata(
                id = id,
                name = name,
                modifiedTime = obj["modifiedTime"]?.jsonPrimitive?.content,
                version = obj["version"]?.jsonPrimitive?.content,
                appProperties = (obj["appProperties"] as? kotlinx.serialization.json.JsonObject)
                    ?.mapValues { it.value.jsonPrimitive.content }
                    .orEmpty()
            )
        }
    }

    private fun driveQueryLiteral(value: String): String =
        value.replace("\\", "\\\\").replace("'", "\\'")
}

/** Thrown when the Drive access token is rejected (401) — triggers re-auth. */
class DriveAuthException(message: String) : Exception(message)

/** Thrown for any non-auth HTTP or IO failure from Drive. */
open class DriveNetworkException(message: String, cause: Throwable? = null) : Exception(message, cause)

class DriveHttpException(val statusCode: Int, message: String) : DriveNetworkException(message)

/** A download larger than the caller's bound (another object under the same name, or a damaged one). */
class DriveDownloadTooLargeException : DriveNetworkException("Drive download exceeds the allowed size")

internal fun InputStream.readBytesBounded(maxBytes: Long): ByteArray {
    require(maxBytes in 0..Int.MAX_VALUE.toLong()) { "Invalid Drive download limit" }
    val output = ByteArrayOutputStream(minOf(DEFAULT_BUFFER_SIZE.toLong(), maxBytes).toInt())
    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
    var total = 0L
    while (true) {
        val count = read(buffer)
        if (count < 0) break
        if (count == 0) continue
        total = Math.addExact(total, count.toLong())
        if (total > maxBytes) {
            throw DriveDownloadTooLargeException()
        }
        output.write(buffer, 0, count)
    }
    return output.toByteArray()
}

data class RecordingRestorePlan(
    val entry: RecordingManifestEntry,
    val remoteFileId: String
)

/**
 * Per-entry guard for anything this device is about to hold in memory: every
 * entry must be valid and within the per-file transfer limit. Returns the total
 * size. There is deliberately no aggregate cap: uploads hold one file at a time
 * and restores are bounded per transaction by [RecordingSyncPlanner.chunkRestores].
 */
internal fun requireTransferableRecordings(entries: List<RecordingManifestEntry>): Long {
    var totalBytes = 0L
    for (entry in entries) {
        try {
            entry.validate()
            if (!entry.isTransferable) {
                throw DriveNetworkException("Recording transfer exceeds the allowed size")
            }
            totalBytes = Math.addExact(totalBytes, entry.sizeBytes)
        } catch (e: ArithmeticException) {
            throw DriveNetworkException("Recording transfer exceeds the allowed size", e)
        } catch (e: IllegalArgumentException) {
            throw DriveNetworkException("Recording transfer contains unsupported data", e)
        }
    }
    return totalBytes
}

/** Remote tombstones must be applied before local files are considered for upload. */
internal fun recordingsAllowedForUpload(
    recordings: List<RecordingManifestEntry>,
    localDeletions: List<SyncDeletion>,
    remoteDeletions: List<SyncDeletion>
): List<RecordingManifestEntry> {
    if (localDeletions.isEmpty() && remoteDeletions.isEmpty()) return recordings
    // Tombstones apply by timestamp precedence, as in SyncMerger.
    val tombstones = SyncMerger.Tombstones(SyncMerger.mergeDeletions(localDeletions + remoteDeletions))
    return recordings.filterNot(tombstones::removes)
}

object RecordingSyncPlanner {
    /**
     * Local recordings the merged manifest lists with this device's bytes whose
     * raw Drive file does not exist yet. Recordings are immutable, so a file
     * already on Drive is never uploaded again.
     */
    fun planUploads(
        local: List<RecordingManifestEntry>,
        manifest: List<RecordingManifestEntry>,
        remoteDriveNames: Set<String>
    ): List<RecordingManifestEntry> {
        val manifestByIdentity = manifest.associateBy { it.identityKey }
        return local.filter { entry ->
            entry.isTransferable &&
                manifestByIdentity[entry.identityKey]?.sha256 == entry.sha256 &&
                BackupManifest.recordingDriveName(entry.id) !in remoteDriveNames
        }
    }

    /** Downloads only fill gaps: a local file is never replaced by a remote one. */
    fun planRestores(
        local: List<RecordingManifestEntry>,
        remoteManifest: List<RecordingManifestEntry>,
        remoteFilesByName: Map<String, String>,
        locallyTrashed: Set<String> = emptySet()
    ): List<RecordingRestorePlan> {
        val localIdentities = local.mapTo(HashSet()) { it.identityKey }
        return remoteManifest.mapNotNull { remoteEntry ->
            if (!remoteEntry.isTransferable) return@mapNotNull null
            // A recording the user moved to Trash here is absent from the live list
            // but not deleted; downloading it again would undo the trash action.
            if (remoteEntry.identityKey in locallyTrashed) return@mapNotNull null
            if (remoteEntry.identityKey in localIdentities) return@mapNotNull null
            val remoteFileId = remoteFilesByName[BackupManifest.recordingDriveName(remoteEntry.id)] ?: return@mapNotNull null
            RecordingRestorePlan(remoteEntry, remoteFileId)
        }
    }

    /**
     * Splits a restore plan into consecutive chunks of at most [maxChunkBytes],
     * preserving order. Each chunk is staged and committed as its own restore
     * transaction, which bounds temporary disk use however large the library is.
     */
    internal fun chunkRestores(
        plan: List<RecordingRestorePlan>,
        maxChunkBytes: Long = DriveSyncService.MAX_SYNC_RECORDING_BATCH_BYTES
    ): List<List<RecordingRestorePlan>> {
        val chunks = mutableListOf<List<RecordingRestorePlan>>()
        var current = mutableListOf<RecordingRestorePlan>()
        var currentBytes = 0L
        for (restore in plan) {
            val size = restore.entry.sizeBytes
            if (size < 0L || size > maxChunkBytes) {
                throw DriveNetworkException("Recording transfer exceeds the allowed size")
            }
            if (current.isNotEmpty() && size > maxChunkBytes - currentBytes) {
                chunks.add(current)
                current = mutableListOf()
                currentBytes = 0L
            }
            current.add(restore)
            currentBytes += size
        }
        if (current.isNotEmpty()) chunks.add(current)
        return chunks
    }
}

object RecordingFileStore {
    internal const val RESTORE_STAGE_PREFIX = ".recording-restore-"

    internal data class StagedRecording(
        val entry: RecordingManifestEntry,
        val file: File
    )

    /** Where recording [id] lives in [projectId] (A36: named by its id, not its display name). */
    fun targetFile(filesDir: File, projectId: String, id: String, displayName: String): File =
        RecordingFiles.memoFile(filesDir, projectId, id, displayName)

    /**
     * Stages a verified recording from an archive or backup and publishes it as
     * `<id>.<ext>` with its display name and its own precedence time; nothing in place is
     * replaced. Returns false when this device already holds that recording id.
     */
    internal suspend fun importVerified(
        catalog: RecordingCatalog?,
        filesDir: File,
        entry: RecordingManifestEntry,
        bytes: ByteArray,
        origin: String
    ): Boolean {
        val stage = Files.createTempDirectory(filesDir.toPath(), RESTORE_STAGE_PREFIX).toFile()
        try {
            val staged = stageRestore(stage, entry, bytes)
            syncFile(staged.file)
            return try {
                RecordingTransitions.publish(
                    catalog, filesDir, staged.file, entry.projectId, entry.fileName, entry.id, entry.precedenceTime, origin,
                    skipIfPresent = true, repaired = entry.precedenceRepaired
                ) != null
            } catch (_: java.nio.file.FileAlreadyExistsException) {
                // A file is already at the recording's id name: it is kept, nothing is placed.
                false
            }
        } finally {
            stage.deleteRecursively()
        }
    }

    /** A verified payload staged as `<id>.<ext>` (A36), like every other recording file. */
    internal fun stageRestore(
        stageDirectory: File,
        entry: RecordingManifestEntry,
        bytes: ByteArray
    ): StagedRecording {
        val staged = File(stageDirectory, RecordingFiles.idFileName(entry.id, entry.fileName))
        staged.writeBytes(bytes)
        if (staged.length() != entry.sizeBytes || sha256Hex(staged) != entry.sha256) {
            throw DriveNetworkException("Recording ${entry.fileName} failed integrity verification")
        }
        return StagedRecording(entry, staged)
    }

    /**
     * A staging folder left by an interrupted restore of this build holds only verified
     * downloads, never an original, so it is removed. A folder from the encrypted-sync
     * build before v4 may hold its binary restore journal (`restore-journal`, with or
     * without `restore-complete`) and copies of the originals that restore replaced
     * (`backup-<index>.tmp`): each original that is not exactly what its file holds now is
     * first preserved in the song's folder as "<name> (original)" (journaled, verified,
     * never replacing a file), and only then does the folder go. A folder whose journal
     * cannot be read, or whose originals cannot all be preserved, is kept untouched and
     * returned. With [onlyHistorical] (launch) folders of this build are left alone.
     */
    internal suspend fun recoverInterruptedRestores(filesDir: File, onlyHistorical: Boolean = false): List<File> {
        val kept = mutableListOf<File>()
        for (stage in filesDir.listFiles().orEmpty().filter { it.isDirectory && it.name.startsWith(RESTORE_STAGE_PREFIX) }) {
            val journal = File(stage, HISTORICAL_JOURNAL_FILE)
            if (journal.exists()) {
                val entries = readHistoricalJournal(journal) ?: run { kept += stage; null } ?: continue
                var preserved = true
                for (entry in entries.filter { it.hadOriginal }) {
                    val original = File(stage, "backup-${entry.index}.tmp")
                    if (!original.isFile || original.length() == 0L) continue
                    val current = runCatching { RecordingFiles.legacyMemoFile(filesDir, entry.projectId, entry.fileName) }.getOrNull()
                    if (current != null && current.isFile && current.length() == original.length() && sha256Hex(current) == sha256Hex(original)) {
                        original.delete()
                        continue
                    }
                    val placed = runCatching { RecordingTransitions.preserveOriginal(filesDir, original, entry.projectId, entry.fileName) }.getOrNull()
                    if (placed == null) preserved = false
                }
                if (!preserved) { kept += stage; continue }
            } else if (onlyHistorical) {
                continue
            }
            if (!stage.deleteRecursively()) throw DriveNetworkException("Interrupted recording restore could not be cleaned up")
        }
        return kept
    }

    private const val HISTORICAL_JOURNAL_FILE = "restore-journal"
    private const val HISTORICAL_JOURNAL_MAGIC = 0x5248594D
    private const val HISTORICAL_JOURNAL_VERSION = 1

    private class HistoricalEntry(val index: Int, val projectId: String, val fileName: String, val hadOriginal: Boolean)

    /** The encrypted-sync build's restore journal, or null when it is not exactly that format. */
    private fun readHistoricalJournal(journal: File): List<HistoricalEntry>? = runCatching {
        java.io.DataInputStream(journal.inputStream().buffered()).use { data ->
            require(data.readInt() == HISTORICAL_JOURNAL_MAGIC && data.readInt() == HISTORICAL_JOURNAL_VERSION)
            val count = data.readInt()
            require(count in 0..10_000)
            List(count) { HistoricalEntry(data.readInt(), data.readUTF(), data.readUTF(), data.readBoolean()) }
        }
    }.getOrNull()

    /**
     * Publishes each verified download with its record (the backup entry's id and
     * time). A recording this device already holds is skipped; a name taken by a
     * different recording gets a free variant, so nothing in place is ever replaced
     * and a failure part-way leaves only complete recordings. Returns those placed.
     */
    internal suspend fun commitStagedRestores(
        catalog: RecordingCatalog?,
        filesDir: File,
        staged: List<StagedRecording>,
        origin: String = RecordingRecord.RESTORED
    ): List<RecordingManifestEntry> {
        if (staged.isEmpty()) return emptyList()
        val placed = mutableListOf<RecordingManifestEntry>()
        for (item in staged) {
            if (item.entry.modifiedAt > 0L) item.file.setLastModified(item.entry.modifiedAt)
            syncFile(item.file)
            val target = try {
                RecordingTransitions.publish(
                    catalog, filesDir, item.file, item.entry.projectId, item.entry.fileName, item.entry.id,
                    item.entry.precedenceTime, origin, skipIfPresent = true, repaired = item.entry.precedenceRepaired
                )
            } catch (_: java.nio.file.FileAlreadyExistsException) {
                // A file appeared at the recording's id name: it is kept, and this download is not placed.
                null
            } ?: continue
            target.parentFile?.let(::syncDirectory)
            placed += item.entry
        }
        staged.first().file.parentFile?.deleteRecursively()
        return placed
    }

    private fun syncFile(file: File) {
        FileChannel.open(file.toPath(), StandardOpenOption.WRITE).use { channel ->
            channel.force(true)
        }
    }

    private fun syncDirectory(directory: File) {
        FileChannel.open(directory.toPath(), StandardOpenOption.READ).use { channel ->
            channel.force(true)
        }
    }

    fun sha256Hex(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString(separator = "") { byte ->
            "%02x".format(byte.toInt() and 0xff)
        }
    }

    internal fun readForUpload(file: File, entry: RecordingManifestEntry): ByteArray {
        val bytes = file.inputStream().use { input -> input.readBytesBounded(entry.sizeBytes) }
        if (bytes.size.toLong() != entry.sizeBytes) {
            throw DriveNetworkException("Recording ${entry.fileName} changed before upload")
        }
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(bytes)
            .joinToString(separator = "") { byte -> "%02x".format(byte.toInt() and 0xff) }
        if (digest != entry.sha256) {
            throw DriveNetworkException("Recording ${entry.fileName} changed before upload")
        }
        return bytes
    }
}

/**
 * A28: after Restore or Import commits, a recording whose winning tombstone is now
 * known here leaves the library: its bytes move to quarantine and its record goes.
 */
internal suspend fun quarantineDeletedRecordings(repository: ProjectRepository, filesDir: File): Int {
    // A32: this device's own missing times are fixed before any tombstone is compared with them.
    repository.establishPrecedence(emptyList(), System.currentTimeMillis())
    val base = repository.snapshotLocalSyncBase()
    return RecordingTransitions.quarantineDeleted(repository, filesDir, base.blob.deletions, base.pendingIds)
}

internal data class LocalRecordingFile(val entry: RecordingManifestEntry, val file: File, val inTrash: Boolean = false)


/**
 * Live and Trash recordings with their records (A20/A21): ids, display names and
 * stored precedence times. See [RecordingTransitions.snapshot].
 */
internal suspend fun snapshotLocalRecordings(
    catalog: RecordingCatalog,
    filesDir: File,
    pendingDeletionIds: Set<String>,
    moveFiles: Boolean = true,
    notListed: MutableList<File>? = null
): List<LocalRecordingFile> = RecordingTransitions.snapshot(catalog, filesDir, pendingDeletionIds, null, moveFiles, notListed)



/** Normalizes a pre-v4 passphrase the way it was stored, so it derives the same key. */
internal fun normalizedLegacyPassphraseOrNull(passphrase: String): String? {
    // Trim the same ASCII whitespace set iOS strips (space, tab, CR, LF).
    val trimmed = passphrase.trim { it == ' ' || it == '\t' || it == '\r' || it == '\n' }
    return trimmed.takeIf { it.length >= 8 && it.all { ch -> ch.code in 0x20..0x7E } }
}

/** What a sync does about the older encrypted backup. */
enum class LegacyBackupAction {
    /** Decrypt it, merge it, write v4, verify, then delete it and the passphrase. */
    MIGRATE,

    /** Leave it untouched and offer "Migrate older encrypted backup…". */
    OFFER_MIGRATION,

    /** Nothing to migrate: drop the stored passphrase. */
    FORGET_PASSPHRASE,
    NONE
}

fun decideLegacyBackupAction(legacyBackupExists: Boolean, passphraseAvailable: Boolean): LegacyBackupAction =
    when {
        legacyBackupExists && passphraseAvailable -> LegacyBackupAction.MIGRATE
        legacyBackupExists -> LegacyBackupAction.OFFER_MIGRATION
        passphraseAvailable -> LegacyBackupAction.FORGET_PASSPHRASE
        else -> LegacyBackupAction.NONE
    }

/** Drive appProperties are capped at 124 bytes per key plus value; the manifest stays authoritative. */
internal fun recordingAppProperties(entry: RecordingManifestEntry): Map<String, String> =
    mapOf(
        "id" to entry.id,
        "projectId" to entry.projectId,
        "fileName" to entry.fileName,
        "sha256" to entry.sha256,
        "bytes" to entry.sizeBytes.toString()
    ).filter { (key, value) -> (key + value).toByteArray(Charsets.UTF_8).size <= 124 }

/**
 * Google Drive backup of the library: plain v4 manifest `rhymeai-manifest.json`
 * plus raw `rec_<projectId>_<fileName>` recordings in `appDataFolder`.
 *
 * - [backUp] merges this device into Drive and never changes local data.
 * - [restore] merges both ways, uploads local-only items, then fills missing recordings.
 * - The older passphrase-encrypted backup is merged into Drive (never into this
 *   device) and removed only once every song and recording in it is verified there.
 *
 * Every manifest write is read back and its hash compared; a mismatch means another
 * device wrote in between, so the run merges again (up to three times).
 */
class DriveSyncService(
    private val filesDir: File,
    private val secureKeyStore: SecureKeyStore,
    private val driveClient: DriveClient,
    private val authorizer: DriveAuthorizer,
    private val clientId: () -> String,
    private val now: () -> Long = System::currentTimeMillis,
    private val usableSpace: (File) -> Long = File::getUsableSpace,
    /** The One Liners pool backed up beside the songs (A42); null leaves Drive's One Liners as they are. */
    private val oneLiners: () -> OneLinersStore? = { null }
) {
    companion object {
        /** SecureKeyStore entry of the pre-v4 passphrase; only read to migrate, then removed. */
        const val LEGACY_PASSPHRASE_KEY = "DRIVE_SYNC_PASSPHRASE"
        /** The older backup's manifest id and version this device moved (its files are kept in Drive). */
        const val LEGACY_MIGRATED_KEY = "DRIVE_LEGACY_MIGRATED_VERSION"
        const val CONFLICT_MESSAGE = "Backup conflict, will retry"

        internal const val MAX_SYNC_BLOB_BYTES = 16L * 1024L * 1024L
        internal const val MAX_SYNC_RECORDING_BATCH_BYTES = 64L * 1024L * 1024L
        internal const val MIN_FREE_AFTER_RECORDING_RESTORE_BYTES = 128L * 1024L * 1024L
        private const val MAX_MANIFEST_WRITE_ATTEMPTS = 3
        internal const val MAX_LISTED_REVISIONS = 50
        internal const val KEPT_REVISION_LIMIT = 200
        internal const val TOO_MANY_KEPT_MESSAGE =
            "Google Drive keeps at most 200 versions of a file permanently, and this backup has reached that. Recover one of the versions marked Kept."
        private val legacyJson = Json { ignoreUnknownKeys = true }
    }

    private enum class Mode { BACKUP, RESTORE, MIGRATE }

    private class PushOutcome(
        val written: SyncBlob,
        val committed: SyncBlob,
        val skippedLarge: Int,
        val damaged: Int,
        val notMigrated: Int = 0,
        val conflicting: Int = 0,
        val keptDeleted: Int = 0,
        val missing: Int = 0,
        val restored: Int = 0
    )

    /**
     * All manifests named [BackupManifest.FILE_NAME]: the newest is written, the rest are kept
     * and gathered on every run (never deleted, so a write another device makes to one is not lost).
     */
    private class RemoteState(
        val primary: DriveFileMetadata?,
        val duplicates: List<DriveFileMetadata>,
        val blob: SyncBlob?
    ) {
        val versions: Set<Triple<String, String?, String?>>
            get() = (listOfNotNull(primary) + duplicates).mapTo(HashSet()) { Triple(it.id, it.version, it.modifiedTime) }
    }

    private suspend fun manifestVersions(token: String): Set<Triple<String, String?, String?>> =
        driveClient.listFilesByNamePrefix(token, BackupManifest.FILE_NAME)
            .filter { it.name == BackupManifest.FILE_NAME }
            .mapTo(HashSet()) { Triple(it.id, it.version, it.modifiedTime) }

    private class LegacyMove(val moved: Set<String>, val damaged: Int)

    suspend fun backUp(repository: ProjectRepository): SyncResult = run(repository, Mode.BACKUP, null)

    /** [aroundCommit] wraps only the local commit (no network or download runs inside it); it may refuse by throwing. */
    suspend fun restore(
        repository: ProjectRepository,
        aroundCommit: (suspend (commit: suspend () -> Unit) -> Unit)? = null
    ): SyncResult = run(repository, Mode.RESTORE, null, aroundCommit)

    /**
     * Adds the songs of one earlier manifest version to this device as new songs, each with its
     * recordings, under recovered ids (new ids derived from the revision and the old id). A song
     * this device or the current backup holds (active or in Trash) is left out and counted as
     * already here, so no tombstone, Trash entry or other device's edit of the old id touches
     * what is added, and nothing existing changes (missing times here and in the current backup get
     * their first-seen times, as sync gives them). A run stopped part-way is finished by the next
     * recovery of the same revision: it finds its songs by their recovered ids and attaches the
     * takes still missing. Drive is only read, except that the chosen revision is kept forever
     * (Drive's condition for reading it). The next backup uploads the new songs as new entries.
     */
    suspend fun recoverRevision(repository: ProjectRepository, revision: BackupRevision): RecoveryResult =
        authorized({ RecoveryResult.Failed(it) }) { token ->
            // An interrupted recovery: its stopped publications are settled first, then its unreferenced stages go.
            RecordingTransitions.removeRecoveryStages(repository, filesDir)
            // A32: the old version's missing times are repaired as sync would, in memory: it is not live, so no first sighting is kept.
            val old = SyncMerger.resolve(SyncMerger.gather(repository.establishPrecedence(listOf(downloadKeptRevision(token, revision)), now(), remember = false).single()))
            // A32: the current backup is read as sync reads it, missing times repaired, so a copy or tombstone wins here as it does there.
            RecoveryResult.Recovered(importAsNewSongs(token, revision, old, repository, readRemote(token, repository).blob))
        }

    private suspend fun importAsNewSongs(
        token: String,
        revision: BackupRevision,
        old: SyncBlob,
        repository: ProjectRepository,
        current: SyncBlob?
    ): RecoverySummary {
        val activeHere = repository.projectsFlow.first().mapTo(HashSet()) { it.id }
        val trashedHere = repository.trashedProjectsFlow.first().mapTo(HashSet()) { it.project.id }
        // Songs the backup holds once resolved: an older copy in a kept duplicate that a tombstone removes is not held.
        val held = current?.let(SyncMerger::resolve)
        val remoteIds = (held?.projects.orEmpty().map { it.id } + held?.trashed.orEmpty().map { it.project.id }).toSet()
        // Deletions here and in the current backup: a recovered song or take deleted since stays deleted.
        // The backup's are resolved: a tombstone in a kept duplicate that a later edit defeated does not count.
        val deletions = SyncMerger.mergeDeletions(repository.syncDeletions() + held?.deletions.orEmpty())
        // A deletion of unknown date (0) also keeps the item out, but is reported apart from confirmed ones.
        val (known, unknownDate) = deletions.partition { it.timeKnown }
        val deletedSongIds = known.filter { it.isSongTombstone }.mapTo(HashSet()) { it.projectId }
        val deletedRecordingIds = known.mapNotNullTo(HashSet()) { it.recordingId }
        val suspendedSongIds = unknownDate.filter { it.isSongTombstone }.mapTo(HashSet()) { it.projectId }
        val suspendedRecordingIds = unknownDate.mapNotNullTo(HashSet()) { it.recordingId }
        // The old version's own deletions of unknown date suspend what they name there: kept out the same way.
        val oldTombstones = SyncMerger.Tombstones(old.deletions)
        var suspended = 0
        fun recoveredId(oldId: String) = recoveredId(revision, oldId)
        val at = now()
        // Old song id to recovered id, for songs added now or added by an earlier, interrupted run.
        val recovering = HashMap<String, String>()
        val added = mutableListOf<SongProject>()
        var alreadyHere = 0
        var deletedSongs = 0
        var deletedStillHere = 0
        for (song in old.projects) {
            val newId = recoveredId(song.id)
            when {
                song.id in activeHere || song.id in trashedHere || song.id in remoteIds -> alreadyHere++
                // A recovered song deleted since gets nothing, even when an earlier run's copy is still here:
                // a take attached now would carry a new time that outranks that deletion.
                newId in deletedSongIds -> {
                    deletedSongs++
                    if (newId in activeHere || newId in trashedHere) deletedStillHere++
                }
                newId in suspendedSongIds || oldTombstones.songs[song.id]?.timeKnown == false -> suspended++
                newId in activeHere -> {
                    alreadyHere++
                    recovering[song.id] = newId
                }
                newId in trashedHere || newId in remoteIds -> alreadyHere++
                else -> {
                    recovering[song.id] = newId
                    added += song.copy(id = newId, updatedAt = at, precedenceRepaired = false)
                }
            }
        }
        // A take already placed is not placed again; one deleted here or in the backup stays deleted.
        val heldRecordings = repository.recordingRecords().mapTo(HashSet()) { it.id }
        var deletedTakes = 0
        val takes = old.recordings.mapNotNull { entry ->
            val projectId = recovering[entry.projectId] ?: return@mapNotNull null
            val id = recoveredId(entry.id)
            if (id in heldRecordings) return@mapNotNull null
            if (id in deletedRecordingIds) {
                deletedTakes++
                return@mapNotNull null
            }
            if (id in suspendedRecordingIds || oldTombstones.suspends(entry)) {
                suspended++
                return@mapNotNull null
            }
            entry to entry.copy(
                projectId = projectId, id = id, driveName = RecordingManifestEntry.driveNameFor(projectId, entry.fileName),
                uploadedAt = at, precedenceRepaired = false
            )
        }
        val skippedLarge = takes.count { !it.first.isTransferable }
        val transferable = takes.filter { it.first.isTransferable }
        // Peak storage is the staged downloads: publishing moves each staged file into place, never copies it.
        // With nothing to download (lyrics only, or every take already here) no reserve is needed, as in Restore.
        val needed = requireTransferableRecordings(transferable.map { it.first })
        if (transferable.isNotEmpty() && usableSpace(filesDir) < needed + MIN_FREE_AFTER_RECORDING_RESTORE_BYTES) {
            throw DriveNetworkException("Not enough storage to recover recordings safely")
        }
        val rawByName = driveClient.listFilesByNamePrefix(token, BackupManifest.RECORDING_PREFIX).groupBy { it.name }
        val stage = Files.createTempDirectory(filesDir.toPath(), RecordingFiles.RECOVERY_STAGE_PREFIX).toFile()
        try {
            var missing = 0
            var damaged = 0
            // Every take is downloaded and verified before anything is written here.
            val staged = transferable.mapNotNull { (entry, fresh) ->
                val candidates = rawByName[BackupManifest.recordingDriveName(entry.id)].orEmpty()
                    .sortedBy { if (it.appProperties["sha256"] == entry.sha256) 0 else 1 }
                when (val bytes = downloadVerified(token, candidates, entry)) {
                    RawDownload.Gone -> { missing++; null }
                    RawDownload.Damaged -> { damaged++; null }
                    is RawDownload.Verified -> RecordingFileStore.stageRestore(stage, fresh, bytes.bytes)
                }
            }
            // Songs in one write, then each take moved into place; both steps skip what an earlier run did.
            // Once started this finishes even if the caller is cancelled: a publication is never left
            // between its persisted intent and its move with the staged source deleted under it.
            val placed = withContext(NonCancellable) {
                repository.addProjects(added)
                RecordingFileStore.commitStagedRestores(repository, filesDir, staged)
            }
            return RecoverySummary(added.size, placed.size, alreadyHere, deletedSongs, deletedStillHere, deletedTakes, suspended, missing, damaged, skippedLarge)
        } finally {
            // Only a stage no pending publication reads from is removed.
            withContext(NonCancellable) { RecordingTransitions.removeRecoveryStages(repository, filesDir) }
        }
    }

    private sealed class RawDownload {
        data object Gone : RawDownload()
        data object Damaged : RawDownload()
        class Verified(val bytes: ByteArray) : RawDownload()
    }

    /**
     * The first candidate whose bytes match [entry]'s size and hash. Only a candidate that is gone
     * (404), too large or different is skipped for the next; any other failure (network, 429, 5xx,
     * an expired sign-in, cancellation) stops the run, before anything is written.
     */
    private suspend fun downloadVerified(token: String, candidates: List<DriveFileMetadata>, entry: RecordingManifestEntry): RawDownload {
        var gone = 0
        for (file in candidates) {
            val bytes = try {
                driveClient.downloadFile(token, file.id, entry.sizeBytes)
            } catch (_: DriveDownloadTooLargeException) {
                continue
            } catch (e: DriveHttpException) {
                if (e.statusCode != 404) throw e
                gone++
                continue
            }
            if (bytes.size.toLong() == entry.sizeBytes && BackupManifest.sha256Hex(bytes) == entry.sha256) return RawDownload.Verified(bytes)
        }
        return if (gone == candidates.size) RawDownload.Gone else RawDownload.Damaged
    }

    /**
     * Drive's revisions of every manifest file (duplicates are kept, and any of them can become the
     * newest), newest first: the [MAX_LISTED_REVISIONS] newest plus every kept-forever one, so a
     * version pinned by an earlier recovery stays reachable. Nothing is downloaded or changed.
     */
    suspend fun probeRevisions(): RevisionsResult = authorized({ RevisionsResult.Failed(it) }) { token ->
        val newestFirst = driveClient.listFilesByNamePrefix(token, BackupManifest.FILE_NAME)
            .filter { it.name == BackupManifest.FILE_NAME }
            .flatMap { file -> driveClient.listRevisions(token, file.id).map { BackupRevision(file.id, it.id, it.modifiedTime, it.sizeBytes, kept = it.keepForever) } }
            .sortedByDescending { it.modifiedTime.orEmpty() }
        val newest = newestFirst.take(MAX_LISTED_REVISIONS).toSet()
        RevisionsResult.Ready(newestFirst.filter { it in newest || it.kept })
    }

    /** Drive serves an earlier blob revision only once it is kept forever, so only the chosen one is pinned. */
    private suspend fun downloadKeptRevision(token: String, revision: BackupRevision): SyncBlob {
        val listed = driveClient.listRevisions(token, revision.fileId)
        if (listed.firstOrNull { it.id == revision.revisionId }?.keepForever != true) {
            // Drive keeps at most 200 per file; none is ever unpinned to make room.
            if (listed.count { it.keepForever } >= KEPT_REVISION_LIMIT) throw DriveNetworkException(TOO_MANY_KEPT_MESSAGE)
            driveClient.keepRevisionForever(token, revision.fileId, revision.revisionId)
        }
        return BackupManifest.decode(driveClient.downloadRevision(token, revision.fileId, revision.revisionId, MAX_SYNC_BLOB_BYTES))
    }

    private suspend fun <T> authorized(onFailure: (SyncResult) -> T, block: suspend (String) -> T): T = withContext(Dispatchers.IO) {
        guarded(onFailure) {
            when (val auth = authorizer.authorize()) {
                is DriveAuthorization.Granted -> block(auth.accessToken)
                is DriveAuthorization.NeedsConsent -> onFailure(SyncResult.AuthorizationRequired(auth.pendingIntent))
                DriveAuthorization.Unavailable -> onFailure(SyncResult.NotConfigured)
                is DriveAuthorization.Failed -> onFailure(SyncResult.AuthorizationFailed(auth.reason, auth.retryable))
            }
        }
    }

    /** Runs the migration with a passphrase the user typed once; it is never stored. */
    suspend fun migrateLegacyBackup(repository: ProjectRepository, passphrase: String): SyncResult {
        val normalized = normalizedLegacyPassphraseOrNull(passphrase) ?: return SyncResult.WrongPassphrase
        return run(repository, Mode.MIGRATE, normalized.toCharArray())
    }

    fun hasLegacyPassphrase(): Boolean = secureKeyStore.getKey(LEGACY_PASSPHRASE_KEY).isNotEmpty()

    /** The older backup's manifest unless this device already moved that very version. */
    private suspend fun unmigratedLegacyFile(token: String): DriveFileMetadata? =
        driveClient.findFileByName(token, SyncBlob.DRIVE_FILE_NAME)
            ?.takeUnless { secureKeyStore.getKey(LEGACY_MIGRATED_KEY) == legacyVersionKey(it) }

    private fun legacyVersionKey(file: DriveFileMetadata) = "${file.id}:${file.version ?: file.modifiedTime.orEmpty()}"

    /** Reads what Drive holds without changing anything (first-run restore offer). */
    suspend fun probe(repository: ProjectRepository? = null): ProbeResult = withContext(Dispatchers.IO) {
        guarded({ ProbeResult.Failed(it) }) {
            val token = when (val auth = authorizer.authorize()) {
                is DriveAuthorization.Granted -> auth.accessToken
                is DriveAuthorization.NeedsConsent -> return@guarded ProbeResult.Failed(SyncResult.AuthorizationRequired(auth.pendingIntent))
                DriveAuthorization.Unavailable -> return@guarded ProbeResult.Failed(SyncResult.NotConfigured)
                is DriveAuthorization.Failed -> return@guarded ProbeResult.Failed(SyncResult.AuthorizationFailed(auth.reason, auth.retryable))
            }
            val remote = readRemote(token, repository).blob?.let(SyncMerger::resolve)
            val legacy = unmigratedLegacyFile(token) != null
            ProbeResult.Ready(BackupProbe(remote?.projects?.size ?: 0, remote?.recordings?.size ?: 0, legacy))
        }
    }

    /**
     * Revokes the Drive grant at Google with the current access token, then drops
     * the cached token. True only when the revoke call succeeded; without a token
     * or when Google could not be reached it is false. The caller clears local
     * state either way.
     */
    suspend fun disconnect(): Boolean = withContext(Dispatchers.IO) {
        val token = try {
            (authorizer.authorize() as? DriveAuthorization.Granted)?.accessToken
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            null
        } ?: return@withContext false
        val revoked = try {
            driveClient.revokeToken(token)
            true
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            false
        }
        authorizer.forget(token)
        revoked
    }

    private suspend fun run(
        repository: ProjectRepository,
        mode: Mode,
        typedPassphrase: CharArray?,
        aroundCommit: (suspend (commit: suspend () -> Unit) -> Unit)? = null
    ): SyncResult =
        withContext(Dispatchers.IO) {
            guarded({ it }) {
                var committedLocally = false
                var carriedSeen: SyncBlob? = null
                val trackedAroundCommit: (suspend (commit: suspend () -> Unit) -> Unit)? =
                    if (mode == Mode.RESTORE) {
                        { commit ->
                            val markAndCommit: suspend () -> Unit = {
                                commit()
                                committedLocally = true
                            }
                            if (aroundCommit != null) aroundCommit(markAndCommit) else markAndCommit()
                        }
                    } else {
                        aroundCommit
                    }
                suspend fun attempt(): SyncResult {
                    val token = when (val auth = authorizer.authorize()) {
                        is DriveAuthorization.Granted -> auth.accessToken
                        is DriveAuthorization.NeedsConsent -> return SyncResult.AuthorizationRequired(auth.pendingIntent)
                        DriveAuthorization.Unavailable -> return SyncResult.NotConfigured
                        is DriveAuthorization.Failed -> return SyncResult.AuthorizationFailed(auth.reason, auth.retryable)
                    }
                    return try {
                        runWithToken(
                            token = token,
                            repository = repository,
                            mode = mode,
                            typedPassphrase = typedPassphrase,
                            aroundCommit = trackedAroundCommit,
                            initialSeen = carriedSeen,
                            onSeen = { carriedSeen = it }
                        )
                    } catch (expired: DriveAuthException) {
                        authorizer.forget(token)
                        throw expired
                    }
                }
                try {
                    attempt()
                } catch (expired: DriveAuthException) {
                    // A token can lapse partway through a sync: retry once with a renewed token
                    // while carrying forward every merge input already seen, unless Restore committed.
                    if (committedLocally) throw expired
                    attempt()
                }
            }
        }

    private suspend fun runWithToken(
        token: String,
        repository: ProjectRepository,
        mode: Mode,
        typedPassphrase: CharArray?,
        aroundCommit: (suspend (commit: suspend () -> Unit) -> Unit)?,
        initialSeen: SyncBlob?,
        onSeen: (SyncBlob) -> Unit
    ): SyncResult {
        // Only Restore may touch local recordings, so only it finishes an interrupted restore.
        if (mode == Mode.RESTORE) RecordingFileStore.recoverInterruptedRestores(filesDir)
        val legacyFile = unmigratedLegacyFile(token)
        val storedPassphrase = secureKeyStore.getKey(LEGACY_PASSPHRASE_KEY)
        val passphrase = typedPassphrase ?: storedPassphrase.takeIf { it.isNotEmpty() }?.toCharArray()
        var legacy: SyncBlob? = null
        var move: LegacyMove? = null
        when (decideLegacyBackupAction(legacyFile != null, passphrase != null)) {
            LegacyBackupAction.MIGRATE -> {
                legacy = openLegacyManifest(token, legacyFile!!, passphrase!!)
                if (legacy == null && typedPassphrase != null) return SyncResult.WrongPassphrase
                if (legacy != null) move = moveLegacyRecordings(token, legacy, passphrase)
            }
            LegacyBackupAction.FORGET_PASSPHRASE -> if (storedPassphrase.isNotEmpty()) {
                secureKeyStore.removeKey(LEGACY_PASSPHRASE_KEY)
            }
            LegacyBackupAction.OFFER_MIGRATION, LegacyBackupAction.NONE -> Unit
        }

        val setAsideBefore = repository.recoveredSongs().size
        // Migration merges into Drive only; this device changes only on Restore.
        val outcome = pushMerge(
            token = token,
            repository = repository,
            applyLocally = mode == Mode.RESTORE,
            // Every older recording, with its original time, joins the gathered inputs so
            // tombstones resolve against all of them at once.
            extraRemote = legacy?.let(::legacyInputs),
            requireRemote = mode == Mode.RESTORE,
            unlistable = legacy?.recordings.orEmpty().map { it.identityKey }.filterNot { it in move?.moved.orEmpty() }.toSet(),
            aroundCommit = aroundCommit,
            initialSeen = initialSeen,
            onSeen = onSeen
        ) ?: return SyncResult.NoBackup

        var migrated = false
        var unmovedSongs = 0
        var unmovedRecordings = 0
        if (legacy != null && move != null) {
            // Checked against the older backup with its times established exactly as the merge saw them.
            val established = repository.establishPrecedence(listOf(legacyInputs(legacy)), now()).single()
            unmovedSongs = unpreservedLegacySongs(established, outcome.written)
            unmovedRecordings = unverifiedLegacyRecordings(token, established, outcome.written)
            if (unmovedSongs == 0 && unmovedRecordings == 0) {
                // The older backup's files are never deleted: another older device may still
                // write to them. This device remembers which version it moved and stops
                // offering it; a newer version is offered again.
                secureKeyStore.setKey(LEGACY_MIGRATED_KEY, legacyVersionKey(legacyFile!!))
                secureKeyStore.removeKey(LEGACY_PASSPHRASE_KEY)
                migrated = true
            }
        }
        return SyncResult.Success(
            merged = outcome.committed,
            skippedLargeRecordings = outcome.skippedLarge,
            damagedRecordings = outcome.damaged + (move?.damaged ?: 0),
            legacyBackupPresent = legacyFile != null && !migrated,
            migratedLegacyBackup = migrated,
            unmovedLegacySongs = unmovedSongs,
            unmovedLegacyRecordings = unmovedRecordings,
            unmigratedRecordings = outcome.notMigrated,
            conflictingRecordings = outcome.conflicting,
            songsSetAside = repository.recoveredSongs().size - setAsideBefore,
            deletedRecordingsKeptInDrive = outcome.keptDeleted,
            missingRecordings = outcome.missing,
            restoredRecordings = outcome.restored
        )
    }

    private suspend fun <T> guarded(onFailure: (SyncResult) -> T, block: suspend () -> T): T =
        try {
            block()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: DamagedBackupException) {
            onFailure(SyncResult.CorruptRemote)
        } catch (_: UnsupportedBackupVersionException) {
            onFailure(SyncResult.UnsupportedVersion)
        } catch (_: DriveAuthException) {
            onFailure(SyncResult.NetworkError("Drive authorization expired — tap Back up now to sign in again."))
        } catch (e: DriveNetworkException) {
            onFailure(SyncResult.NetworkError(e.message ?: "Drive request failed — check your connection."))
        } catch (_: IOException) {
            onFailure(SyncResult.LocalStorageError)
        } catch (e: Exception) {
            onFailure(SyncResult.UnknownError(e))
        }

    private suspend fun readRemote(token: String, repository: ProjectRepository?): RemoteState {
        val files = driveClient.listFilesByNamePrefix(token, BackupManifest.FILE_NAME)
            .filter { it.name == BackupManifest.FILE_NAME }
            .sortedBy { it.modifiedTime ?: "" }
        if (files.isEmpty()) return RemoteState(null, emptyList(), null)
        // Gathered, not resolved: oldest first, so the newest manifest's recording entries win.
        val decoded = files.map { BackupManifest.decode(driveClient.downloadFile(token, it.id, MAX_SYNC_BLOB_BYTES)) }
        // A32: each manifest's missing times are fixed before the duplicates are compared.
        val blob = SyncMerger.gather(*(repository?.establishPrecedence(decoded, now()) ?: decoded).toTypedArray())
        return RemoteState(files.last(), files.dropLast(1), blob)
    }

    /**
     * Merge local into the Drive manifest, write it, and read it back. With
     * [applyLocally] the merged library is also committed here and missing
     * recordings downloaded. Returns null only when [requireRemote] and Drive
     * holds no backup.
     */
    private suspend fun pushMerge(
        token: String,
        repository: ProjectRepository,
        applyLocally: Boolean,
        extraRemote: SyncBlob?,
        requireRemote: Boolean,
        unlistable: Set<String> = emptySet(),
        aroundCommit: (suspend (commit: suspend () -> Unit) -> Unit)? = null,
        initialSeen: SyncBlob? = null,
        onSeen: (SyncBlob) -> Unit = {}
    ): PushOutcome? {
        // Every input seen by an earlier attempt (its local, remote and any conflicting
        // read-back) is carried forward unresolved, including across a mid-run token renewal.
        var seen: SyncBlob? = initialSeen
        repeat(MAX_MANIFEST_WRITE_ATTEMPTS) {
            val base = repository.snapshotLocalSyncBase()
            // A17: Back up never moves a file; one still awaiting its A36 rename is left out and reported.
            val notMigrated = mutableListOf<File>()
            val scannedFiles = snapshotLocalRecordings(repository, filesDir, base.pendingIds, moveFiles = applyLocally, notListed = notMigrated)
            // Live, Trash and oversized recordings all join the inputs (unfiltered by
            // tombstones); resolution decides once, with every input present.
            // A42: this device's One Liners, with the audio each file holds now.
            val oneLinerState = oneLiners()?.syncSnapshot()
            val local = base.blob.copy(
                recordings = scannedFiles.map { it.entry }, savedByClientId = clientId(),
                oneLiners = oneLinerState?.active.orEmpty(), trashedOneLiners = oneLinerState?.trashed.orEmpty()
            )
            val remote = readRemote(token, repository)
            if (requireRemote && remote.blob == null && extraRemote == null) return null

            // A32: missing precedence times are fixed (and persisted) before anything is compared.
            val inputs = repository.establishPrecedence(listOfNotNull(seen, local, extraRemote, remote.blob), now())
            // Every later use of this device's recordings (uploads, skips, reports) sees the established times.
            val established = inputs[if (seen != null) 1 else 0].recordings.associateBy { it.id }
            val localFiles = scannedFiles.map { file -> established[file.entry.id]?.let { file.copy(entry = it) } ?: file }
            val liveFiles = localFiles.filterNot { it.inTrash }
            val gathered = SyncMerger.gather(*inputs.toTypedArray())
            onSeen(gathered)
            var merged = SyncMerger.resolve(gathered).copy(savedByClientId = clientId())
            // A42: One Liners are settled with this device's restore and Delete forever times.
            merged = OneLinerMerger.resolve(merged, oneLinerState?.ledger ?: OneLinerLedger(), now(), oneLinerState?.trashedIds.orEmpty())
            // A41: a song from any input whose repaired time lost to a tombstone is kept aside on
            // this device before the manifest that held it is overwritten.
            // Back up leaves this device's lists as they are, so a version they hold by content needs
            // no copy; Restore is about to apply the result here, so every losing version is kept now.
            repository.setAsideRepairedLosers(gathered, merged, heldHere = if (applyLocally) null else local)
            // Evidence that is not uploadable here (Trash, too large, older recordings that
            // could not move) shapes tombstones but is listed only if Drive already lists it.
            // The name Drive acknowledges for each recording, read from Drive's own entry: a tie
            // in precedence can keep this device's entry in the merge, but not its name.
            val remoteNames = remote.blob?.recordings.orEmpty().associate { it.id to it.fileName }
            val listedRemotely = remoteNames.keys
            val liveById = liveFiles.associateBy { it.entry.id }
            val heldById = localFiles.associateBy { it.entry.id }
            val recordsById = repository.recordingRecords().associateBy { it.id }
            val uploadableIds = liveFiles.filter { it.entry.isTransferable }.mapTo(HashSet()) { it.entry.id }
            val evidenceOnly = localFiles.filterNot { it.entry.id in uploadableIds }.mapTo(HashSet()) { it.entry.id } +
                (unlistable - uploadableIds)
            merged = merged.copy(
                recordings = merged.recordings
                    .filterNot { it.id in evidenceOnly && it.id !in listedRemotely }
                    // A36: the display name is metadata. A rename made here and not yet written, or
                    // a recording Drive does not list yet, carries this device's name; otherwise
                    // Drive's name stands and this device takes it after the write.
                    .map { entry ->
                        // Live or in Trash: a rename made here before trashing is still this device's to write.
                        val held = heldById[entry.id] ?: return@map entry
                        val renamedHere = recordsById[entry.id]?.displayNameChanged == true
                        val name = if (renamedHere || entry.id !in listedRemotely) held.entry.fileName
                        else remoteNames.getValue(entry.id)
                        entry.copy(fileName = name, driveName = RecordingManifestEntry.driveNameFor(entry.projectId, name))
                    }
            )
            // Every raw object under one name is a candidate: several can exist after a race.
            val driveFiles = driveClient.listFilesByNamePrefix(token, BackupManifest.RECORDING_PREFIX).groupBy { it.name }
            fun intact(file: DriveFileMetadata, entry: RecordingManifestEntry) =
                file.appProperties["sha256"] == entry.sha256 && file.appProperties["bytes"] == entry.sizeBytes.toString()
            // A raw file counts only when its appProperties carry the listed id, hash and size.
            fun onDrive(entry: RecordingManifestEntry): Boolean =
                driveFiles[BackupManifest.recordingDriveName(entry.id)].orEmpty().any { intact(it, entry) }
            // The object a download uses: the intact one when there is one.
            fun driveFileFor(entry: RecordingManifestEntry): DriveFileMetadata? =
                driveFiles[BackupManifest.recordingDriveName(entry.id)].orEmpty().let { candidates ->
                    candidates.firstOrNull { intact(it, entry) } ?: candidates.firstOrNull()
                }

            // Only this device's own bytes for the same id are ever uploaded: no other
            // recording, time or name is substituted for a listed entry.
            val uploaded = HashMap<String, String>()
            // A40: one id, one digest forever. A raw object under this id with another digest
            // (or none) is never written over; the recording is reported instead.
            // A recording held here (live or in Trash) whose bytes differ from the merged entry for
            // its id: Drive's copy is kept and listed, this device's audio stays here, and neither
            // is uploaded over or downloaded over the other. Reported, before the upload plan
            // leaves it out.
            val mergedById = merged.recordings.associateBy { it.id }
            var conflicting = localFiles.count { held -> mergedById[held.entry.id]?.let { it.sha256 != held.entry.sha256 } == true }
            val presentNames = merged.recordings.filter(::onDrive).mapTo(HashSet()) { BackupManifest.recordingDriveName(it.id) }
            val uploadable = liveFiles.map { it.entry }.filter { it.isTransferable }
            for (entry in RecordingSyncPlanner.planUploads(uploadable, merged.recordings, presentNames)) {
                val file = liveById.getValue(entry.id).file
                val name = BackupManifest.recordingDriveName(entry.id)
                // A40: one id, one digest and length forever. An object under this id that is not
                // intact here (another digest, another length, or no metadata) is never written
                // over or replaced; the recording is reported instead.
                if (driveFiles[name].orEmpty().isNotEmpty()) {
                    conflicting++
                    continue
                }
                val bytes = RecordingFileStore.readForUpload(file, entry)
                uploaded[name] = driveClient.uploadNewFile(token, name, BackupManifest.RECORDING_MIME_TYPE, bytes, recordingAppProperties(entry))
            }
            // A42: One Liner audio as raw `ol_<id>` objects, uploaded only from this device's own file
            // with the listed digest, and never over an object already under that name.
            val oneLinerObjects = if (merged.oneLiners.isEmpty() && merged.trashedOneLiners.isEmpty() && oneLinerState?.ledger?.deletedAt.isNullOrEmpty()) {
                emptyMap()
            } else {
                driveClient.listFilesByNamePrefix(token, OneLinerMerger.DRIVE_PREFIX).groupBy { it.name }
            }
            fun oneLinerIntact(file: DriveFileMetadata, entry: SyncOneLiner) =
                file.appProperties["sha256"] == entry.audioSha256 && file.appProperties["bytes"] == entry.audioBytes.toString()
            for (entry in merged.oneLiners + merged.trashedOneLiners) {
                if (!entry.hasBackedUpAudio) continue
                val state = oneLinerState ?: continue
                val held = state.audioFiles[entry.id] ?: continue
                val mine = (state.active + state.trashed).firstOrNull { it.id == entry.id } ?: continue
                if (mine.audioSha256 != entry.audioSha256 || mine.line.audioFileName != entry.line.audioFileName) continue
                val name = OneLinerMerger.driveName(entry.id)
                val existing = oneLinerObjects[name].orEmpty()
                if (existing.any { oneLinerIntact(it, entry) }) continue
                if (existing.isNotEmpty()) {
                    conflicting++
                    continue
                }
                val bytes = withContext(Dispatchers.IO) { held.readBytes() }
                if (bytes.size.toLong() != entry.audioBytes || BackupManifest.sha256Hex(bytes) != entry.audioSha256) continue
                driveClient.uploadNewFile(
                    token, name, BackupManifest.RECORDING_MIME_TYPE, bytes,
                    mapOf("id" to entry.id, "sha256" to entry.audioSha256!!, "bytes" to entry.audioBytes.toString(), "kind" to "oneLiner")
                )
            }

            val writtenAt = now()
            // A32: every entry keeps the precedence time fixed when it was gathered; a write never stamps one.
            val bytes = BackupManifest.encode(merged, writtenAt, clientId())
            if (bytes.size > MAX_SYNC_BLOB_BYTES) throw DriveNetworkException("Drive backup exceeds the allowed size")
            // Another device wrote while recordings uploaded: merge its manifest before writing ours.
            if (manifestVersions(token) != remote.versions) {
                seen = gathered
                return@repeat
            }
            val manifestId = remote.primary?.id?.also {
                driveClient.updateFile(token, it, BackupManifest.MIME_TYPE, bytes)
            } ?: driveClient.uploadNewFile(token, BackupManifest.FILE_NAME, BackupManifest.MIME_TYPE, bytes)

            // Read back: another device may have written between our read and our write.
            val readBack = driveClient.downloadFile(token, manifestId, MAX_SYNC_BLOB_BYTES)
            if (BackupManifest.hashOf(readBack) != BackupManifest.hashOf(bytes)) {
                val combined = SyncMerger.gather(*repository.establishPrecedence(listOf(gathered, BackupManifest.decode(readBack)), now()).toTypedArray())
                seen = combined
                onSeen(combined)
                return@repeat
            }
            // Duplicate manifests are kept, never deleted: another device may write one after our
            // listing, and Drive has no conditional delete, so removing it could lose that write.
            // A40: a raw object goes only when its stored id, digest and length match an entry
            // gathered this run that a winning tombstone covers, and only by its own Drive file id.
            // A41: a recording whose time was only a repair is never deleted for losing to a
            // tombstone: its raw object stays in Drive (unlisted) and is reported.
            val tombstones = SyncMerger.Tombstones(merged.deletions)
            val gatheredById = gathered.recordings.groupBy { it.id }
            var keptDeleted = 0
            for ((driveName, files) in driveFiles) {
                for (file in files) {
                    val id = file.appProperties["id"] ?: continue
                    if (driveName != BackupManifest.recordingDriveName(id)) continue
                    if (merged.recordings.any { it.id == id }) continue
                    val covered = gatheredById[id].orEmpty().filter { entry ->
                        file.appProperties["sha256"] == entry.sha256 && file.appProperties["bytes"] == entry.sizeBytes.toString() &&
                            tombstones.removes(entry)
                    }
                    when {
                        covered.isEmpty() -> Unit
                        covered.any { it.precedenceRepaired } -> keptDeleted++
                        else -> driveClient.deleteFile(token, file.id)
                    }
                }
            }

            // A42: the audio of a line deleted forever here goes from Drive once no listed line names it.
            val listedOneLiners = (merged.oneLiners + merged.trashedOneLiners).mapTo(HashSet()) { it.id }
            for (id in oneLinerState?.ledger?.deletedAt?.keys.orEmpty()) {
                if (id in listedOneLiners) continue
                oneLinerObjects[OneLinerMerger.driveName(id)].orEmpty()
                    .filter { it.appProperties["id"] == id }
                    .forEach { driveClient.deleteFile(token, it.id) }
            }

            var damaged = 0
            var missing = 0
            var restored = 0
            var committed = merged
            // A36: each held recording now has the display name just written (metadata only; no
            // file changes), and a rename made here is written. A rename made while this ran stays.
            val written = merged.recordings.associate { it.id to it.fileName }
            repository.updateRecordingRecords { records ->
                records.map { r ->
                    val name = written[r.id]?.takeIf { r.path != null } ?: return@map r
                    val before = recordsById[r.id]
                    if (before != null && (r.displayName != before.displayName || r.displayNameChanged != before.displayNameChanged)) return@map r
                    // A rename here stays pending until its own name is what was written.
                    if (r.displayNameChanged && r.displayName != name) return@map r
                    if (r.displayName == name && !r.displayNameChanged) r else r.copy(displayName = name, displayNameChanged = false)
                }
            }
            if (applyLocally) {
                val filesById = merged.recordings.mapNotNull { entry ->
                    driveFileFor(entry)?.let { BackupManifest.recordingDriveName(entry.id) to it.id }
                }.toMap()
                // Every object under a name, intact-looking first: a download tries them in turn.
                val candidates = merged.recordings.associate { entry ->
                    entry.id to driveFiles[BackupManifest.recordingDriveName(entry.id)].orEmpty()
                        .sortedBy { if (intact(it, entry)) 0 else 1 }.map { it.id }
                }
                damaged += restoreRemoteRecordings(token, repository, merged.recordings, filesById + uploaded, localFiles, candidates, merged.deletions)
                val heldHere = localFiles.mapTo(HashSet()) { it.entry.id }
                missing += merged.recordings.count { it.isTransferable && it.id !in heldHere && driveFileFor(it) == null }
                // A42: One Liner audio this device lacks is placed before the rows that name it.
                oneLiners()?.let { store ->
                    val (oneLinerDamaged, oneLinerMissing) = restoreOneLinerAudio(token, store, merged, oneLinerObjects)
                    damaged += oneLinerDamaged
                    missing += oneLinerMissing
                }
                // The unresolved inputs go to the transactional apply, which resolves them
                // once more together with what this device holds at commit time.
                // The apply needs the last reconciliation to still hold (it throws otherwise).
                val commit: suspend () -> Unit = {
                    RecordingTransitions.reconcile(repository, filesDir)
                    committed = repository.applySyncResult(gathered, base)
                    oneLiners()?.applySync(merged.oneLiners, merged.trashedOneLiners, now())
                }
                if (aroundCommit != null) aroundCommit(commit) else commit()
                quarantineDeletedRecordings(repository, filesDir)
                // What is actually here now, not what the manifest lists.
                val committedIds = committed.recordings.mapTo(HashSet()) { it.id }
                restored = repository.recordingRecords().count { it.id in committedIds && it.trashedAt == null && it.path != null }
            }
            // A29: a recording too large to move counts as backed up only when its raw Drive
            // object is there with this hash and size; otherwise it is reported as skipped.
            val allowed = recordingsAllowedForUpload(liveFiles.map { it.entry }, emptyList(), merged.deletions)
            // Held here, live or in Trash: not a remote recording this device lacks.
            val heldIds = localFiles.mapTo(HashSet()) { it.entry.id }
            val listedIds = merged.recordings.mapTo(HashSet()) { it.id }
            val skipped = allowed.count { !it.isTransferable && !onDrive(it) } +
                // A Trash-held recording Drive lists but does not hold intact is unpreserved too.
                localFiles.count { it.inTrash && !it.entry.isTransferable && it.entry.id in listedIds && !onDrive(it.entry) } +
                merged.recordings.count { !it.isTransferable && it.id !in heldIds }
            return PushOutcome(merged, committed, skipped, damaged, notMigrated.size, conflicting, keptDeleted, missing, restored)
        }
        throw DriveNetworkException(CONFLICT_MESSAGE)
    }

    /**
     * A42: downloads the audio of each listed One Liner whose file is not here, verified by
     * size and digest before it is placed; nothing here is replaced. Returns how many did not
     * match their digest and how many Drive does not hold.
     */
    private suspend fun restoreOneLinerAudio(
        token: String,
        store: OneLinersStore,
        merged: SyncBlob,
        objects: Map<String, List<DriveFileMetadata>>
    ): Pair<Int, Int> {
        var damaged = 0
        var missing = 0
        val placed = HashSet<String>()
        for (entry in merged.oneLiners + merged.trashedOneLiners) {
            val fileName = entry.line.audioFileName ?: continue
            if (!entry.hasBackedUpAudio || fileName in placed || store.hasAudio(fileName)) continue
            if (entry.audioBytes!! > RecordingManifestEntry.MAX_SYNC_RECORDING_BYTES) continue
            val candidates = objects[OneLinerMerger.driveName(entry.id)].orEmpty()
                .sortedBy { if (it.appProperties["sha256"] == entry.audioSha256) 0 else 1 }
            if (candidates.isEmpty()) {
                missing++
                continue
            }
            val bytes = candidates.firstNotNullOfOrNull { file ->
                runCatching { driveClient.downloadFile(token, file.id, entry.audioBytes) }
                    // A copy too large for its listing, or one gone since the listing, is not this take's audio.
                    .getOrElse { if (it is DriveDownloadTooLargeException || (it is DriveHttpException && it.statusCode == 404)) null else throw it }
                    ?.takeIf { it.size.toLong() == entry.audioBytes && BackupManifest.sha256Hex(it) == entry.audioSha256 }
            }
            if (bytes == null) {
                damaged++
                continue
            }
            if (store.placeAudio(fileName, bytes, entry.audioSha256!!)) placed += fileName
        }
        return damaged to missing
    }

    /**
     * The older backup as merge input: each recording keeps its derived id and its
     * original time, and each pre-v4 name-only recording tombstone also becomes an id
     * tombstone for the older recordings it names.
     */
    private fun legacyInputs(legacy: SyncBlob): SyncBlob {
        val converted = legacy.recordings.flatMap { entry ->
            legacy.deletions
                .filter { it.recordingId == null && it.fileName == entry.fileName && it.projectId == entry.projectId }
                .map { it to it.copy(recordingId = entry.id) }
        }
        // A name tombstone that names an older recording becomes that recording's id
        // tombstone only; one that names none stays and can match only pre-v4 ids.
        val replaced = converted.mapTo(HashSet()) { it.first }
        return legacy.copy(
            recordings = legacy.recordings.map { it.copy(uploadedAt = it.precedenceTime) },
            deletions = legacy.deletions.filterNot { it in replaced } + converted.map { it.second }
        )
    }

    /** Null when the passphrase does not open it; throws [DamagedBackupException] when it opens but cannot be read. */
    private suspend fun openLegacyManifest(token: String, file: DriveFileMetadata, passphrase: CharArray): SyncBlob? {
        val envelope = driveClient.downloadFile(token, file.id, MAX_SYNC_BLOB_BYTES)
        val opened = try {
            SyncBlobCrypto.openManifest(envelope, passphrase)
        } catch (e: SyncBlobFormatException) {
            throw DamagedBackupException(e)
        } catch (_: SyncBlobSealException) {
            return null
        }
        val blob = try {
            legacyJson.decodeFromString<SyncBlob>(opened.plaintext.toString(Charsets.UTF_8))
        } catch (e: Exception) {
            throw DamagedBackupException(e)
        }
        if (blob.version != opened.version) throw DamagedBackupException()
        return blob
    }

    /**
     * Decrypts every RAI1 recording of the older backup in memory and uploads it raw,
     * deleted ones included, so nothing in it is lost when it is removed. Nothing is
     * written to this device. Returns the moved recordings that are still live (to
     * list in the manifest) and how many failed decryption or their hash.
     */
    private suspend fun moveLegacyRecordings(
        token: String,
        legacy: SyncBlob,
        passphrase: CharArray
    ): LegacyMove {
        val driveFiles = driveClient.listFilesByNamePrefix(token, RecordingManifestEntry.DRIVE_PREFIX)
            .associateBy { it.name }
        val moved = HashSet<String>()
        var damaged = 0
        for (entry in legacy.recordings) {
            if (!entry.isTransferable) continue
            val name = BackupManifest.recordingDriveName(entry.id)
            val existing = driveFiles[name]
            if (existing == null) {
                val legacyId = driveFiles[entry.driveName]?.id ?: continue
                val envelope = driveClient.downloadFile(token, legacyId, SyncBlobCrypto.envelopeSizeForPlaintext(entry.sizeBytes))
                val plaintext = try {
                    SyncBlobCrypto.open(envelope, passphrase)
                } catch (_: SyncBlobSealException) {
                    null
                }
                if (plaintext == null || plaintext.size.toLong() != entry.sizeBytes || BackupManifest.sha256Hex(plaintext) != entry.sha256) {
                    damaged++
                    continue
                }
                driveClient.uploadNewFile(token, name, BackupManifest.RECORDING_MIME_TYPE, plaintext, recordingAppProperties(entry))
            } else if (existing.appProperties["sha256"] != entry.sha256 || existing.appProperties["bytes"] != entry.sizeBytes.toString()) {
                continue // A different recording holds that name; verification counts it as unmoved.
            }
            moved += entry.identityKey
        }
        return LegacyMove(moved, damaged)
    }

    /**
     * Older songs not carried by the verified manifest: each must be there with the
     * same content, or superseded by a newer edit of the same song (the merge rule),
     * or removed by a newer tombstone.
     */
    private fun unpreservedLegacySongs(legacy: SyncBlob, written: SyncBlob): Int {
        val writtenById = written.projects.associateBy { it.id } + written.trashed.associate { it.project.id to it.project }
        val tombstones = SyncMerger.mergeDeletions(written.deletions + legacy.deletions)
            .filter { it.isSongTombstone }.associateBy { it.projectId }
        // The same song in Drive, with this content or a newer edit (A37: a real time beats a repair).
        fun preserved(old: com.rhymeai.app.data.model.SongProject): Boolean {
            val kept = writtenById[old.id] ?: return false
            val sameContent = kept.title == old.title && kept.lyrics == old.lyrics && kept.theme == old.theme
            return sameContent || SyncMerger.supersedes(kept.updatedAt, kept.precedenceRepaired, old.updatedAt, old.precedenceRepaired)
        }
        // A38: an active song meets a tombstone by its own time, a Trash entry by its Trash time.
        val active = legacy.projects.count { old ->
            tombstones[old.id]?.let { SyncMerger.deletes(it, old.updatedAt, old.precedenceRepaired) } != true && !preserved(old)
        }
        val trashed = legacy.trashed.count { old ->
            tombstones[old.project.id]?.let { SyncMerger.deletes(it, old.deletedAt, old.deletedAtRepaired) } != true && !preserved(old.project)
        }
        return active + trashed
    }

    /**
     * Every recording of the older backup, deleted ones included, must be a raw file in
     * Drive whose appProperties hash and size match; a live one must also be listed in
     * the written manifest with that hash. Returns how many are not.
     */
    private suspend fun unverifiedLegacyRecordings(token: String, legacy: SyncBlob, written: SyncBlob): Int {
        if (legacy.recordings.isEmpty()) return 0
        val listed = written.recordings.associateBy { it.identityKey }
        val raw = driveClient.listFilesByNamePrefix(token, BackupManifest.RECORDING_PREFIX).associateBy { it.name }
        val live = recordingsAllowedForUpload(legacy.recordings, written.deletions, legacy.deletions)
            .mapTo(HashSet()) { it.identityKey }
        // A deleted older recording needs no raw copy: its encrypted original is never deleted (A40 removes the raw one).
        val tombstones = SyncMerger.Tombstones(written.deletions)
        return legacy.recordings.filterNot { it.identityKey !in live && tombstones.removes(it) }.count { entry ->
            val file = raw[BackupManifest.recordingDriveName(entry.id)]
            val rawMatches = file != null && file.appProperties["sha256"] == entry.sha256 &&
                file.appProperties["bytes"] == entry.sizeBytes.toString()
            !rawMatches || (entry.identityKey in live && listed[entry.identityKey]?.sha256 != entry.sha256)
        }
    }

    /** Returns how many downloads were discarded because their bytes did not match the manifest. */
    private suspend fun restoreRemoteRecordings(
        token: String,
        repository: ProjectRepository,
        remoteManifest: List<RecordingManifestEntry>,
        remoteFilesByName: Map<String, String>,
        local: List<LocalRecordingFile>,
        candidates: Map<String, List<String>> = emptyMap(),
        runDeletions: List<SyncDeletion> = emptyList()
    ): Int {
        // A recording held here, live or in Trash, is never downloaded again; nor is one a known
        // tombstone removes or an unknown-time one suspends.
        val plan = RecordingSyncPlanner.planRestores(
            local = local.map { it.entry },
            remoteManifest = remoteManifest,
            remoteFilesByName = remoteFilesByName
        ).filterNot { withheld(repository, runDeletions, it.entry) }
        if (plan.isEmpty()) return 0
        val restoreBytes = requireTransferableRecordings(plan.map { it.entry })
        val requiredFreeBytes = try {
            Math.addExact(restoreBytes, MIN_FREE_AFTER_RECORDING_RESTORE_BYTES)
        } catch (e: ArithmeticException) {
            throw DriveNetworkException("Recording transfer exceeds the allowed size", e)
        }
        if (usableSpace(filesDir) < requiredFreeBytes) {
            throw DriveNetworkException("Not enough storage to restore recordings safely")
        }

        // Each chunk is its own transaction. A failure leaves earlier chunks
        // committed; the next restore plans only what is still missing.
        var damaged = 0
        for (chunk in RecordingSyncPlanner.chunkRestores(plan)) {
            damaged += restoreRecordingChunk(token, repository, chunk, candidates, runDeletions)
        }
        return damaged
    }

    /** A recording this device's current tombstones, or this run's, remove or suspend. */
    private suspend fun withheld(repository: ProjectRepository, runDeletions: List<SyncDeletion>, entry: RecordingManifestEntry): Boolean =
        SyncMerger.Tombstones(SyncMerger.mergeDeletions(repository.syncDeletions() + runDeletions))
            .let { it.removes(entry) || it.suspends(entry) }

    private suspend fun restoreRecordingChunk(
        token: String,
        repository: ProjectRepository,
        chunk: List<RecordingRestorePlan>,
        candidates: Map<String, List<String>>,
        runDeletions: List<SyncDeletion>
    ): Int {
        val stageDirectory = Files.createTempDirectory(filesDir.toPath(), RecordingFileStore.RESTORE_STAGE_PREFIX).toFile()
        var damaged = 0
        try {
            val staged = chunk.mapNotNull { restore ->
                // Several raw objects can share a name after a race: the first whose bytes match
                // the manifest's size and digest is used, whatever order Drive lists them in.
                val ids = (listOf(restore.remoteFileId) + candidates[restore.entry.id].orEmpty()).distinct()
                val bytes = ids.withIndex().firstNotNullOfOrNull { (i, id) ->
                    val downloaded = try {
                        driveClient.downloadFile(token, id, restore.entry.sizeBytes)
                    } catch (e: DriveNetworkException) {
                        if (i == ids.lastIndex) throw e else null
                    }
                    downloaded?.takeIf { it.size.toLong() == restore.entry.sizeBytes && BackupManifest.sha256Hex(it) == restore.entry.sha256 }
                }
                if (bytes == null) {
                    damaged++
                    return@mapNotNull null
                }
                // Re-read after the download wait, immediately before staging: a deletion or an
                // unknown-time suspension stored meanwhile keeps this recording out.
                if (withheld(repository, runDeletions, restore.entry)) return@mapNotNull null
                RecordingFileStore.stageRestore(stageDirectory, restore.entry, bytes)
            }
            // Published as `<id>.<ext>` with the entry's display name and time.
            RecordingFileStore.commitStagedRestores(repository, filesDir, staged)
        } finally {
            stageDirectory.deleteRecursively()
        }
        return damaged
    }
}
