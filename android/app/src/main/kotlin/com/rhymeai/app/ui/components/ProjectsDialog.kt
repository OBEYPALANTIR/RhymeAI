package com.rhymeai.app.ui.components

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.displayCutoutPadding
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.FileOpen
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.OutlinedIconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.FormatQuote
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.R
import com.rhymeai.app.data.model.OneLiner
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.model.TrashedOneLiner
import com.rhymeai.app.data.model.TrashedSongProject
import com.rhymeai.app.service.VoiceMemo
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.util.LyricsExporter
import com.rhymeai.app.util.SyllableCounter
import com.rhymeai.app.service.TrashedVoiceMemo
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.motion.OffsetMotionState
import com.rhymeai.app.ui.motion.writerRowMotion
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.SurfaceLevel
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.raisedSurface
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val DrawerAnimationMillis: Int get() = DesignTokens.Motion.drawerPresentMillis
private val DrawerDismissMillis: Int get() = DesignTokens.Motion.dismissMillis
private const val MillisPerDay = 24L * 60L * 60L * 1000L

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProjectsDrawer(
    projects: List<SongProject>,
    trashedProjects: List<TrashedSongProject>,
    currentProjectId: String?,
    onLoadProject: (SongProject) -> Unit,
    onNewProject: () -> Unit,
    onDeleteProject: (String, (Boolean) -> Unit) -> Unit,
    onRestoreProject: (String, (Boolean) -> Unit) -> Unit,
    onPermanentlyDeleteProject: (String) -> Unit,
    onPurgeExpiredTrash: () -> Unit,
    onRecordingPurgeIncomplete: () -> Unit,
    onImportProject: (SongProject) -> Unit,
    onDismiss: () -> Unit,
    service: VoiceMemoService? = null,
    oneLiners: List<OneLiner> = emptyList(),
    trashedOneLiners: List<TrashedOneLiner> = emptyList(),
    onOpenOneLiners: (() -> Unit)? = null,
    onRestoreOneLiner: suspend (String) -> Boolean = { false },
    onDeleteOneLinerForever: suspend (String) -> Boolean = { false }
) {
    val colorScheme = MaterialTheme.colorScheme
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var importError by remember { mutableStateOf<String?>(null) }
    var searchQuery by remember { mutableStateOf("") }
    val drawerTransition = remember { MutableTransitionState(false).apply { targetState = true } }
    val animationsEnabled = LocalAnimationsEnabled.current
    var isClosing by remember { mutableStateOf(false) }
    var showTrashBin by remember { mutableStateOf(false) }
    var showLibraryRecordings by remember { mutableStateOf(false) }
    val trashTransition = remember { MutableTransitionState(false) }
    var isTrashBinClosing by remember { mutableStateOf(false) }
    val snackbarHostState = remember { SnackbarHostState() }
    // The empty state fades in only when the list empties under the writer; a drawer that opens empty shows it at once.
    var sawSongs by remember { mutableStateOf(projects.isNotEmpty()) }
    LaunchedEffect(projects.isNotEmpty()) { if (projects.isNotEmpty()) sawSongs = true }

    fun openTrashBin() {
        isTrashBinClosing = false
        showTrashBin = true
        trashTransition.targetState = true
    }

    fun closeTrashBin() {
        if (!showTrashBin || isTrashBinClosing) return
        isTrashBinClosing = true
        trashTransition.targetState = false
    }

    LaunchedEffect(trashTransition.isIdle, trashTransition.currentState, isTrashBinClosing) {
        if (isTrashBinClosing && trashTransition.isIdle && !trashTransition.currentState) {
            showTrashBin = false
            isTrashBinClosing = false
        }
    }

    BackHandler(enabled = showTrashBin) {
        closeTrashBin()
    }

    fun closeDrawer(onSelection: (() -> Unit)? = null) {
        if (isClosing) return
        isClosing = true
        if (onSelection != null) {
            onSelection()
            onDismiss()
        } else {
            drawerTransition.targetState = false
        }
    }

    BackHandler(enabled = !showTrashBin) {
        closeDrawer()
    }

    LaunchedEffect(drawerTransition.isIdle, drawerTransition.currentState, isClosing) {
        if (isClosing && drawerTransition.isIdle && !drawerTransition.currentState) {
            onDismiss()
        }
    }

    val importLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val text = withContext(Dispatchers.IO) {
                    context.contentResolver.openInputStream(uri)?.use(::readProjectText)
                        ?: throw Exception("Cannot read file")
                }
                val project = LyricsExporter.parseJson(text)
                importError = null
                closeDrawer { onImportProject(project) }
            } catch (e: Exception) {
                importError = e.message?.takeIf { it.startsWith("Project files must be") }
                    ?: "Could not import this file. Pick a RhymeAI project JSON."
            }
        }
    }

    val sortedProjects = remember(projects) { projects.sortedByDescending { it.updatedAt } }
    val filteredProjects = remember(sortedProjects, searchQuery) { searchProjects(sortedProjects, searchQuery) }
    val isSearching = searchQuery.isNotBlank()
    val textFieldColors = OutlinedTextFieldDefaults.colors(
        unfocusedBorderColor = if (LocalHighTextContrastEnabled.current) colorScheme.outline else Color.Transparent,
        focusedBorderColor = colorScheme.primary,
        unfocusedContainerColor = colorScheme.surfaceContainerLow,
        focusedContainerColor = colorScheme.surfaceContainerLow,
        cursorColor = colorScheme.primary,
        unfocusedTextColor = colorScheme.onSurface,
        focusedTextColor = colorScheme.onSurface,
        unfocusedPlaceholderColor = colorScheme.onSurfaceVariant,
        focusedPlaceholderColor = colorScheme.onSurfaceVariant,
        unfocusedLeadingIconColor = colorScheme.onSurfaceVariant,
        focusedLeadingIconColor = colorScheme.primary
    )

    // Push-style reveal: while the trash screen slides in from the right, the
    // drawer slides toward the left like a navigation push, so the trash reads
    // as the next screen rather than an overlay.
    val density = LocalDensity.current
    val leadingDirection = if (LocalLayoutDirection.current == LayoutDirection.Ltr) -1 else 1
    val trashRevealProgress by animateFloatAsState(
        targetValue = if (trashTransition.targetState) 1f else 0f,
        animationSpec = if (!animationsEnabled) {
            snap()
        } else if (trashTransition.targetState) {
            tween(DrawerAnimationMillis, easing = DesignTokens.Motion.standardEasing)
        } else {
            tween(DrawerDismissMillis, easing = DesignTokens.Motion.exitEasing)
        },
        label = "trashRevealProgress"
    )

    BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
            val panelWidth = DesignTokens.Drawer.panelWidth(maxWidth)
            val isSidePanel = panelWidth < maxWidth
            val panelEdge = if (isSidePanel && LocalAppAppearance.current.isDark) {
                Modifier.drawBehind {
                    val stroke = DesignTokens.Elevation.hairline.toPx()
                    val x = if (layoutDirection == LayoutDirection.Ltr) size.width - stroke / 2 else stroke / 2
                    drawLine(colorScheme.outlineVariant, Offset(x, 0f), Offset(x, size.height), stroke)
                }
            } else Modifier
            val panelWidthPx = with(density) { panelWidth.toPx() }
            if (isSidePanel) {
                AnimatedVisibility(
                    visibleState = drawerTransition,
                    enter = if (animationsEnabled) fadeIn(tween(DrawerAnimationMillis)) else EnterTransition.None,
                    exit = if (animationsEnabled) fadeOut(tween(DrawerDismissMillis)) else ExitTransition.None
                ) {
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(colorScheme.scrim)
                            .clickable(
                                interactionSource = null,
                                indication = null,
                                onClick = { if (!showTrashBin) closeDrawer() }
                            )
                            .clearAndSetSemantics { }
                    )
                }
            }
            AnimatedVisibility(
                visibleState = drawerTransition,
                enter = if (animationsEnabled) {
                    slideInHorizontally(
                        animationSpec = tween(
                            DrawerAnimationMillis,
                            easing = DesignTokens.Motion.standardEasing
                        ),
                        initialOffsetX = { leadingDirection * it }
                    )
                } else {
                    EnterTransition.None
                },
                exit = if (animationsEnabled) {
                    slideOutHorizontally(
                        animationSpec = tween(
                            DrawerDismissMillis,
                            easing = DesignTokens.Motion.exitEasing
                        ),
                        targetOffsetX = { leadingDirection * it }
                    )
                } else {
                    ExitTransition.None
                }
            ) {
                Surface(
                    modifier = Modifier
                        .graphicsLayer { translationX = leadingDirection * panelWidthPx * 0.3f * trashRevealProgress }
                        .width(panelWidth)
                        .fillMaxHeight()
                        // surfaceDim is surfaceContainerHigh under Ink and Paper; under Graphite it is the
                        // darkest tone, so the song slabs still sit above the panel instead of in wells.
                        .appWritingSurface(baseColor = colorScheme.surfaceDim)
                        .then(panelEdge)
                        .imePadding()
                        .then(if (showTrashBin) Modifier.clearAndSetSemantics { } else Modifier.semantics { paneTitle = "Song Library" })
                        // Empty panel space shields the scrim without advertising a no-op action.
                        .pointerInput(Unit) { detectTapGestures {} },
                    shape = RoundedCornerShape(0.dp),
                    color = Color.Transparent,
                    contentColor = colorScheme.onSurface,
                    tonalElevation = 0.dp
                ) {
                    val listState = rememberLazyListState()
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .displayCutoutPadding()
                            .statusBarsPadding()
                            .navigationBarsPadding()
                            .padding(horizontal = DesignTokens.Rhythm.standard)
                            .padding(top = DesignTokens.Rhythm.related, bottom = DesignTokens.Rhythm.tight)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = "Song Library",
                                style = MaterialTheme.typography.headlineSmall,
                                fontWeight = FontWeight.SemiBold,
                                color = colorScheme.onSurface,
                                modifier = Modifier.weight(1f)
                            )

                            IconButton(
                                onClick = { closeDrawer() },
                                modifier = Modifier.size(DesignTokens.Touch.minTarget)
                            ) {
                                Icon(
                                    Icons.Default.Close,
                                    contentDescription = "Close drawer",
                                    tint = colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }

                        OutlinedTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            singleLine = true,
                            leadingIcon = {
                                Icon(
                                    Icons.Default.Search,
                                    contentDescription = null,
                                    modifier = Modifier.size(18.dp)
                                )
                            },
                            trailingIcon = if (searchQuery.isNotEmpty()) {
                                {
                                    IconButton(onClick = { searchQuery = "" }) {
                                        Icon(
                                            Icons.Default.Close,
                                            contentDescription = "Clear search",
                                            tint = colorScheme.onSurfaceVariant,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                }
                            } else {
                                null
                            },
                            placeholder = {
                                Text(
                                    text = "Search songs",
                                    fontSize = 14.sp
                                )
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = DesignTokens.Spacing.sm),
                            colors = textFieldColors,
                            shape = RoundedCornerShape(DesignTokens.Radius.lg)
                        )

                        Box(
                            Modifier.fillMaxWidth().weight(1f).padding(top = DesignTokens.Rhythm.tight)
                        ) {
                            LazyColumn(
                                state = listState,
                                modifier = Modifier.fillMaxSize(),
                                contentPadding = PaddingValues(top = DesignTokens.Rhythm.related - DesignTokens.Rhythm.tight),
                                verticalArrangement = Arrangement.spacedBy(DesignTokens.Elevation.rowGap)
                            ) {
                                item(key = "createSong") {
                                    Button(
                                        onClick = { closeDrawer(onSelection = onNewProject) },
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(bottom = DesignTokens.Rhythm.tight)
                                            .heightIn(min = DesignTokens.Rhythm.primary),
                                        shape = RoundedCornerShape(DesignTokens.Radius.lg)
                                    ) {
                                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(20.dp))
                                        Spacer(Modifier.width(DesignTokens.Rhythm.tight))
                                        Text("Create New Song", fontWeight = FontWeight.Medium)
                                    }
                                }
                                if (onOpenOneLiners != null) {
                                    item(key = "openOneLiners") {
                                        OneLinersDrawerCard(
                                            oneLiners = oneLiners,
                                            onClick = { closeDrawer(onSelection = onOpenOneLiners) },
                                            modifier = Modifier.padding(bottom = DesignTokens.Rhythm.related)
                                        )
                                    }
                                }
                                if (service != null) {
                                    item(key = "openRecordings") {
                                        RecordingsDrawerCard(
                                            onClick = { showLibraryRecordings = true },
                                            modifier = Modifier.padding(bottom = DesignTokens.Rhythm.related)
                                        )
                                    }
                                }
                                if (projects.isEmpty()) {
                                    item {
                                        EmptyDrawerState(
                                            icon = { Icon(Icons.Default.MusicNote, contentDescription = null) },
                                            text = "No saved songs yet.",
                                            caption = "Create New Song starts a blank page.",
                                            animateIn = sawSongs
                                        )
                                    }
                                } else if (filteredProjects.isEmpty()) {
                                    item {
                                        EmptyDrawerState(
                                            icon = { Icon(Icons.Default.Search, contentDescription = null) },
                                            text = if (isSearching) "No songs match your search." else "No saved songs yet."
                                        )
                                    }
                                } else {
                                    items(filteredProjects, key = { it.id }) { project ->
                                        ProjectDrawerRow(
                                            project = project,
                                            isActive = project.id == currentProjectId,
                                            modifier = Modifier.writerRowMotion(this, animationsEnabled && !isSearching),
                                            onLoadProject = { selected ->
                                                closeDrawer { onLoadProject(selected) }
                                            },
                                            onDeleteProject = { project ->
                                                onDeleteProject(project.id) { committed ->
                                                    if (committed) scope.launch {
                                                        val result = snackbarHostState.showSnackbar(
                                                            message = "\"${project.title.ifEmpty { "Untitled Song" }}\" moved to Trash",
                                                            actionLabel = "Undo",
                                                            duration = SnackbarDuration.Short
                                                        )
                                                        if (result == SnackbarResult.ActionPerformed) {
                                                            onRestoreProject(project.id) {}
                                                        }
                                                    }
                                                }
                                            }
                                        )
                                    }
                                }
                            }

                            val dividerAlpha by animateFloatAsState(
                                targetValue = if (listState.canScrollBackward) 0.4f else 0f,
                                animationSpec = if (animationsEnabled) {
                                    tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing)
                                } else snap(),
                                label = "songListDivider"
                            )
                            HorizontalDivider(
                                modifier = Modifier.align(Alignment.TopCenter).graphicsLayer { alpha = dividerAlpha },
                                thickness = DesignTokens.Elevation.hairline,
                                color = colorScheme.outlineVariant
                            )
                        }

                        importError?.let {
                            Text(
                                it,
                                color = colorScheme.error,
                                fontSize = 12.sp,
                                modifier = Modifier.padding(top = DesignTokens.Spacing.sm)
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            TextButton(
                                onClick = {
                                    importError = null
                                    importLauncher.launch(arrayOf("application/json", "*/*"))
                                },
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = DesignTokens.Touch.minTarget),
                            ) {
                                Icon(Icons.Default.FileOpen, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(DesignTokens.Spacing.sm))
                                Text("Import Files", fontWeight = FontWeight.Medium)
                            }

                            IconButton(
                                onClick = {
                                    onPurgeExpiredTrash()
                                    openTrashBin()
                                },
                                modifier = Modifier
                                    .size(DesignTokens.Touch.minTarget)
                                    .semantics { contentDescription = "Open Trash Bin" },
                            ) {
                                Icon(
                                    Icons.Default.Delete,
                                    contentDescription = null,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                    }
                }
            }

            // No showTrashBin gate here: composing AnimatedVisibility in the
            // same frame its target flips true skips the enter transition
            // entirely (the page used to just appear). Kept in composition,
            // the slide-in runs; content is only materialized while visible.
            AnimatedVisibility(
                visibleState = trashTransition,
                enter = slideInHorizontally(
                    animationSpec = tween(if (animationsEnabled) DrawerAnimationMillis else 0, easing = DesignTokens.Motion.standardEasing),
                    initialOffsetX = { -leadingDirection * it }
                ),
                exit = slideOutHorizontally(
                    animationSpec = tween(if (animationsEnabled) DrawerDismissMillis else 0, easing = DesignTokens.Motion.exitEasing),
                    targetOffsetX = { -leadingDirection * it }
                )
            ) {
                TrashBinPage(
                    trashedProjects = trashedProjects,
                    onRestoreProject = onRestoreProject,
                    onOpenProject = { project -> closeDrawer { onLoadProject(project) } },
                    onPermanentlyDeleteProject = onPermanentlyDeleteProject,
                    onRecordingPurgeIncomplete = onRecordingPurgeIncomplete,
                    onDismiss = ::closeTrashBin,
                    service = service,
                    projects = projects,
                    snackbarHostState = snackbarHostState,
                    trashedOneLiners = trashedOneLiners,
                    onRestoreOneLiner = onRestoreOneLiner,
                    onDeleteOneLinerForever = onDeleteOneLinerForever
                )
            }

            if (showLibraryRecordings && service != null) {
                LibraryRecordingsSheet(
                    projects = projects,
                    service = service,
                    onOpenSong = { project -> closeDrawer { onLoadProject(project) } },
                    onDismiss = { showLibraryRecordings = false }
                )
            }

            SnackbarHost(
                hostState = snackbarHostState,
                modifier = Modifier
                    .align(if (isSidePanel && !showTrashBin) Alignment.BottomStart else Alignment.BottomCenter)
                    .width(if (showTrashBin) maxWidth else panelWidth)
                    .imePadding()
                    .navigationBarsPadding()
                    .padding(
                        start = DesignTokens.Rhythm.standard,
                        end = DesignTokens.Rhythm.standard,
                        bottom = DesignTokens.Touch.minTarget + DesignTokens.Rhythm.related
                    )
            )
    }

}

