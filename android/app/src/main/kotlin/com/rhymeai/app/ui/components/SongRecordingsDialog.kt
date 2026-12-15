package com.rhymeai.app.ui.components

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import com.rhymeai.app.service.RecordingBatchImport
import com.rhymeai.app.service.VoiceMemo
import com.rhymeai.app.service.VoiceMemoService
import androidx.compose.ui.graphics.Color
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.motion.writerRowMotion
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * The system picker opens on Recent, which skips the media Audio root (it has no FLAG_SUPPORTS_RECENTS),
 * so a first import showed an empty "No items" screen on devices full of audio. Start on Audio instead.
 * Several files can be picked at once, as on the Mac.
 */
internal object OpenAudioDocuments : ActivityResultContracts.OpenMultipleDocuments() {
    val audioRoot = DocumentsContract.buildRootUri("com.android.providers.media.documents", "audio_root")
    override fun createIntent(context: Context, input: Array<String>) =
        super.createIntent(context, input).putExtra(DocumentsContract.EXTRA_INITIAL_URI, audioRoot)
}

/** The picked document's file name, for naming a file that did not import. */
internal fun audioDocumentName(context: Context, uri: Uri): String =
    runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
    }.getOrNull() ?: uri.lastPathSegment?.substringAfterLast('/') ?: "Recording"

/** The recordings sheets' search field. */
@Composable
internal fun RecordingsSearchField(search: String, onSearchChange: (String) -> Unit) {
    OutlinedTextField(
        value = search, onValueChange = onSearchChange,
        placeholder = { Text("Search recordings") }, singleLine = true,
        // The placeholder names the empty field; once typed text hides it, the description keeps the field named.
        modifier = Modifier.fillMaxWidth().semantics { if (search.isNotEmpty()) contentDescription = "Search recordings" },
        shape = RoundedCornerShape(DesignTokens.Radius.lg),
        // A raised search field, as in the songs drawer: borderless at rest, outlined when focused.
        colors = OutlinedTextFieldDefaults.colors(
            unfocusedBorderColor = if (LocalHighTextContrastEnabled.current) MaterialTheme.colorScheme.outline else Color.Transparent,
            focusedBorderColor = MaterialTheme.colorScheme.primary,
            unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainerLow,
            focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerLow
        )
    )
}

/** Moves [memo] to Trash with an Undo snackbar; [onChanged] refreshes the list after each move. */
internal suspend fun trashRecordingWithUndo(
    service: VoiceMemoService,
    memo: VoiceMemo,
    snackbar: SnackbarHostState,
    onChanged: () -> Unit
) {
    val trashed = service.trashMemo(memo)
    onChanged()
    if (trashed == null) snackbar.showSnackbar("Could not move recording to Trash. Check free storage, then try again.")
    else if (snackbar.showSnackbar("Recording moved to Trash", "Undo", duration = SnackbarDuration.Short) == SnackbarResult.ActionPerformed) {
        val restored = service.restoreTrashedMemo(trashed)
        onChanged()
        if (!restored) snackbar.showSnackbar("Could not restore recording; it is still in Trash. Check free storage, then try again.")
    }
}

