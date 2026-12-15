package com.rhymeai.app.ui.components

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Notes
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import com.rhymeai.app.MainViewModel
import com.rhymeai.app.data.model.DraftVersion
import com.rhymeai.app.data.model.LyricAlternate
import androidx.compose.ui.graphics.Color
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.SurfaceLevel
import com.rhymeai.app.ui.theme.raisedSurface
import java.text.DateFormat
import java.util.Date

/** The notebook's "Keep a line for later" field (Apple `SongNotebookView`). */
internal object NotebookDraft {
    fun canKeep(draft: String): Boolean = draft.isNotBlank()

    /**
     * Keeps [draft] (trimmed) through [keep] and returns what the field shows next: empty once
     * the line is kept, the same text when it is blank or the notebook refused it.
     */
    fun submit(draft: String, keep: (String) -> Boolean): String =
        if (canKeep(draft) && keep(draft.trim())) "" else draft
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun SongNotebookSheet(viewModel: MainViewModel, onDismiss: () -> Unit) {
    var versionsSelected by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<DraftVersion?>(null) }
    var removing by remember { mutableStateOf<LyricAlternate?>(null) }
    var draft by remember { mutableStateOf("") }
    val clipboard = LocalClipboardManager.current
    val focusManager = LocalFocusManager.current
    val cardShape = CardDefaults.shape
    val cardColors = CardDefaults.cardColors(containerColor = Color.Transparent, contentColor = MaterialTheme.colorScheme.onSurface)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        modifier = Modifier.statusBarsPadding(),
        // The canvas, as in the Templates and Recordings sheets, so the raised cards read as slabs on it.
        containerColor = MaterialTheme.colorScheme.background,
        contentWindowInsets = {
            WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom)
        }
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .fillMaxHeight(0.72f)
                .padding(horizontal = DesignTokens.Spacing.xl)
                .testTag("songNotebookSheetContent")
        ) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("Song Notebook", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text("Close") }
            }
            Text("Saved on this device for this song.", style = MaterialTheme.typography.bodySmall)
            TabRow(selectedTabIndex = if (versionsSelected) 1 else 0) {
                Tab(selected = !versionsSelected, onClick = { versionsSelected = false }, text = { Text("Alternates") })
                Tab(selected = versionsSelected, onClick = { versionsSelected = true }, text = { Text("Draft History") })
            }
            viewModel.notebookError?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            if (versionsSelected) {
                TextButton(onClick = viewModel::saveDraftVersion, enabled = viewModel.notebookError == null && !viewModel.restoringDraft) { Text("Save version") }
            } else {
                OutlinedTextField(
                    value = draft,
                    onValueChange = { draft = it },
                    placeholder = { Text("Keep a line for later") },
                    minLines = 2,
                    maxLines = 6,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = DesignTokens.Spacing.sm)
                        // The placeholder names the empty field; once typed text hides it, the description keeps it named.
                        .semantics { if (draft.isNotEmpty()) contentDescription = "Keep a line for later" }
                        .testTag("notebookDraftField")
                )
                FlowRow {
                    TextButton(
                        onClick = {
                            val next = NotebookDraft.submit(draft, viewModel::keepAlternate)
                            if (next.isEmpty()) focusManager.clearFocus()
                            draft = next
                        },
                        enabled = viewModel.notebookError == null && NotebookDraft.canKeep(draft),
                        modifier = Modifier.testTag("keepAlternateDraft")
                    ) { Text("Keep alternate") }
                    TextButton(onClick = viewModel::keepSelectedLyrics, enabled = viewModel.notebookError == null && !(viewModel.pendingRewriteRange ?: viewModel.lyricsFieldValue.selection).collapsed) { Text("Keep selected lyrics") }
                }
                Text(
                    "Up to 50 alternates stay with this song on this device. Keeping a line does not change your lyrics.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            LazyColumn(
                Modifier
                    .fillMaxWidth()
                    .weight(1f),
                contentPadding = PaddingValues(bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                if (versionsSelected) {
                    if (viewModel.songWorkspace.versions.isEmpty()) item {
                        EmptyDrawerState(
                            icon = { Icon(Icons.Default.History, contentDescription = null) },
                            text = "No drafts yet.",
                            caption = "Tap Save version to keep a draft you can return to."
                        )
                    }
                    items(viewModel.songWorkspace.versions, key = { it.id }) { version ->
                        Card(onClick = { preview = version }, modifier = Modifier.fillMaxWidth().raisedSurface(SurfaceLevel.Raised, cardShape), shape = cardShape, colors = cardColors) {
                            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(version.createdAt)), style = MaterialTheme.typography.labelLarge)
                                Text(version.title.ifBlank { "Untitled Song" }, style = MaterialTheme.typography.titleMedium)
                                Text(version.lyrics.ifBlank { "No lyrics" }, maxLines = 3, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                Text("Preview version", style = MaterialTheme.typography.labelLarge)
                            }
                        }
                    }
                } else {
                    if (viewModel.songWorkspace.alternates.isEmpty()) item {
                        EmptyDrawerState(
                            icon = { Icon(Icons.Default.Notes, contentDescription = null) },
                            text = "No alternates yet.",
                            caption = "Keep a suggestion or selected lyrics to revisit them later."
                        )
                    }
                    items(viewModel.songWorkspace.alternates, key = { it.id }) { alternate ->
                        Card(Modifier.fillMaxWidth().raisedSurface(SurfaceLevel.Raised, cardShape), shape = cardShape, colors = cardColors) {
                            Column(Modifier.padding(16.dp)) {
                                Text(alternate.text)
                                FlowRow {
                                    TextButton(onClick = { clipboard.setText(AnnotatedString(alternate.text)) }) { Text("Copy") }
                                    TextButton(onClick = { if (viewModel.insertSuggestion(alternate.text)) onDismiss() }) { Text("Insert at cursor") }
                                    TextButton(onClick = { removing = alternate }) { Text("Remove") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    preview?.let { version ->
        AlertDialog(onDismissRequest = { preview = null }, title = { Text("Draft preview") }, text = {
            androidx.compose.foundation.rememberScrollState().let { scroll ->
                Column(Modifier.heightIn(max = 360.dp).then(Modifier.verticalScroll(scroll))) {
                    viewModel.notebookError?.let { Text(it, color = MaterialTheme.colorScheme.error) }
                    Text(version.title.ifBlank { "Untitled Song" }, style = MaterialTheme.typography.titleMedium)
                    Text(version.lyrics.ifBlank { "No lyrics" })
                    Text("Restoring keeps your current draft as another version.", style = MaterialTheme.typography.bodySmall)
                }
            }
        }, confirmButton = { TextButton(enabled = viewModel.notebookError == null && !viewModel.restoringDraft, onClick = { viewModel.restoreDraftVersion(version) { preview = null; onDismiss() } }) { Text("Restore version") } }, dismissButton = { TextButton(onClick = { preview = null }) { Text("Cancel") } })
    }
    removing?.let { alternate ->
        AlertDialog(onDismissRequest = { removing = null }, title = { Text("Remove alternate?") }, text = { Text("This removes the saved alternate from this song.") }, confirmButton = { TextButton(onClick = { viewModel.removeAlternate(alternate.id); removing = null }) { Text("Remove") } }, dismissButton = { TextButton(onClick = { removing = null }) { Text("Cancel") } })
    }
}