@Composable
fun ProjectsDialog(
    projects: List<SongProject>,
    trashedProjects: List<TrashedSongProject> = emptyList(),
    currentProjectId: String?,
    onLoadProject: (SongProject) -> Unit,
    onNewProject: () -> Unit,
    onDeleteProject: (String, (Boolean) -> Unit) -> Unit,
    onRestoreProject: (String, (Boolean) -> Unit) -> Unit,
    onPermanentlyDeleteProject: (String) -> Unit,
    onPurgeExpiredTrash: () -> Unit,
    onRecordingPurgeIncomplete: () -> Unit,
    onImportProject: (SongProject) -> Unit,
    onDismiss: () -> Unit
) {
    ProjectsDrawer(
        projects = projects,
        trashedProjects = trashedProjects,
        currentProjectId = currentProjectId,
        onLoadProject = onLoadProject,
        onNewProject = onNewProject,
        onDeleteProject = onDeleteProject,
        onRestoreProject = onRestoreProject,
        onPermanentlyDeleteProject = onPermanentlyDeleteProject,
        onPurgeExpiredTrash = onPurgeExpiredTrash,
        onImportProject = onImportProject,
        onRecordingPurgeIncomplete = onRecordingPurgeIncomplete,
        onDismiss = onDismiss
    )
}