/** A library bound to the song that opened it, including while the picker is away. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun SongRecordingsDialog(
    projectId: String,
    songTitle: String,
    service: VoiceMemoService,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var isClosing by remember { mutableStateOf(false) }
    var didFinish by remember { mutableStateOf(false) }

    fun finishClose() {
        if (didFinish) return
        didFinish = true
        onDismiss()
    }

    fun closeSheet() {
        if (isClosing || didFinish) return
        isClosing = true
        scope.launch {
            try {
                sheetState.hide()
            } finally {
                if (!sheetState.isVisible) finishClose()
                else isClosing = false
            }
        }
    }

    var revision by remember(projectId) { mutableIntStateOf(0) }
    var importing by remember { mutableStateOf(false) }
    var search by rememberSaveable(projectId) { mutableStateOf("") }
    var selecting by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf(emptySet<String>()) }
    var confirmBulkTrash by remember { mutableStateOf(false) }
    var listFailed by remember { mutableStateOf(false) }
    val memos by produceState<List<VoiceMemo>?>(null, projectId, revision, service.isRecording) {
        // Fails closed: if what is deleted cannot be read, nothing is listed (A28/A31).
        value = try {
            service.memosForProject(projectId).also { listFailed = false }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            listFailed = true
            emptyList()
        }
    }
    val animationsEnabled = LocalAnimationsEnabled.current
    var sawRecordings by remember { mutableStateOf(false) }
    LaunchedEffect(memos?.isNotEmpty()) { if (memos?.isNotEmpty() == true) sawRecordings = true }
    LaunchedEffect(service) { service.deletionChanges.collect { revision++ } }
    // A27: finished takes whose save failed stay listed here until Retry saves them.
    val waitingTakes by produceState(emptyList<VoiceMemoService.WaitingTake>(), projectId, revision, service.isRecording) {
        value = try {
            service.waitingTakes(projectId)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // A staging folder that cannot be read is reported, never shown as no waiting takes.
            listFailed = true
            value
        }
    }
    val waiting = waitingTakes.count { it.finished }
    // T5.8: takes the recorder never finished stay listed until set aside (their audio is kept).
    val failed = waitingTakes.count { it.failed }
    val unsaved = waitingTakes.size - waiting - failed
    DisposableEffect(service) { onDispose { service.stopPlayback() } }
    val context = LocalContext.current
    val picker = rememberLauncherForActivityResult(OpenAudioDocuments) { uris ->
        if (uris.isNotEmpty()) {
            importing = true
            scope.launch {
                try {
                    val outcome = RecordingBatchImport.importAll(uris, { audioDocumentName(context, it) }) { uri ->
                        service.importRecording(projectId, uri)
                        // Each file shows as it lands, so a long batch is visibly moving.
                        revision++
                    }
                    RecordingBatchImport.failureMessage(uris.size, outcome)?.let { snackbar.showSnackbar(it, withDismissAction = true, duration = SnackbarDuration.Long) }
                } finally {
                    importing = false
                }
            }
        }
    }
    if (confirmBulkTrash) {
        AlertDialog(
            onDismissRequest = { confirmBulkTrash = false },
            title = { Text("Move recordings to Trash?") },
            text = { Text("${selected.size} recordings will stay in Trash Bin for 30 days.") },
            confirmButton = {
                TextButton(onClick = {
                    confirmBulkTrash = false
                    scope.launch {
                        val results = memos.orEmpty().filter { it.file.absolutePath in selected }
                            .map { service.trashMemo(it) }
                        selected = emptySet()
                        selecting = false
                        revision++
                        if (results.any { it == null }) snackbar.showSnackbar("Some recordings could not be moved to Trash. Check free storage, then try again.")
                    }
                }) { Text("Move to Trash", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = { TextButton(onClick = { confirmBulkTrash = false }) { Text("Cancel") } }
        )
    }
    ModalBottomSheet(
        onDismissRequest = ::finishClose,
        sheetState = sheetState,
        sheetMaxWidth = DesignTokens.Drawer.expandedWidth,
        shape = RoundedCornerShape(topStart = DesignTokens.Radius.sheet, topEnd = DesignTokens.Radius.sheet),
        containerColor = MaterialTheme.colorScheme.background
    ) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(0.9f).appWritingSurface().padding(DesignTokens.Spacing.lg)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Recordings", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                TextButton(onClick = { closeSheet() }, modifier = Modifier.testTag("recordingsDone")) { Text("Done") }
            }
            Spacer(Modifier.height(DesignTokens.Spacing.sm))
            RecordingsSearchField(search) { search = it }
            if (waitingTakes.isNotEmpty()) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    listOfNotNull(
                        waiting.takeIf { it > 0 }?.let { if (it == 1) "1 recording waiting to be saved" else "$it recordings waiting to be saved" },
                        unsaved.takeIf { it > 0 }?.let { if (it == 1) "1 recording could not be saved" else "$it recordings could not be saved" },
                        failed.takeIf { it > 0 }?.let { if (it == 1) "1 recording did not finish" else "$it recordings did not finish" }
                    ).joinToString(" · "),
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.weight(1f)
                )
                if (waiting + unsaved > 0) TextButton(
                    onClick = {
                        scope.launch {
                            try {
                                service.retryWaitingTakes(projectId)
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                // T5.7: a take whose save details cannot be read gets no invented id.
                                snackbar.showSnackbar(
                                    if (waitingTakes.any { it.id == null && !it.failed }) {
                                        "A recording's save details can't be read, so it can't be saved yet. Its audio stays on this device."
                                    } else {
                                        "Couldn't save the recording. Free up storage, then tap Retry."
                                    }
                                )
                            } finally {
                                revision++
                            }
                        }
                    },
                    modifier = Modifier.testTag("retryWaitingTakes")
                ) { Text("Retry") }
                if (failed > 0) TextButton(
                    onClick = {
                        scope.launch {
                            try {
                                val moved = service.setAsideFailedTakes(projectId)
                                snackbar.showSnackbar(
                                    if (moved == 1) "1 unfinished recording was set aside. Its audio stays on this device."
                                    else "$moved unfinished recordings were set aside. Their audio stays on this device."
                                )
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                snackbar.showSnackbar("Couldn't set the recording aside. Free up storage, then try again.")
                            } finally {
                                revision++
                            }
                        }
                    },
                    modifier = Modifier.testTag("setAsideFailedTakes")
                ) { Text("Set aside") }
            }
            TextButton(
                onClick = { picker.launch(arrayOf("audio/*")) },
                enabled = !importing && !isClosing,
                modifier = Modifier.fillMaxWidth().testTag("importRecording")
            ) { Text(if (importing) "Importing…" else "Import Recording") }
            if (!memos.isNullOrEmpty()) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = {
                    selecting = !selecting
                    selected = emptySet()
                }) {
                    Text(if (selecting) "Cancel selection" else "Select")
                }
            }
            LazyColumn(Modifier.weight(1f).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
                val visible = memos.orEmpty().filter { VoiceMemoService.displayLabel(it.displayName).contains(search.trim(), ignoreCase = true) }
                if (memos == null) item { CircularProgressIndicator() }
                else if (visible.isEmpty()) item {
                    when {
                        listFailed -> Text("Recordings could not be read. Close and reopen this sheet to try again.")
                        search.isNotBlank() -> EmptyDrawerState(icon = null, text = "No recordings match your search.")
                        else -> EmptyDrawerState(
                            icon = { Icon(Icons.Default.GraphicEq, contentDescription = null) },
                            text = "No recordings yet.",
                            caption = "Tap the mic in the editor to record a voice memo.",
                            animateIn = sawRecordings
                        )
                    }
                }
                if (visible.isNotEmpty()) item {
                    Column(Modifier.padding(vertical = DesignTokens.Spacing.sm)) {
                        Text(songTitle, style = MaterialTheme.typography.titleMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(
                            "${visible.size} ${if (visible.size == 1) "recording" else "recordings"}",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
                items(visible, key = { it.file.absolutePath }) { memo ->
                    RecordingMemoRow(
                        memo = memo, service = service, isSelecting = selecting,
                        modifier = Modifier.writerRowMotion(this, animationsEnabled && search.isBlank()),
                        isSelected = memo.file.absolutePath in selected, snackbarHostState = snackbar, actionScope = scope,
                        onSelectionChanged = { checked ->
                            selected = if (checked) selected + memo.file.absolutePath else selected - memo.file.absolutePath
                        },
                        onMemoListChanged = { revision++ },
                        onTrashRequest = { target ->
                            scope.launch { trashRecordingWithUndo(service, target, snackbar) { revision++ } }
                        }
                    )
                }
            }
            if (selecting && !memos.isNullOrEmpty()) {
                TextButton(
                    onClick = { confirmBulkTrash = true },
                    enabled = selected.isNotEmpty(),
                    modifier = Modifier.align(Alignment.End),
                    colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error)
                ) { Text("Delete (${selected.size})") }
            }
            SnackbarHost(snackbar)
        }
    }
}
