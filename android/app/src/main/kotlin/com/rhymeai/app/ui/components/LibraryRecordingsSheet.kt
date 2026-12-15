package com.rhymeai.app.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.service.VoiceMemo
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.service.VoiceMemoSession
import com.rhymeai.app.ui.motion.writerRowMotion
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.appWritingSurface
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** The library-wide Recordings rules (Apple `MacRecordingsView.folders` / `filter`). */
internal object LibraryRecordings {
    const val DELETED_SONG_TITLE = "Deleted song"

    /** One song's recordings, newest first. [songDeleted]: no saved song has the recordings' song id. */
    data class Folder(val projectId: String, val title: String, val memos: List<VoiceMemo>, val songDeleted: Boolean)

    /**
     * Recordings grouped by song, each song's newest first, the song with the newest take first.
     * A song no longer saved is "Deleted song"; a song without a title is "Untitled Song".
     */
    fun folders(bySong: Map<String, List<VoiceMemo>>, projects: List<SongProject>): List<Folder> {
        val titles = projects.associate { it.id to VoiceMemoSession.songTitle(it.title) }
        return bySong.filterValues { it.isNotEmpty() }
            .map { (projectId, memos) ->
                val title = titles[projectId]
                Folder(projectId, title ?: DELETED_SONG_TITLE, memos.sortedByDescending { it.recordedAt }, songDeleted = title == null)
            }
            .sortedByDescending { it.memos.first().recordedAt }
    }

    /** A song whose title matches keeps all its recordings; otherwise only the recordings whose names match. */
    fun filter(folders: List<Folder>, query: String): List<Folder> {
        val needle = query.trim()
        if (needle.isEmpty()) return folders
        return folders.mapNotNull { folder ->
            if (folder.title.contains(needle, ignoreCase = true)) return@mapNotNull folder
            val memos = folder.memos.filter { VoiceMemoService.displayLabel(it.displayName).contains(needle, ignoreCase = true) }
            if (memos.isEmpty()) null else folder.copy(memos = memos)
        }
    }
}

/**
 * Every song's voice memos in one sheet, grouped by song (Apple `MacRecordingsView`, the iOS
 * drawer's Recordings tab): search, play and pause, rename, Move to Trash with Undo, and Open Song.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LibraryRecordingsSheet(
    projects: List<SongProject>,
    service: VoiceMemoService,
    onOpenSong: (SongProject) -> Unit,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val animationsEnabled = LocalAnimationsEnabled.current
    var revision by remember { mutableIntStateOf(0) }
    var search by rememberSaveable { mutableStateOf("") }
    var listFailed by remember { mutableStateOf(false) }
    // Saves, imports, renames, Trash moves and deletions anywhere: the list follows.
    LaunchedEffect(service) { launch { service.deletionChanges.collect { revision++ } }; service.memoChanges.collect { revision++ } }
    DisposableEffect(service) { onDispose { service.stopPlayback() } }
    val bySong by produceState<Map<String, List<VoiceMemo>>?>(null, revision, service.isRecording) {
        // Fails closed: if what is deleted cannot be read, nothing is listed (A28/A31).
        value = try {
            service.memosBySong().also { listFailed = false }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            listFailed = true
            emptyMap()
        }
    }
    val folders = remember(bySong, projects) { bySong?.let { LibraryRecordings.folders(it, projects) } }
    val shown = remember(folders, search) { folders?.let { LibraryRecordings.filter(it, search) } }

    fun close(then: () -> Unit = {}) {
        scope.launch {
            try {
                sheetState.hide()
            } finally {
                onDismiss()
                then()
            }
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        sheetMaxWidth = DesignTokens.Drawer.expandedWidth,
        shape = RoundedCornerShape(topStart = DesignTokens.Radius.sheet, topEnd = DesignTokens.Radius.sheet),
        containerColor = MaterialTheme.colorScheme.background,
        modifier = Modifier.testTag("libraryRecordingsSheet")
    ) {
        Column(Modifier.fillMaxWidth().fillMaxHeight(0.9f).appWritingSurface().padding(DesignTokens.Spacing.lg)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "Recordings",
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f).semantics { heading() }
                )
                TextButton(onClick = { close() }, modifier = Modifier.testTag("libraryRecordingsDone")) { Text("Done") }
            }
            Spacer(Modifier.height(DesignTokens.Spacing.sm))
            RecordingsSearchField(search) { search = it }
            LazyColumn(
                Modifier.weight(1f).fillMaxWidth().padding(top = DesignTokens.Spacing.sm),
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
            ) {
                when {
                    shown == null -> item { CircularProgressIndicator() }
                    listFailed -> item { Text("Recordings could not be read. Close and reopen this sheet to try again.") }
                    folders.isNullOrEmpty() -> item {
                        EmptyDrawerState(
                            icon = { Icon(Icons.Default.GraphicEq, contentDescription = null) },
                            text = "No recordings yet.",
                            caption = "Tap the mic in the editor to record a voice memo."
                        )
                    }
                    shown.isEmpty() -> item {
                        EmptyDrawerState(icon = { Icon(Icons.Default.Search, contentDescription = null) }, text = "No recordings match your search.")
                    }
                }
                shown.orEmpty().forEach { folder ->
                    item(key = "song:${folder.projectId}") {
                        LibraryRecordingsFolderHeader(
                            folder = folder,
                            onOpenSong = projects.firstOrNull { it.id == folder.projectId }
                                ?.takeUnless { folder.songDeleted }
                                ?.let { project -> { close { onOpenSong(project) } } }
                        )
                    }
                    items(folder.memos, key = { it.file.absolutePath }) { memo ->
                        RecordingMemoRow(
                            memo = memo, service = service, isSelecting = false, isSelected = false,
                            snackbarHostState = snackbar, actionScope = scope,
                            modifier = Modifier.writerRowMotion(this, animationsEnabled && search.isBlank()),
                            onSelectionChanged = {},
                            onMemoListChanged = { revision++ },
                            onTrashRequest = { target -> scope.launch { trashRecordingWithUndo(service, target, snackbar) { revision++ } } }
                        )
                    }
                }
            }
            SnackbarHost(snackbar)
        }
    }
}

@Composable
private fun LibraryRecordingsFolderHeader(folder: LibraryRecordings.Folder, onOpenSong: (() -> Unit)?) {
    val colorScheme = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget).padding(top = DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
    ) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }) {
            Text(
                folder.title,
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.SemiBold,
                color = if (folder.songDeleted) colorScheme.onSurfaceVariant else colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                "${folder.memos.size} ${if (folder.memos.size == 1) "recording" else "recordings"}",
                style = MaterialTheme.typography.bodySmall,
                color = colorScheme.onSurfaceVariant
            )
        }
        if (onOpenSong != null) {
            TextButton(
                onClick = onOpenSong,
                modifier = Modifier
                    .testTag("libraryRecordingsOpenSong")
                    .semantics { onClick(label = "Open ${folder.title}") { onOpenSong(); true } }
            ) { Text("Open Song") }
        }
    }
}