@Composable
private fun SwipeToRevealDelete(
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val colorScheme = MaterialTheme.colorScheme
    val rowShape = RoundedCornerShape(DesignTokens.Radius.lg)
    val density = LocalDensity.current
    val revealWidth = 64.dp
    val revealPx = with(density) { revealWidth.toPx() }
    val revealPxInt = revealPx.roundToInt()
    val scope = rememberCoroutineScope()
    val offsetX = remember(scope) { OffsetMotionState(scope) }
    val animationsEnabled = LocalAnimationsEnabled.current

    fun settleOffset(target: Float) {
        offsetX.animateTo(target, DesignTokens.Motion.settleSpring(visibilityThreshold = 0.5f), animationsEnabled)
    }
    // Only compose the red reveal layer when the rendered row offset is visibly open.
    // At rest the stationary container and moving foreground both paint the row surface,
    // so anti-aliased rounded edges cannot blend with red and leave a halo.
    val displayOffsetPx by remember(revealPxInt) {
        derivedStateOf { offsetX.value.roundToInt().coerceIn(-revealPxInt, 0) }
    }
    val revealVisible by remember { derivedStateOf { displayOffsetPx < 0 } }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(rowShape)
            .background(colorScheme.surfaceContainerLow)
    ) {
        if (revealVisible) {
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .background(colorScheme.errorContainer),
                contentAlignment = Alignment.CenterEnd
            ) {
                IconButton(
                    onClick = {
                        settleOffset(0f)
                        onDelete()
                    },
                    modifier = Modifier.width(revealWidth)
                ) {
                    Icon(
                        Icons.Default.Delete,
                        contentDescription = "Delete recording",
                        tint = colorScheme.onErrorContainer,
                        modifier = Modifier.size(20.dp)
                    )
                }
            }
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .offset { IntOffset(displayOffsetPx, 0) }
                .background(colorScheme.surfaceContainerLow)
                .pointerInput(revealPx, animationsEnabled) {
                    detectHorizontalDragGestures(
                        onDragStart = { offsetX.snapTo(offsetX.value) },
                        onHorizontalDrag = { change, dragAmount ->
                            change.consume()
                            offsetX.snapTo((offsetX.value + dragAmount).coerceIn(-revealPx, 0f))
                        },
                        onDragEnd = {
                            val target = if (offsetX.value < -revealPx / 2f) -revealPx else 0f
                            settleOffset(target)
                        },
                        onDragCancel = {
                            val target = if (offsetX.value < -revealPx / 2f) -revealPx else 0f
                            settleOffset(target)
                        }
                    )
                }
        ) {
            content()
        }
    }
}

@Composable
internal fun RecordingMemoRow(
    memo: VoiceMemo,
    service: VoiceMemoService,
    isSelecting: Boolean,
    isSelected: Boolean,
    snackbarHostState: SnackbarHostState,
    /** Outlives this row: the list can drop the row (keyboard resize, scroll) while a rename runs. */
    actionScope: kotlinx.coroutines.CoroutineScope,
    onSelectionChanged: (Boolean) -> Unit,
    onTrashRequest: (VoiceMemo) -> Unit,
    onMemoListChanged: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val renameFailedMessage = stringResource(R.string.voice_memo_rename_failed)
    val isPlaying = service.playingFile == memo.file
    // Playing or paused part way: the row shows where it is.
    val showsPosition = isPlaying || service.pausedFile == memo.file
    var pendingRename by remember { mutableStateOf(false) }
    var renameText by remember(memo.file.absolutePath) {
        mutableStateOf(VoiceMemoService.displayLabel(memo.displayName))
    }

    if (pendingRename) {
        AlertDialog(
            onDismissRequest = { pendingRename = false },
            title = { Text("Rename recording") },
            text = {
                OutlinedTextField(
                    value = renameText,
                    onValueChange = { renameText = it },
                    label = { Text("Name") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    actionScope.launch {
                        val renamed = service.renameMemo(memo, renameText)
                        // UI state and the snackbar on the main thread, whatever thread the rename resumed on.
                        withContext(Dispatchers.Main) {
                            pendingRename = false
                            if (renamed != null) {
                                onMemoListChanged()
                            } else {
                                snackbarHostState.showSnackbar(renameFailedMessage)
                            }
                        }
                    }
                }, modifier = Modifier.testTag("renameRecordingConfirm")) { Text("OK") }
            },
            dismissButton = {
                TextButton(onClick = { pendingRename = false }) { Text("Cancel") }
            }
        )
    }

    SwipeToRevealDelete(onDelete = { onTrashRequest(memo) }, modifier = modifier) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .then(if (isSelecting) Modifier.clickable { onSelectionChanged(!isSelected) } else Modifier),
            color = colorScheme.surfaceContainerLow,
            contentColor = colorScheme.onSurface
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (isSelecting) {
                    Checkbox(
                        checked = isSelected,
                        onCheckedChange = onSelectionChanged
                    )
                }
                IconButton(
                    onClick = {
                        if (isPlaying) service.pausePlayback() else service.play(memo)
                    },
                    modifier = Modifier.size(DesignTokens.Touch.minTarget)
                ) {
                    Icon(
                        if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                        contentDescription = if (isPlaying) "Pause" else "Play",
                        tint = colorScheme.primary
                    )
                }

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = VoiceMemoService.displayLabel(memo.displayName),
                        fontSize = DesignTokens.Typography.caption,
                        fontWeight = FontWeight.Medium,
                        color = colorScheme.onSurface
                    )
                    Text(
                        text = if (showsPosition) {
                            "${VoiceMemoService.formatDuration(service.playbackPositionMs)} / ${VoiceMemoService.formatDuration(memo.durationMs)}"
                        } else {
                            VoiceMemoService.formatDuration(memo.durationMs)
                        },
                        fontSize = 12.sp,
                        color = colorScheme.onSurfaceVariant
                    )
                    if (showsPosition) {
                        LinearProgressIndicator(
                            progress = {
                                if (memo.durationMs > 0L) (service.playbackPositionMs.toFloat() / memo.durationMs).coerceIn(0f, 1f) else 0f
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = DesignTokens.Spacing.xs)
                                .height(2.dp),
                            color = colorScheme.primary,
                            trackColor = colorScheme.outlineVariant,
                            gapSize = 0.dp,
                            drawStopIndicator = {}
                        )
                    }
                }

                IconButton(
                    onClick = {
                        renameText = VoiceMemoService.displayLabel(memo.displayName)
                        pendingRename = true
                    },
                    modifier = Modifier.size(DesignTokens.Touch.minTarget)
                ) {
                    Icon(
                        Icons.Default.Edit,
                        contentDescription = "Rename recording",
                        tint = colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

/**
 * Glyph in secondary ink, the title, and a caption naming the next action. With [animateIn] the
 * state fades in on the state tier (a list emptied under the writer); otherwise it is simply there.
 */
@Composable
internal fun EmptyDrawerState(
    icon: (@Composable () -> Unit)?,
    text: String,
    caption: String? = null,
    animateIn: Boolean = false
) {
    val colorScheme = MaterialTheme.colorScheme
    val animationsEnabled = LocalAnimationsEnabled.current
    val appearance = remember { MutableTransitionState(!animateIn).apply { targetState = true } }

    AnimatedVisibility(
        visibleState = appearance,
        enter = fadeIn(tween(if (animationsEnabled) DesignTokens.Motion.standardMillis else 0, easing = DesignTokens.Motion.standardEasing)),
        exit = ExitTransition.None
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = DesignTokens.Spacing.golden),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            if (icon != null) {
                Box(
                    modifier = Modifier.size(DesignTokens.Touch.minTarget),
                    contentAlignment = Alignment.Center
                ) {
                    androidx.compose.runtime.CompositionLocalProvider(
                        androidx.compose.material3.LocalContentColor provides colorScheme.onSurfaceVariant
                    ) {
                        icon()
                    }
                }
                Spacer(Modifier.height(DesignTokens.Spacing.md))
            }
            // titleMedium shares bodyLarge's 16sp/24sp metrics; only the weight changes.
            Text(
                text, style = MaterialTheme.typography.titleMedium, color = colorScheme.onSurfaceVariant,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center
            )
            if (caption != null) {
                Spacer(Modifier.height(DesignTokens.Spacing.xs))
                Text(
                    caption, style = MaterialTheme.typography.bodySmall, color = colorScheme.onSurfaceVariant,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center
                )
            }
        }
    }
}

@Composable
private fun ProjectDrawerRow(
    project: SongProject,
    isActive: Boolean,
    onLoadProject: (SongProject) -> Unit,
    onDeleteProject: (SongProject) -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val dateStr = remember(project.updatedAt) {
        SimpleDateFormat("MMM d, yyyy", Locale.getDefault()).format(Date(project.updatedAt))
    }
    val wordCount = remember(project.lyrics) { SyllableCounter.lyricWordCount(project.lyrics) }
    val rowShape = RoundedCornerShape(DesignTokens.Radius.xl)
    val secondaryText = if (isActive) {
        colorScheme.onPrimaryContainer.copy(alpha = DesignTokens.Drawer.selectedRowSecondaryAlpha)
    } else {
        colorScheme.onSurfaceVariant
    }

    Card(
        onClick = { onLoadProject(project) },
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = DesignTokens.Touch.minTarget)
            .raisedSurface(SurfaceLevel.Raised, rowShape, topHighlight = !isActive),
        shape = rowShape,
        colors = CardDefaults.cardColors(
            // The active song keeps its state tint over the slab.
            containerColor = if (isActive) {
                colorScheme.primaryContainer
            } else {
                Color.Transparent
            },
            contentColor = if (isActive) {
                colorScheme.onPrimaryContainer
            } else {
                colorScheme.onSurface
            }
        )
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(DesignTokens.Spacing.md),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    project.title.ifEmpty { "Untitled Song" },
                    fontWeight = FontWeight.Medium,
                    color = if (isActive) colorScheme.onPrimaryContainer else colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                com.rhymeai.app.util.SectionMap.lyricContent(project.lyrics).lineSequence().firstOrNull { it.isNotBlank() }?.let { preview ->
                    Text(preview.trim(), style = MaterialTheme.typography.bodyMedium, color = secondaryText, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
                Text(
                    "$dateStr \u2022 $wordCount words",
                    fontSize = DesignTokens.Typography.caption,
                    color = secondaryText
                )
            }
            IconButton(
                onClick = { onDeleteProject(project) },
                modifier = Modifier.size(DesignTokens.Touch.minTarget)
            ) {
                Icon(
                    Icons.Default.Delete,
                    contentDescription = "Delete ${project.title.ifEmpty { "Untitled Song" }}",
                    tint = colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

@Composable
private fun TrashBinPage(
    trashedProjects: List<TrashedSongProject>,
    onRestoreProject: (String, (Boolean) -> Unit) -> Unit,
    onOpenProject: (SongProject) -> Unit,
    onPermanentlyDeleteProject: (String) -> Unit,
    onRecordingPurgeIncomplete: () -> Unit,
    onDismiss: () -> Unit,
    service: VoiceMemoService?,
    projects: List<SongProject>,
    snackbarHostState: SnackbarHostState,
    trashedOneLiners: List<TrashedOneLiner>,
    onRestoreOneLiner: suspend (String) -> Boolean,
    onDeleteOneLinerForever: suspend (String) -> Boolean
) {
    val colorScheme = MaterialTheme.colorScheme
    val scope = rememberCoroutineScope()
    val animationsEnabled = LocalAnimationsEnabled.current
    // Empty states fade in only when a list empties under the writer (see EmptyDrawerState).
    var sawTrashedSongs by remember { mutableStateOf(trashedProjects.isNotEmpty()) }
    LaunchedEffect(trashedProjects.isNotEmpty()) { if (trashedProjects.isNotEmpty()) sawTrashedSongs = true }
    var sawTrashedMemos by remember { mutableStateOf(false) }
    // 0 = Projects, 1 = Recordings, 2 = One Liners
    var selectedTrashTab by remember { mutableStateOf(0) }
    val isProjectsTab = selectedTrashTab == 0
    val isOneLinersTab = selectedTrashTab == 2
    val trashedLineIds = remember(trashedOneLiners) { trashedOneLiners.map { it.line.id } }
    var selectedLineIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    LaunchedEffect(trashedLineIds) { selectedLineIds = selectedLineIds.intersect(trashedLineIds.toSet()) }
    var sawTrashedLines by remember { mutableStateOf(trashedOneLiners.isNotEmpty()) }
    LaunchedEffect(trashedOneLiners.isNotEmpty()) { if (trashedOneLiners.isNotEmpty()) sawTrashedLines = true }

    val sortedTrashedProjects = remember(trashedProjects) {
        trashedProjects.sortedByDescending { it.deletedAt }
    }
    val trashIds = remember(sortedTrashedProjects) {
        sortedTrashedProjects.map { it.project.id }
    }
    val trashIdSet = remember(trashIds) { trashIds.toSet() }
    var selectedIds by remember { mutableStateOf<Set<String>>(emptySet()) }
    var confirmPermanentDelete by remember { mutableStateOf(false) }
    var trashActionError by remember { mutableStateOf<String?>(null) }
    trashActionError?.let { message ->
        AlertDialog(
            onDismissRequest = { trashActionError = null },
            text = { Text(message) },
            confirmButton = { TextButton(onClick = { trashActionError = null }) { Text("OK") } }
        )
    }

    // Trashed recordings are scanned from disk; bump the version to re-scan
    // after any restore/delete mutation.
    var trashedMemoVersion by remember { mutableIntStateOf(0) }
    var trashedMemosFailed by remember { mutableStateOf(false) }
    val trashedMemos: List<TrashedVoiceMemo>? by produceState<List<TrashedVoiceMemo>?>(
        initialValue = null,
        service,
        trashedMemoVersion
    ) {
        val complete = try {
            service?.purgeExpiredTrashedMemos() ?: true
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            false
        }
        if (!complete) onRecordingPurgeIncomplete()
        // Fails closed: if what is deleted cannot be read, no trashed recording is listed (A28/A31).
        value = try {
            (service?.trashedMemos() ?: emptyList()).also { trashedMemosFailed = false }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            trashedMemosFailed = true
            emptyList()
        }
    }
    if (service != null) LaunchedEffect(service) { service.deletionChanges.collect { trashedMemoVersion++ } }
    LaunchedEffect(trashedMemos.orEmpty().isNotEmpty()) { if (trashedMemos.orEmpty().isNotEmpty()) sawTrashedMemos = true }
    // T5.12: Trash files this version cannot identify are listed by name and size, never hidden.
    val unreadableTrash by produceState(emptyList<java.io.File>(), service, trashedMemoVersion) {
        value = runCatching { service?.unreadableTrashFiles().orEmpty() }.getOrDefault(emptyList())
    }
    val memoPaths = remember(trashedMemos) {
        trashedMemos.orEmpty().map { it.file.absolutePath }
    }
    val memoPathSet = remember(memoPaths) { memoPaths.toSet() }
    var selectedMemoPaths by remember { mutableStateOf<Set<String>>(emptySet()) }
    // Song titles for recording subtitles: live projects and trashed projects both
    // count; anything else was permanently deleted.
    val projectTitleById = remember(projects, trashedProjects) {
        buildMap {
            trashedProjects.forEach { put(it.project.id, it.project.title.ifEmpty { "Untitled Song" }) }
            projects.forEach { put(it.id, it.title.ifEmpty { "Untitled Song" }) }
        }
    }

    val selectedCount = when {
        isProjectsTab -> selectedIds.size
        isOneLinersTab -> selectedLineIds.size
        else -> selectedMemoPaths.size
    }
    val hasSelection = selectedCount > 0
    val allSelected = if (isProjectsTab) {
        sortedTrashedProjects.isNotEmpty() && selectedIds.containsAll(trashIds)
    } else if (isOneLinersTab) {
        trashedLineIds.isNotEmpty() && selectedLineIds.containsAll(trashedLineIds)
    } else {
        memoPaths.isNotEmpty() && selectedMemoPaths.containsAll(memoPaths)
    }
    // The bar sits on the navigation bar: its surface takes the inset once, with no floor below it.
    val navigationBarInset = navigationBarBottomPadding(extra = 0.dp)
    val bottomActionBarHeight = DesignTokens.Touch.minTarget + DesignTokens.Spacing.md + DesignTokens.Spacing.md
    val contentBottomPadding = navigationBarInset + bottomActionBarHeight + DesignTokens.Spacing.xl

    LaunchedEffect(trashIdSet) {
        selectedIds = selectedIds.intersect(trashIdSet)
    }
    LaunchedEffect(memoPathSet) {
        selectedMemoPaths = selectedMemoPaths.intersect(memoPathSet)
    }

    fun toggleSelection(id: String) {
        selectedIds = if (id in selectedIds) selectedIds - id else selectedIds + id
    }

    fun toggleMemoSelection(path: String) {
        selectedMemoPaths = if (path in selectedMemoPaths) selectedMemoPaths - path else selectedMemoPaths + path
    }

    fun restoreSelected() {
        if (isOneLinersTab) {
            val ids = selectedLineIds.toList()
            selectedLineIds = emptySet()
            scope.launch {
                val failed = ids.count { id -> runCatching { onRestoreOneLiner(id) }.getOrDefault(false).not() }
                if (failed > 0) trashActionError = "$failed line(s) could not be restored and are still in Trash. Try again."
                else if (ids.size == 1) snackbarHostState.showSnackbar("Line restored", duration = SnackbarDuration.Short)
                else snackbarHostState.showSnackbar("${ids.size} lines restored", duration = SnackbarDuration.Short)
            }
            return
        }
        if (isProjectsTab) {
            val requested = sortedTrashedProjects.filter { it.project.id in selectedIds }.map { it.project }
            // The confirmation names only the songs whose restore committed.
            val outcomes = requested.map { project ->
                CompletableDeferred<Boolean>().also { done -> onRestoreProject(project.id) { done.complete(it) } }
            }
            selectedIds = emptySet()
            scope.launch {
                val restored = requested.filterIndexed { index, _ -> outcomes[index].await() }
                val single = restored.singleOrNull()
                if (single != null) {
                    val result = snackbarHostState.showSnackbar(
                        message = "Restored “${single.title.ifEmpty { "Untitled Song" }}”",
                        actionLabel = "Open",
                        duration = SnackbarDuration.Short
                    )
                    if (result == SnackbarResult.ActionPerformed) onOpenProject(single)
                } else if (restored.size > 1) {
                    snackbarHostState.showSnackbar("${restored.size} songs restored", duration = SnackbarDuration.Short)
                }
            }
        } else {
            val memosToRestore = trashedMemos.orEmpty().filter { it.file.absolutePath in selectedMemoPaths }
            scope.launch {
                val failed = memosToRestore.count { service?.restoreTrashedMemo(it) != true }
                selectedMemoPaths = emptySet()
                trashedMemoVersion++
                if (failed > 0) trashActionError =
                    "$failed recording(s) could not be restored and are still in Trash. Check free storage, then try again."

            }
        }
    }

    fun deleteSelectedForever() {
        if (isOneLinersTab) {
            val ids = selectedLineIds.toList()
            selectedLineIds = emptySet()
            scope.launch {
                val failed = ids.count { id -> runCatching { onDeleteOneLinerForever(id) }.getOrDefault(false).not() }
                if (failed > 0) trashActionError = "$failed line(s) could not be deleted and are still in Trash. Try again."
            }
            return
        }
        if (isProjectsTab) {
            val idsToDelete = selectedIds.toList()
            idsToDelete.forEach(onPermanentlyDeleteProject)
            selectedIds = emptySet()
        } else {
            val memosToDelete = trashedMemos.orEmpty().filter { it.file.absolutePath in selectedMemoPaths }
            scope.launch {
                val failed = memosToDelete.count { service?.permanentlyDeleteTrashedMemo(it) != true }
                selectedMemoPaths = emptySet()
                trashedMemoVersion++
                if (failed > 0) trashActionError =
                    "$failed recording(s) could not be deleted and are still in Trash. Try again."

            }
        }
    }

    Surface(
        modifier = Modifier
            .fillMaxSize()
            .appWritingSurface(),
        color = Color.Transparent,
        contentColor = colorScheme.onSurface
    ) {
        Box(modifier = Modifier.fillMaxSize()) {
            // On a tablet the Trash is a centred column, as on iPadOS.
            val trashMaxWidth = trashColumnMaxWidth(LocalConfiguration.current.screenWidthDp.dp)
            Column(
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxHeight()
                    .then(if (trashMaxWidth != null) Modifier.widthIn(max = trashMaxWidth) else Modifier)
                    .fillMaxWidth()
                    .statusBarsPadding()
            ) {
                TrashTopBar(onDismiss = onDismiss)

                SlidingSegmentedControl(
                    labels = listOf("Projects", "Recordings", "One Liners"),
                    selectedIndex = selectedTrashTab,
                    onSelect = { selectedTrashTab = it },
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(
                            start = DesignTokens.Spacing.lg,
                            end = DesignTokens.Spacing.lg,
                            bottom = DesignTokens.Spacing.sm
                        )
                )

                if (isProjectsTab) {
                    // One list whether or not it is empty, so the last restored row still leaves on
                    // the dismiss tier while the empty state fades in where it always sat.
                    val noSongs = sortedTrashedProjects.isEmpty()
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        contentPadding = if (noSongs) PaddingValues(0.dp) else PaddingValues(
                            start = DesignTokens.Spacing.lg,
                            top = DesignTokens.Spacing.md,
                            end = DesignTokens.Spacing.lg,
                            bottom = contentBottomPadding
                        )
                    ) {
                        if (noSongs) {
                            item(key = "empty") {
                                EmptyDrawerState(
                                    icon = { Icon(Icons.Default.Delete, contentDescription = null) },
                                    text = "No songs in Trash.",
                                    caption = "Deleted songs stay here for 30 days.",
                                    animateIn = sawTrashedSongs
                                )
                            }
                        } else {
                            item {
                                TrashSelectionHeaderRow(
                                    selected = allSelected,
                                    onToggle = {
                                        selectedIds = if (allSelected) emptySet() else trashIds.toSet()
                                    }
                                )
                            }

                            item {
                                Text(
                                    "Deleted songs stay here for 30 days.",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = colorScheme.onSurface,
                                    modifier = Modifier.padding(
                                        top = DesignTokens.Spacing.xl,
                                        bottom = DesignTokens.Spacing.sm
                                    )
                                )
                            }

                            items(sortedTrashedProjects, key = { it.project.id }) { trashedProject ->
                                Box(Modifier.writerRowMotion(this, animationsEnabled)) {
                                    TrashProjectSelectableRow(
                                        trashedProject = trashedProject,
                                        selected = trashedProject.project.id in selectedIds,
                                        onToggle = { toggleSelection(trashedProject.project.id) }
                                    )
                                }
                            }
                        }
                    }
                } else if (isOneLinersTab) {
                    val noLines = trashedOneLiners.isEmpty()
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        contentPadding = if (noLines) PaddingValues(0.dp) else PaddingValues(
                            start = DesignTokens.Spacing.lg,
                            top = DesignTokens.Spacing.md,
                            end = DesignTokens.Spacing.lg,
                            bottom = contentBottomPadding
                        )
                    ) {
                        if (noLines) {
                            item(key = "empty") {
                                EmptyDrawerState(
                                    icon = { Icon(Icons.Default.FormatQuote, contentDescription = null) },
                                    text = "No one liners in the Trash Bin.",
                                    caption = "Deleted lines stay here for 30 days.",
                                    animateIn = sawTrashedLines
                                )
                            }
                        } else {
                            item {
                                TrashSelectionHeaderRow(
                                    selected = allSelected,
                                    onToggle = {
                                        selectedLineIds = if (allSelected) emptySet() else trashedLineIds.toSet()
                                    }
                                )
                            }
                            item {
                                Text(
                                    "Deleted lines stay here for 30 days.",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = colorScheme.onSurface,
                                    modifier = Modifier.padding(
                                        top = DesignTokens.Spacing.xl,
                                        bottom = DesignTokens.Spacing.sm
                                    )
                                )
                            }
                            items(trashedOneLiners, key = { it.line.id }) { trashed ->
                                Box(Modifier.writerRowMotion(this, animationsEnabled)) {
                                    TrashOneLinerSelectableRow(
                                        trashed = trashed,
                                        selected = trashed.line.id in selectedLineIds,
                                        onToggle = {
                                            val id = trashed.line.id
                                            selectedLineIds = if (id in selectedLineIds) selectedLineIds - id else selectedLineIds + id
                                        }
                                    )
                                }
                            }
                        }
                    }
                } else {
                    if (unreadableTrash.isNotEmpty()) {
                        Column(
                            Modifier
                                .fillMaxWidth()
                                .padding(horizontal = DesignTokens.Spacing.lg, vertical = DesignTokens.Spacing.sm)
                                .testTag("unreadableTrashFiles")
                        ) {
                            Text(
                                if (unreadableTrash.size == 1) "1 file here has a name this version cannot read. It was kept:"
                                else "${unreadableTrash.size} files here have names this version cannot read. They were kept:",
                                style = MaterialTheme.typography.bodyMedium,
                                color = colorScheme.onSurface
                            )
                            unreadableTrash.forEach { file ->
                                Text(
                                    "${file.name} · ${android.text.format.Formatter.formatShortFileSize(LocalContext.current, file.length())}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    }
                    when {
                        trashedMemos == null -> {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f),
                                contentAlignment = Alignment.Center
                            ) {
                                CircularProgressIndicator()
                            }
                        }
                        else -> {
                            val noMemos = trashedMemos.orEmpty().isEmpty()
                            LazyColumn(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f),
                                contentPadding = if (noMemos) PaddingValues(0.dp) else PaddingValues(
                                    start = DesignTokens.Spacing.lg,
                                    top = DesignTokens.Spacing.md,
                                    end = DesignTokens.Spacing.lg,
                                    bottom = contentBottomPadding
                                )
                            ) {
                                if (noMemos) {
                                    item(key = "empty") {
                                        EmptyDrawerState(
                                            icon = { Icon(Icons.Default.Mic, contentDescription = null) },
                                            text = if (trashedMemosFailed) {
                                                "Trashed recordings could not be read. Close and reopen the Trash Bin to try again."
                                            } else {
                                                "No recordings in the Trash Bin."
                                            },
                                            caption = if (trashedMemosFailed) null else "Deleted recordings stay here for 30 days.",
                                            animateIn = sawTrashedMemos
                                        )
                                    }
                                } else {
                                item {
                                    TrashSelectionHeaderRow(
                                        selected = allSelected,
                                        onToggle = {
                                            selectedMemoPaths = if (allSelected) emptySet() else memoPathSet
                                        }
                                    )
                                }

                                item {
                                    Text(
                                        "Deleted recordings stay here for 30 days.",
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = colorScheme.onSurface,
                                        modifier = Modifier.padding(
                                            top = DesignTokens.Spacing.xl,
                                            bottom = DesignTokens.Spacing.sm
                                        )
                                    )
                                }

                                items(trashedMemos.orEmpty(), key = { it.file.absolutePath }) { trashedMemo ->
                                    Box(Modifier.writerRowMotion(this, animationsEnabled)) {
                                        TrashRecordingSelectableRow(
                                            trashedMemo = trashedMemo,
                                            projectTitle = projectTitleById[trashedMemo.projectId] ?: "Deleted song",
                                            selected = trashedMemo.file.absolutePath in selectedMemoPaths,
                                            onToggle = { toggleMemoSelection(trashedMemo.file.absolutePath) }
                                        )
                                    }
                                }
                                }
                            }
                        }
                    }
                }
            }

            Column(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
            ) {
                TrashBottomActionBar(
                    selectedCount = selectedCount,
                    bottomInset = navigationBarInset,
                    onRestoreSelected = ::restoreSelected,
                    onRequestDeleteSelected = { confirmPermanentDelete = true }
                )
            }
        }
    }

    if (confirmPermanentDelete) {
        val itemNoun = when {
            isProjectsTab -> "song"
            isOneLinersTab -> "line"
            else -> "recording"
        }
        AlertDialog(
            onDismissRequest = { confirmPermanentDelete = false },
            title = { Text("Delete forever?") },
            text = {
                Text("$selectedCount selected $itemNoun${if (selectedCount == 1) "" else "s"} will be permanently deleted. This cannot be undone.")
            },
            confirmButton = {
                TextButton(
                    enabled = hasSelection,
                    onClick = {
                        deleteSelectedForever()
                        confirmPermanentDelete = false
                    }
                ) {
                    Text("Delete Forever", color = colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmPermanentDelete = false }) {
                    Text("Cancel")
                }
            },
            containerColor = colorScheme.surfaceContainerHigh
        )
    }
}

@Composable
private fun TrashRecordingSelectableRow(
    trashedMemo: TrashedVoiceMemo,
    projectTitle: String,
    selected: Boolean,
    onToggle: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val displayName = remember(trashedMemo.originalName) {
        VoiceMemoService.displayLabel(trashedMemo.originalName)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 76.dp)
            .toggleable(
                value = selected,
                role = Role.Checkbox,
                onValueChange = { onToggle() }
            )
            .padding(vertical = DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.md)
    ) {
        Box(
            modifier = Modifier
                .size(56.dp)
                .background(colorScheme.surfaceContainerHigh, RoundedCornerShape(DesignTokens.Radius.lg)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                Icons.Default.Mic,
                contentDescription = null,
                tint = colorScheme.onSurfaceVariant,
                modifier = Modifier.size(24.dp)
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
        ) {
            Text(
                displayName,
                fontWeight = FontWeight.Medium,
                fontSize = 17.sp,
                color = colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                "$projectTitle • ${VoiceMemoService.formatDuration(trashedMemo.durationMs)} • ${trashRemainingLabel(trashedMemo.deleteAfter)}",
                fontSize = DesignTokens.Typography.caption,
                color = colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        SelectionCircle(selected = selected)
    }
}

@Composable
private fun TrashTopBar(onDismiss: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 80.dp)
            .padding(horizontal = DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onDismiss) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back to songs drawer")
        }
        Text(
            "Trash",
            fontSize = 26.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.padding(start = DesignTokens.Spacing.sm)
        )
    }
}

@Composable
private fun TrashSelectionHeaderRow(
    selected: Boolean,
    onToggle: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(DesignTokens.Touch.minTarget)
            .toggleable(
                value = selected,
                role = Role.Checkbox,
                onValueChange = { onToggle() }
            ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            "All items",
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            color = colorScheme.onSurface,
            modifier = Modifier.weight(1f)
        )
        SelectionCircle(selected = selected)
    }
}

@Composable
private fun TrashProjectSelectableRow(
    trashedProject: TrashedSongProject,
    selected: Boolean,
    onToggle: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val project = trashedProject.project
    val wordCount = remember(project.lyrics) { SyllableCounter.lyricWordCount(project.lyrics) }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 76.dp)
            .toggleable(
                value = selected,
                role = Role.Checkbox,
                onValueChange = { onToggle() }
            )
            .padding(vertical = DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.md)
    ) {
        Box(
            modifier = Modifier
                .size(56.dp)
                .background(colorScheme.surfaceContainerHigh, RoundedCornerShape(DesignTokens.Radius.lg)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                Icons.Default.MusicNote,
                contentDescription = null,
                tint = colorScheme.onSurfaceVariant,
                modifier = Modifier.size(24.dp)
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
        ) {
            Text(
                project.title.ifEmpty { "Untitled Song" },
                fontWeight = FontWeight.Medium,
                fontSize = 17.sp,
                color = colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                "$wordCount words • ${trashRemainingLabel(trashedProject.deleteAfter)}",
                fontSize = DesignTokens.Typography.caption,
                color = colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        SelectionCircle(selected = selected)
    }
}

@Composable
private fun TrashOneLinerSelectableRow(
    trashed: TrashedOneLiner,
    selected: Boolean,
    onToggle: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .toggleable(value = selected, role = Role.Checkbox, onValueChange = { onToggle() })
            .padding(vertical = DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.md)
    ) {
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)) {
            Text(
                trashed.line.text.ifEmpty { "Voice line" },
                fontSize = 17.sp,
                fontStyle = if (trashed.line.text.isEmpty()) FontStyle.Italic else FontStyle.Normal,
                color = colorScheme.onSurface,
                maxLines = 2
            )
            Text(
                trashRemainingLabel(trashed.deleteAfter),
                fontSize = DesignTokens.Typography.caption,
                color = colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        SelectionCircle(selected = selected)
    }
}

/** The songs drawer's entry to One Liners, under Create New Song. */
@Composable
private fun OneLinersDrawerCard(oneLiners: List<OneLiner>, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val colorScheme = MaterialTheme.colorScheme
    val count = if (oneLiners.size == 1) "1 line" else "${oneLiners.size} lines"
    val subtitle = oneLiners.firstOrNull()?.let { "$count · ${it.text.ifEmpty { "Voice line" }}" }
        ?: "$count · Catch a line before it slips away."
    val shape = RoundedCornerShape(DesignTokens.Radius.lg)
    Surface(
        onClick = onClick,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = DesignTokens.Touch.minTarget)
            .raisedSurface(SurfaceLevel.Raised, shape, topHighlight = true),
        shape = shape,
        color = Color.Transparent
    ) {
        Row(
            modifier = Modifier.padding(DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
        ) {
            Box(
                modifier = Modifier
                    .size(DesignTokens.Touch.minTarget)
                    .background(colorScheme.surface, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Default.FormatQuote, contentDescription = null, tint = colorScheme.onSurfaceVariant)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("One Liners", fontWeight = FontWeight.SemiBold, color = colorScheme.onSurface)
                Text(
                    subtitle,
                    fontSize = DesignTokens.Typography.caption,
                    color = colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = colorScheme.onSurfaceVariant
            )
        }
    }
}

/** Opens every song's recordings in one sheet (the Mac sidebar's Recordings, the iOS drawer's Recordings tab). */
@Composable
private fun RecordingsDrawerCard(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val colorScheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(DesignTokens.Radius.lg)
    Surface(
        onClick = onClick,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = DesignTokens.Touch.minTarget)
            .raisedSurface(SurfaceLevel.Raised, shape, topHighlight = true)
            .testTag("openLibraryRecordings"),
        shape = shape,
        color = Color.Transparent
    ) {
        Row(
            modifier = Modifier.padding(DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
        ) {
            Box(
                modifier = Modifier
                    .size(DesignTokens.Touch.minTarget)
                    .background(colorScheme.surface, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Default.GraphicEq, contentDescription = null, tint = colorScheme.onSurfaceVariant)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("Recordings", fontWeight = FontWeight.SemiBold, color = colorScheme.onSurface)
                Text(
                    "Voice memos from every song",
                    fontSize = DesignTokens.Typography.caption,
                    color = colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = colorScheme.onSurfaceVariant
            )
        }
    }
}

@Composable
private fun SelectionCircle(selected: Boolean) {
    val colorScheme = MaterialTheme.colorScheme
    val fillColor by animateColorAsState(
        targetValue = if (selected) colorScheme.primary else colorScheme.surfaceContainerLow,
        animationSpec = tween(DesignTokens.Motion.feedbackMillis)
    )
    val borderColor by animateColorAsState(
        targetValue = if (selected) colorScheme.primary else colorScheme.outline,
        animationSpec = tween(DesignTokens.Motion.feedbackMillis)
    )
    Box(
        modifier = Modifier.size(DesignTokens.Touch.minTarget),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .size(26.dp)
                .background(
                    color = fillColor,
                    shape = CircleShape
                )
                .border(
                    width = 2.dp,
                    color = borderColor,
                    shape = CircleShape
                ),
            contentAlignment = Alignment.Center
        ) {
            AnimatedVisibility(
                visible = selected,
                enter = fadeIn(animationSpec = tween(DesignTokens.Motion.feedbackMillis)),
                exit = fadeOut(animationSpec = tween(DesignTokens.Motion.feedbackMillis))
            ) {
                Icon(
                    Icons.Default.Check,
                    contentDescription = null,
                    tint = colorScheme.onPrimary,
                    modifier = Modifier.size(16.dp)
                )
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TrashBottomActionBar(
    selectedCount: Int,
    bottomInset: Dp,
    onRestoreSelected: () -> Unit,
    onRequestDeleteSelected: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val hasSelection = selectedCount > 0
    val stacked = LocalDensity.current.fontScale >= 1.5f

    Surface(
        modifier = modifier.fillMaxWidth(),
        color = colorScheme.surfaceContainer,
        tonalElevation = 3.dp
    ) {
        FlowRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(
                    start = DesignTokens.Spacing.lg,
                    top = DesignTokens.Spacing.md,
                    end = DesignTokens.Spacing.lg,
                    bottom = DesignTokens.Spacing.md + bottomInset
                ),
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
            maxItemsInEachRow = if (stacked) 1 else 2
        ) {
            val buttonModifier = if (stacked) {
                Modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget)
            } else {
                Modifier.weight(1f).heightIn(min = DesignTokens.Touch.minTarget)
            }

            Button(
                enabled = hasSelection,
                onClick = onRestoreSelected,
                modifier = buttonModifier,
                shape = RoundedCornerShape(DesignTokens.Radius.pill)
            ) {
                Icon(Icons.Default.Restore, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(DesignTokens.Spacing.sm))
                Text("Restore")
            }

            OutlinedButton(
                enabled = hasSelection,
                onClick = onRequestDeleteSelected,
                modifier = buttonModifier,
                shape = RoundedCornerShape(DesignTokens.Radius.pill),
                border = BorderStroke(
                    1.dp,
                    if (hasSelection) colorScheme.outline else colorScheme.outlineVariant
                ),
                colors = ButtonDefaults.outlinedButtonColors(
                    containerColor = colorScheme.surface,
                    contentColor = colorScheme.error,
                    disabledContainerColor = colorScheme.surface,
                    disabledContentColor = colorScheme.onSurface.copy(alpha = 0.38f)
                )
            ) {
                Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(DesignTokens.Spacing.sm))
                Text("Delete Forever")
            }
        }
    }
}

private fun trashRemainingLabel(deleteAfter: Long): String {
    val remainingMillis = (deleteAfter - System.currentTimeMillis()).coerceAtLeast(0L)
    val remainingDays = ((remainingMillis + MillisPerDay - 1L) / MillisPerDay).coerceAtLeast(0L)
    return when (remainingDays) {
        0L -> "Deletes today"
        1L -> "Deletes in 1 day"
        else -> "Deletes in $remainingDays days"
    }
}

private fun searchProjects(projects: List<SongProject>, query: String): List<SongProject> {
    val normalizedQuery = query.trim()
    if (normalizedQuery.isEmpty()) return projects

    return projects.filter { project ->
        val title = project.title.ifEmpty { "Untitled Song" }
        title.contains(normalizedQuery, ignoreCase = true) ||
            project.lyrics.contains(normalizedQuery, ignoreCase = true) ||
            project.theme.contains(normalizedQuery, ignoreCase = true)
    }
}

/** The Trash's column width on a tablet (>= 760dp wide): at most 740dp, centred; null on a phone. */
internal fun trashColumnMaxWidth(windowWidth: androidx.compose.ui.unit.Dp): androidx.compose.ui.unit.Dp? =
    if (windowWidth < com.rhymeai.app.ui.screens.TABLET_MIN_WIDTH) null else 740.dp
