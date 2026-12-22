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
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager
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
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Settings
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
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.zIndex
import androidx.compose.foundation.lazy.grid.items as gridItems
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
import androidx.compose.ui.graphics.SolidColor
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.material.icons.filled.FormatQuote
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.R
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.model.NoteSwatch
import com.rhymeai.app.data.model.OneLiner
import com.rhymeai.app.data.model.SongTags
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
    onDismiss: (() -> Unit)? = null,
    service: VoiceMemoService? = null,
    oneLiners: List<OneLiner> = emptyList(),
    trashedOneLiners: List<TrashedOneLiner> = emptyList(),
    onOpenOneLiners: (() -> Unit)? = null,
    onRestoreOneLiner: suspend (String) -> Boolean = { false },
    onDeleteOneLinerForever: suspend (String) -> Boolean = { false },
    onOpenTemplates: (() -> Unit)? = null,
    /** Moves several songs to Trash in one write; reports the ids that moved. Null moves them one by one. */
    onMoveProjectsToTrash: ((List<String>, (List<String>) -> Unit) -> Unit)? = null,
    onRestoreProjects: ((List<String>) -> Unit)? = null,
    onRenameProject: (String, String) -> Unit = { _, _ -> },
    onSetNoteColor: (String, NoteSwatch) -> Unit = { _, _ -> },
    onSetTag: (Set<String>, String, Boolean) -> Unit = { _, _, _ -> },
    dominantHand: DominantHand = DominantHand.RIGHT,
    onOpenSettings: (() -> Unit)? = null,
    recordingBarSpace: Dp = 0.dp
) {
    val colorScheme = MaterialTheme.colorScheme
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var importError by remember { mutableStateOf<String?>(null) }
    val fullScreen = onDismiss == null
    val drawerTransition = remember { MutableTransitionState(fullScreen).apply { targetState = true } }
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

    fun finishLibraryAction(onSelection: (() -> Unit)? = null) {
        if (fullScreen) {
            closeTrashBin()
            onSelection?.invoke()
            return
        }
        if (isClosing) return
        isClosing = true
        if (onSelection != null) {
            onSelection()
            onDismiss?.invoke()
        } else {
            drawerTransition.targetState = false
        }
    }

    BackHandler(enabled = !fullScreen && !showTrashBin) {
        finishLibraryAction()
    }

    LaunchedEffect(drawerTransition.isIdle, drawerTransition.currentState, isClosing) {
        if (isClosing && drawerTransition.isIdle && !drawerTransition.currentState) {
            onDismiss?.invoke()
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
                finishLibraryAction { onImportProject(project) }
            } catch (e: Exception) {
                importError = e.message?.takeIf { it.startsWith("Project files must be") }
                    ?: "Could not import this file. Pick a RhymeAI project JSON."
            }
        }
    }

    // The feather's fan: New Song, Import Song, Template, One Liners, at 0°, 30°, 60° and 90°.
    val featherActions = buildList {
        add(FeatherAction("New Song", FeatherIcons.NewSong) { finishLibraryAction(onSelection = onNewProject) })
        add(FeatherAction("Import Song", FeatherIcons.ImportSong) {
            importError = null
            importLauncher.launch(arrayOf("application/json", "*/*"))
        })
        onOpenTemplates?.let { open -> add(FeatherAction("Template", FeatherIcons.Template) { finishLibraryAction(onSelection = open) }) }
        onOpenOneLiners?.let { open -> add(FeatherAction("One Liners", FeatherIcons.OneLiners) { finishLibraryAction(onSelection = open) }) }
    }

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
            val panelWidth = if (fullScreen) maxWidth else DesignTokens.Drawer.panelWidth(maxWidth)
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
                                onClick = { if (!showTrashBin) finishLibraryAction() }
                            )
                            .clearAndSetSemantics { }
                    )
                }
            }
            AnimatedVisibility(
                visibleState = drawerTransition,
                enter = if (!fullScreen && animationsEnabled) {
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
                exit = if (!fullScreen && animationsEnabled) {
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
                        .appWritingSurface(baseColor = if (fullScreen) colorScheme.background else colorScheme.surfaceDim)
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
                    SongLibraryPanel(
                        projects = projects,
                        currentProjectId = currentProjectId,
                        sawSongs = sawSongs,
                        snackbarHostState = snackbarHostState,
                        mirrored = dominantHand == DominantHand.LEFT,
                        recordingsService = service,
                        trashedItemCount = trashedProjects.size + trashedOneLiners.size,
                        importError = importError,
                        featherActions = featherActions,
                        onClose = onDismiss?.let { { finishLibraryAction() } },
                        onOpenSettings = onOpenSettings,
                        fullScreen = fullScreen,
                        columns = when {
                            fullScreen && panelWidth >= 840.dp -> 4
                            fullScreen && panelWidth >= 600.dp -> 3
                            else -> 2
                        },
                        coveredByTrash = showTrashBin,
                        recordingBarSpace = recordingBarSpace,
                        onOpenSong = { selected -> finishLibraryAction { onLoadProject(selected) } },
                        onOpenRecordings = { showLibraryRecordings = true },
                        onOpenTrash = {
                            onPurgeExpiredTrash()
                            openTrashBin()
                        },
                        onMoveToTrash = onMoveProjectsToTrash ?: { ids, done ->
                            // Without a bulk mover, songs go one at a time and report what moved.
                            val moved = mutableListOf<String>()
                            var left = ids.size
                            ids.forEach { id ->
                                onDeleteProject(id) { committed ->
                                    if (committed) moved += id
                                    if (--left == 0) done(moved.toList())
                                }
                            }
                        },
                        onRestore = onRestoreProjects ?: { ids -> ids.forEach { onRestoreProject(it) {} } },
                        onRename = onRenameProject,
                        onColor = onSetNoteColor,
                        onSetTag = onSetTag
                    )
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
                    onOpenProject = { project -> finishLibraryAction { onLoadProject(project) } },
                    onPermanentlyDeleteProject = onPermanentlyDeleteProject,
                    onRecordingPurgeIncomplete = onRecordingPurgeIncomplete,
                    onDismiss = ::closeTrashBin,
                    recordingBarSpace = recordingBarSpace,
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
                    onOpenSong = { project -> finishLibraryAction { onLoadProject(project) } },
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
                        // The library's toast leaves the feather's corner clear.
                        end = if (showTrashBin) DesignTokens.Rhythm.standard else 106.dp,
                        bottom = DesignTokens.Touch.minTarget + DesignTokens.Rhythm.related + recordingBarSpace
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
    animateIn: Boolean = false,
    verticalPadding: Dp = DesignTokens.Spacing.golden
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
                .padding(vertical = verticalPadding),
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
    onDeleteOneLinerForever: suspend (String) -> Boolean,
    recordingBarSpace: Dp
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
    val navigationBarInset = navigationBarBottomPadding(extra = recordingBarSpace)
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

/** The Trash's column width on a tablet (>= 760dp wide): at most 740dp, centred; null on a phone. */
internal fun trashColumnMaxWidth(windowWidth: androidx.compose.ui.unit.Dp): androidx.compose.ui.unit.Dp? =
    if (windowWidth < com.rhymeai.app.ui.screens.TABLET_MIN_WIDTH) null else 740.dp

/** A note on its way into the bin: where it left the hand and how it looked there. */
private data class TossFlight(
    val start: Offset,
    val startScale: Float,
    val startRotation: Float,
    val crumpled: Boolean,
    val delayMillis: Int
)

/**
 * The Song Library (designs 01 and 04): a search field, `#tag` chips, a two-column grid of sticky
 * notes, the feather's fan of new-song actions, hold-to-trash with a crumple, and select mode with
 * its Tag and Customize sheets. Deletes go through [onMoveToTrash] and offer Undo ([onRestore]).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SongLibraryPanel(
    projects: List<SongProject>,
    currentProjectId: String?,
    sawSongs: Boolean,
    snackbarHostState: SnackbarHostState,
    mirrored: Boolean,
    recordingsService: VoiceMemoService?,
    trashedItemCount: Int,
    importError: String?,
    featherActions: List<FeatherAction>,
    onClose: (() -> Unit)?,
    onOpenSettings: (() -> Unit)?,
    fullScreen: Boolean,
    columns: Int,
    coveredByTrash: Boolean,
    recordingBarSpace: Dp,
    onOpenSong: (SongProject) -> Unit,
    onOpenRecordings: () -> Unit,
    onOpenTrash: () -> Unit,
    onMoveToTrash: (List<String>, (List<String>) -> Unit) -> Unit,
    onRestore: (List<String>) -> Unit,
    onRename: (String, String) -> Unit,
    onColor: (String, NoteSwatch) -> Unit,
    onSetTag: (Set<String>, String, Boolean) -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val density = LocalDensity.current
    val view = androidx.compose.ui.platform.LocalView.current
    val animationsEnabled = LocalAnimationsEnabled.current
    val scope = rememberCoroutineScope()
    val fan = rememberFeatherFanState()
    val latestProjects by androidx.compose.runtime.rememberUpdatedState(projects)
    val openSong by androidx.compose.runtime.rememberUpdatedState(onOpenSong)
    val moveToTrash by androidx.compose.runtime.rememberUpdatedState(onMoveToTrash)
    val restore by androidx.compose.runtime.rememberUpdatedState(onRestore)

    val focusManager = LocalFocusManager.current
    var optionsOpen by remember { mutableStateOf(false) }
    var searchFocused by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }
    var filterTag by remember { mutableStateOf<String?>(null) }
    var selecting by remember { mutableStateOf(false) }
    var selection by remember { mutableStateOf<Set<String>>(emptySet()) }
    var editId by remember { mutableStateOf<String?>(null) }
    var tagSheetOpen by remember { mutableStateOf(false) }
    var sheetMessage by remember { mutableStateOf<String?>(null) }
    var messageKey by remember { mutableIntStateOf(0) }
    var pressingId by remember { mutableStateOf<String?>(null) }
    var liftedId by remember { mutableStateOf<String?>(null) }
    var dragOffset by remember { mutableStateOf(Offset.Zero) }
    var dragMoved by remember { mutableStateOf(false) }
    val tossing = remember { androidx.compose.runtime.mutableStateMapOf<String, TossFlight>() }
    var hidden by remember { mutableStateOf<Set<String>>(emptySet()) }
    var gulps by remember { mutableIntStateOf(0) }
    var trashLinger by remember { mutableStateOf(false) }
    // Layout positions in the root, read by gestures and layers (never by composition).
    val cardBounds = remember { HashMap<String, androidx.compose.ui.geometry.Rect>() }
    var trashCenter by remember { mutableStateOf(Offset.Unspecified) }

    val liveIds = remember(projects) { projects.map { it.id }.toSet() }
    LaunchedEffect(liveIds) {
        hidden = hidden.filterTo(LinkedHashSet()) { it in liveIds }
        selection = selection.filterTo(LinkedHashSet()) { it in liveIds }
        if (editId != null && editId !in liveIds) editId = null
        if (filterTag != null && projects.none { filterTag in it.tags }) filterTag = null
        // A lifted song that left the library (sync, another window) lets go of the bin and the dim.
        if (liftedId != null && liftedId !in liveIds) {
            liftedId = null
            dragOffset = Offset.Zero
            dragMoved = false
        }
    }
    LaunchedEffect(messageKey) {
        if (sheetMessage != null) {
            kotlinx.coroutines.delay(2200)
            sheetMessage = null
        }
    }

    fun exitSelect() {
        selecting = false
        selection = emptySet()
        editId = null
        tagSheetOpen = false
    }
    BackHandler(
        enabled = !coveredByTrash && (selecting || fullScreen && (searchFocused || searchQuery.isNotEmpty()))
    ) {
        when {
            tagSheetOpen -> tagSheetOpen = false
            editId != null -> editId = null
            selecting -> exitSelect()
            else -> {
                focusManager.clearFocus()
                searchQuery = ""
            }
        }
    }

    fun setTag(ids: Set<String>, tag: String, add: Boolean) {
        if (ids.isEmpty()) return
        onSetTag(ids, tag, add)
        sheetMessage = SongLibraryModel.tagMessage(tag, add, ids.size)
        messageKey++
    }

    fun currentPose(): StickyDragPose? {
        val id = liftedId ?: return null
        val bounds = cardBounds[id] ?: return null
        if (!trashCenter.isSpecified) return null
        val centre = bounds.center + dragOffset
        return StickyDrag.pose(dragOffset.x / density.density, (centre - trashCenter).getDistance() / density.density)
    }

    fun toss(ids: List<String>, flights: Map<String, TossFlight> = emptyMap()) {
        if (ids.isEmpty()) return
        fan.expanded = false
        editId = null
        tagSheetOpen = false
        ids.forEachIndexed { index, id ->
            tossing[id] = flights[id]?.copy(delayMillis = index * StickyNote.TossStaggerMillis)
                ?: TossFlight(Offset.Zero, 1f, 0f, crumpled = false, delayMillis = index * StickyNote.TossStaggerMillis)
        }
        scope.launch {
            if (animationsEnabled) {
                kotlinx.coroutines.delay(StickyNote.TossStaggerMillis * (ids.size - 1) + StickyNote.TossMillis + 20L)
            }
            hidden = hidden + ids
            ids.forEach { tossing.remove(it) }
            gulps++
            trashLinger = true
            exitSelect()
            val titles = ids.associateWith { id -> latestProjects.firstOrNull { it.id == id }?.title.orEmpty() }
            moveToTrash(ids) { moved ->
                val kept = ids - moved.toSet()
                if (kept.isNotEmpty()) hidden = hidden - kept.toSet()
                if (moved.isNotEmpty()) scope.launch {
                    val result = snackbarHostState.showSnackbar(
                        message = SongLibraryModel.deletedMessage(moved.map { titles[it].orEmpty() }),
                        actionLabel = "Undo",
                        duration = SnackbarDuration.Short
                    )
                    if (result == SnackbarResult.ActionPerformed) restore(moved)
                }
            }
            kotlinx.coroutines.delay(420)
            trashLinger = false
        }
    }

    fun tap(project: SongProject) {
        if (selecting) {
            selection = if (project.id in selection) selection - project.id else selection + project.id
            editId = null
            if (selection.isEmpty()) tagSheetOpen = false
        } else {
            openSong(project)
        }
    }

    fun lift(id: String) {
        pressingId = null
        fan.expanded = false
        liftedId = id
        dragOffset = Offset.Zero
        dragMoved = false
        view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)
    }

    fun release() {
        val id = liftedId ?: return
        val pose = currentPose()
        val moved = dragMoved
        val offset = dragOffset
        liftedId = null
        dragOffset = Offset.Zero
        dragMoved = false
        when {
            moved && pose?.hovering == true -> toss(listOf(id), mapOf(id to TossFlight(offset, pose.scale, pose.rotationDeg, crumpled = true, delayMillis = 0)))
            !moved -> {
                // Let go without dragging: select this song and customize it.
                selecting = true
                selection = setOf(id)
                editId = id
                tagSheetOpen = false
            }
        }
    }

    fun cancelLift() {
        pressingId = null
        liftedId = null
        dragOffset = Offset.Zero
        dragMoved = false
    }

    val tags = remember(projects) { SongTags.byFrequency(projects) }
    val visible = remember(projects, searchQuery, filterTag, hidden, selecting) {
        SongLibraryModel.visibleSongs(projects, searchQuery, if (selecting) null else filterTag).filterNot { it.id in hidden }
    }
    val lifted = liftedId != null
    val pose = if (lifted) currentPose() else null
    val trashShown = lifted || tossing.isNotEmpty() || trashLinger
    val editing = editId?.takeIf { selecting && selection == setOf(it) }?.let { id -> projects.firstOrNull { it.id == id } }
    val selectedSongs = projects.filter { it.id in selection }

    Box(
        Modifier.fillMaxSize()
            .then(if (fullScreen) Modifier.displayCutoutPadding().navigationBarsPadding() else Modifier)
            .padding(bottom = recordingBarSpace)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .featherBackdropBlur(fan)
                .displayCutoutPadding()
                .statusBarsPadding()
                .padding(horizontal = DesignTokens.Spacing.lg)
                .padding(top = DesignTokens.Rhythm.related)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget),
                verticalAlignment = Alignment.CenterVertically
            ) {
                androidx.compose.animation.Crossfade(
                    targetState = selecting,
                    animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.dismissMillis else 0),
                    modifier = Modifier.weight(1f),
                    label = "libraryTitle"
                ) { inSelect ->
                    if (inSelect) {
                        Text(
                            if (selection.isEmpty()) "Select songs" else "${selection.size} selected",
                            fontSize = 22.sp,
                            fontWeight = FontWeight.Bold,
                            color = colorScheme.onSurface,
                            modifier = Modifier.semantics { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite }
                        )
                    } else {
                        Text(
                            text = "Song Library",
                            style = MaterialTheme.typography.headlineMedium,
                            fontFamily = FontFamily.Serif,
                            fontSize = 28.sp,
                            fontWeight = FontWeight.Bold,
                            color = colorScheme.onSurface
                        )
                    }
                }
                TextButton(
                    onClick = {
                        if (selecting) exitSelect() else {
                            fan.expanded = false
                            selecting = true
                            selection = emptySet()
                        }
                    },
                    modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget)
                ) { Text(if (selecting) "Done" else "Select", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = colorScheme.onSurface) }
                if (!selecting) {
                    Box {
                        IconButton(onClick = { optionsOpen = true }) {
                            Icon(Icons.Default.MoreHoriz, contentDescription = "Recordings and Trash", tint = colorScheme.onSurfaceVariant)
                        }
                        LibraryOptionsMenu(
                            expanded = optionsOpen,
                            onDismiss = { optionsOpen = false },
                            recordingsService = recordingsService,
                            trashedItemCount = trashedItemCount,
                            onOpenRecordings = onOpenRecordings,
                            onOpenTrash = onOpenTrash
                        )
                    }
                }
                if (fullScreen && !selecting && onOpenSettings != null) {
                    IconButton(onClick = onOpenSettings, modifier = Modifier.size(DesignTokens.Touch.minTarget)) {
                        Icon(Icons.Default.Settings, contentDescription = "Settings", tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
                    }
                }
                if (!selecting && onClose != null) {
                    IconButton(onClick = onClose, modifier = Modifier.size(DesignTokens.Touch.minTarget)) {
                        Icon(Icons.Default.Close, contentDescription = "Close drawer", tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(18.dp))
                    }
                }
            }

            Spacer(Modifier.height(DesignTokens.Spacing.md))
            LibrarySearchField(
                query = searchQuery,
                onQueryChange = { searchQuery = it },
                modifier = Modifier.onFocusChanged { searchFocused = it.hasFocus }
            )
            Spacer(Modifier.height(DesignTokens.Spacing.lg))

            if (tags.isNotEmpty()) {
                androidx.compose.foundation.lazy.LazyRow(
                    modifier = Modifier.fillMaxWidth()
                        .semantics { contentDescription = if (selecting) "Select by tag" else "Filter by tag" },
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(listOf<String?>(null) + tags, key = { it ?: "\u0000all" }) { tag ->
                        val on = if (selecting) SongLibraryModel.tagFullySelected(selection, projects, tag) else filterTag == tag
                        androidx.compose.material3.FilterChip(
                            selected = on,
                            onClick = {
                                if (selecting) {
                                    selection = SongLibraryModel.toggleTagSelection(selection, projects, tag)
                                    editId = null
                                    if (selection.isEmpty()) tagSheetOpen = false
                                } else {
                                    filterTag = tag
                                }
                            },
                            label = { Text(tag?.let { "#$it" } ?: "All", fontWeight = FontWeight.SemiBold, fontSize = 14.sp) },
                            shape = CircleShape,
                            colors = androidx.compose.material3.FilterChipDefaults.filterChipColors(
                                containerColor = colorScheme.surfaceContainerHigh,
                                labelColor = colorScheme.onSurfaceVariant,
                                selectedContainerColor = colorScheme.onSurface,
                                selectedLabelColor = colorScheme.surface
                            ),
                            border = androidx.compose.material3.FilterChipDefaults.filterChipBorder(
                                enabled = true, selected = on,
                                borderColor = colorScheme.outlineVariant, selectedBorderColor = colorScheme.onSurface
                            ),
                            modifier = Modifier.height(36.dp)
                        )
                    }
                }
                Spacer(Modifier.height(DesignTokens.Spacing.md))
            }

            importError?.let {
                Text(it, color = colorScheme.error, fontSize = 12.sp, modifier = Modifier.padding(top = DesignTokens.Spacing.sm))
            }

            val emptyLibrary = projects.isEmpty()
            if (emptyLibrary || (visible.isEmpty() && tossing.isEmpty())) {
                Column(Modifier.weight(1f).fillMaxSize()) {
                    Spacer(Modifier.weight(DesignTokens.Phi.complement))
                    EmptyDrawerState(
                        icon = {
                            Icon(if (emptyLibrary) Icons.Default.MusicNote else Icons.Default.Search, contentDescription = null)
                        },
                        text = when {
                            emptyLibrary -> "No saved songs yet."
                            searchQuery.isNotBlank() -> "No songs match your search."
                            filterTag != null -> "No songs tagged #$filterTag."
                            else -> "No saved songs yet."
                        },
                        caption = if (emptyLibrary) "Tap the feather to start a new song." else null,
                        animateIn = emptyLibrary && sawSongs,
                        verticalPadding = 0.dp
                    )
                    Spacer(Modifier.weight(DesignTokens.Phi.inverse))
                }
            } else androidx.compose.foundation.lazy.grid.LazyVerticalGrid(
                columns = androidx.compose.foundation.lazy.grid.GridCells.Fixed(columns),
                modifier = Modifier.fillMaxWidth().weight(1f),
                contentPadding = PaddingValues(bottom = 132.dp),
                horizontalArrangement = Arrangement.spacedBy(StickyNote.GridGap),
                verticalArrangement = Arrangement.spacedBy(StickyNote.GridGap),
                userScrollEnabled = !lifted
            ) {
                gridItems(visible, key = { it.id }) { project ->
                    val id = project.id
                    val isLifted = liftedId == id
                    val flight = tossing[id]
                    val isSelected = id in selection
                    val itemPose = if (isLifted) pose else null
                    val settle = tween<Float>(if (animationsEnabled) 220 else 0, easing = StickyNote.SettleEasing)
                    val scale by animateFloatAsState(
                        targetValue = when {
                            isLifted && dragMoved -> itemPose?.scale ?: StickyNote.LiftScale
                            isLifted -> StickyNote.LiftScale
                            pressingId == id -> StickyNote.PressScale
                            selecting && isSelected -> StickyNote.SelectedScale
                            else -> 1f
                        },
                        animationSpec = when {
                            isLifted && dragMoved -> tween(if (animationsEnabled) 90 else 0, easing = androidx.compose.animation.core.LinearEasing)
                            pressingId == id -> tween(if (animationsEnabled) StickyNote.HoldMillis.toInt() else 0, easing = androidx.compose.animation.core.LinearEasing)
                            else -> settle
                        },
                        label = "noteScale"
                    )
                    val rotation by animateFloatAsState(
                        targetValue = when {
                            isLifted && dragMoved -> itemPose?.rotationDeg ?: 0f
                            isLifted -> StickyNote.LiftRotationDeg
                            else -> 0f
                        },
                        animationSpec = if (isLifted && dragMoved) tween(if (animationsEnabled) 90 else 0, easing = androidx.compose.animation.core.LinearEasing) else settle,
                        label = "noteRotation"
                    )
                    val crumple by animateFloatAsState(
                        targetValue = if (flight?.crumpled == true) 1f else itemPose?.crumple ?: 0f,
                        animationSpec = tween(if (!animationsEnabled) 0 else if (flight != null) 240 else 90, easing = androidx.compose.animation.core.LinearEasing),
                        label = "noteCrumple"
                    )
                    val dim by animateFloatAsState(
                        if (lifted && !isLifted) StickyNote.SiblingDimAlpha else 1f,
                        tween(if (animationsEnabled) 200 else 0, easing = DesignTokens.Motion.standardEasing),
                        label = "noteDim"
                    )
                    val offset by androidx.compose.animation.core.animateOffsetAsState(
                        targetValue = if (isLifted) dragOffset else Offset.Zero,
                        animationSpec = if (isLifted || !animationsEnabled) snap() else androidx.compose.animation.core.spring(
                            dampingRatio = FeatherFan.SpringDamping, stiffness = FeatherFan.SpringStiffness
                        ),
                        label = "noteOffset"
                    )
                    val tossProgress = remember(id) { androidx.compose.animation.core.Animatable(0f) }
                    LaunchedEffect(flight) {
                        if (flight == null) tossProgress.snapTo(0f) else {
                            if (animationsEnabled) kotlinx.coroutines.delay(flight.delayMillis.toLong())
                            tossProgress.animateTo(1f, tween(if (animationsEnabled) StickyNote.TossMillis else 0, easing = StickyNote.TossEasing))
                        }
                    }
                    val title = project.title.ifEmpty { "Untitled Song" }
                    val outlineColor = colorScheme.onSurface
                    Box(
                        Modifier
                            .animateItem(
                                fadeInSpec = tween(if (animationsEnabled) 200 else 0),
                                placementSpec = androidx.compose.animation.core.spring(
                                    dampingRatio = FeatherFan.SpringDamping, stiffness = FeatherFan.SpringStiffness,
                                    visibilityThreshold = IntOffset.VisibilityThreshold
                                ),
                                fadeOutSpec = null
                            )
                            .zIndex(if (isLifted || flight != null) 1f else 0f)
                            .onGloballyPositioned { cardBounds[id] = it.boundsInRoot() }
                            .pointerInput(id) {
                                awaitEachGesture {
                                    val down = awaitFirstDown(requireUnconsumed = true)
                                    if (id in tossing) return@awaitEachGesture
                                    val canLift = !selecting
                                    if (canLift) pressingId = id
                                    val early: Int? = withTimeoutOrNull(if (canLift) StickyNote.HoldMillis else Long.MAX_VALUE) {
                                        while (true) {
                                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id }
                                                ?: return@withTimeoutOrNull 1
                                            if (change.changedToUpIgnoreConsumed()) return@withTimeoutOrNull if (change.isConsumed) 1 else 0
                                            if (change.isConsumed || (change.position - down.position).getDistance() > viewConfiguration.touchSlop) {
                                                return@withTimeoutOrNull 1
                                            }
                                        }
                                        @Suppress("UNREACHABLE_CODE")
                                        1
                                    }
                                    if (pressingId == id) pressingId = null
                                    when (early) {
                                        0 -> {
                                            latestProjects.firstOrNull { it.id == id }?.let(::tap)
                                            return@awaitEachGesture
                                        }
                                        1 -> return@awaitEachGesture
                                    }
                                    lift(id)
                                    var total = Offset.Zero
                                    val moveThreshold = 10.dp.toPx()
                                    while (true) {
                                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id }
                                        if (change == null) {
                                            cancelLift()
                                            return@awaitEachGesture
                                        }
                                        if (change.changedToUpIgnoreConsumed()) {
                                            change.consume()
                                            release()
                                            return@awaitEachGesture
                                        }
                                        total += change.positionChange()
                                        change.consume()
                                        dragOffset = total
                                        if (total.getDistance() > moveThreshold) dragMoved = true
                                    }
                                }
                            }
                            .graphicsLayer {
                                if (flight != null) {
                                    val t = tossProgress.value
                                    val bounds = cardBounds[id]
                                    val target = if (bounds != null && trashCenter.isSpecified) trashCenter - bounds.center else flight.start
                                    translationX = flight.start.x + (target.x - flight.start.x) * t
                                    translationY = flight.start.y + (target.y - flight.start.y) * t
                                    val endScale = if (flight.crumpled) 0.18f else 0.12f
                                    val s = flight.startScale + (endScale - flight.startScale) * t
                                    scaleX = s
                                    scaleY = s
                                    val endRotation = if (flight.crumpled) 320f else 24f
                                    rotationZ = flight.startRotation + (endRotation - flight.startRotation) * t
                                    // Fades over the flight's last 220 ms.
                                    alpha = 1f - ((t * StickyNote.TossMillis - 100f) / 220f).coerceIn(0f, 1f)
                                } else {
                                    translationX = offset.x
                                    translationY = offset.y
                                    scaleX = scale
                                    scaleY = scale
                                    rotationZ = rotation
                                    alpha = dim
                                }
                            }
                            .drawBehind {
                                if (selecting && isSelected && flight == null) {
                                    val gap = 3.dp.toPx()
                                    val stroke = 3.dp.toPx()
                                    val o = gap + stroke / 2f
                                    val outline = StickyNote.Shape.createOutline(
                                        androidx.compose.ui.geometry.Size(size.width + 2 * o, size.height + 2 * o), layoutDirection, this
                                    )
                                    translate(-o, -o) { drawOutline(outline, outlineColor, style = androidx.compose.ui.graphics.drawscope.Stroke(stroke)) }
                                }
                            }
                            .clearAndSetSemantics {
                                contentDescription = buildString {
                                    append(title)
                                    if (project.tags.isNotEmpty()) append(", ").append(project.tags.joinToString(" ") { "#$it" })
                                    if (id == currentProjectId) append(", open in the editor")
                                }
                                role = Role.Button
                                if (selecting) {
                                    selected = isSelected
                                    stateDescription = if (isSelected) "Selected" else "Not selected"
                                }
                                onClick(label = if (selecting) (if (isSelected) "Deselect" else "Select") else "Open") {
                                    tap(project)
                                    true
                                }
                                customActions = listOf(
                                    androidx.compose.ui.semantics.CustomAccessibilityAction("Customize") {
                                        selecting = true
                                        selection = setOf(id)
                                        editId = id
                                        tagSheetOpen = false
                                        true
                                    },
                                    androidx.compose.ui.semantics.CustomAccessibilityAction("Move to Trash") {
                                        toss(listOf(id))
                                        true
                                    }
                                )
                            }
                    ) {
                        StickyNoteCard(
                            project = project,
                            selecting = selecting,
                            selected = isSelected,
                            crumple = crumple,
                            // A dimmed note drops its shadow as it fades, so the shadow never shows through the paper.
                            elevation = if (isLifted) 18.dp else 6.dp * ((dim - StickyNote.SiblingDimAlpha) / (1f - StickyNote.SiblingDimAlpha)).coerceIn(0f, 1f)
                        )
                    }
                }
            }
        }

        // Overlays: bin and hint, select bar and sheets, feather. Kept clear of the navigation bar.
        Box(Modifier.fillMaxSize().navigationBarsPadding()) {
            val hint = when {
                pose?.hovering == true -> "Let go to delete"
                dragMoved -> "Drag to the trash to delete"
                else -> "Drag to the trash, or let go to customize"
            }
            val hintAlpha by animateFloatAsState(
                if (lifted) 1f else 0f, tween(if (animationsEnabled) 200 else 0, easing = DesignTokens.Motion.standardEasing), label = "trashHint"
            )
            if (hintAlpha > 0f) {
                Text(
                    hint,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colorScheme.onSurfaceVariant,
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .padding(bottom = 20.dp + StickyNote.TrashSizeDp.dp + 16.dp)
                        .graphicsLayer { alpha = hintAlpha }
                        .semantics { liveRegion = androidx.compose.ui.semantics.LiveRegionMode.Polite }
                )
            }
            // The bin's place is measured even while it is hidden, so the first toss already knows where to fly.
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 20.dp)
                    .size(StickyNote.TrashSizeDp.dp)
                    .onGloballyPositioned { trashCenter = it.boundsInRoot().center }
            )
            TrashDropTarget(
                shown = trashShown,
                hovering = pose?.hovering == true,
                gulps = gulps,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 20.dp)
            )

            AnimatedVisibility(
                visible = selecting && tossing.isEmpty(),
                enter = fadeIn(tween(if (animationsEnabled) 200 else 0)) + androidx.compose.animation.slideInVertically(tween(if (animationsEnabled) 260 else 0, easing = StickyNote.SettleEasing)) { it },
                exit = fadeOut(tween(if (animationsEnabled) 160 else 0)) + androidx.compose.animation.slideOutVertically(tween(if (animationsEnabled) 160 else 0, easing = DesignTokens.Motion.exitEasing)) { it },
                modifier = Modifier.align(Alignment.BottomCenter).padding(horizontal = 20.dp, vertical = 16.dp)
            ) {
                SongSelectionBar(
                    count = selection.size,
                    tagOpen = tagSheetOpen,
                    editOpen = editing != null,
                    onTag = {
                        if (selection.isNotEmpty()) {
                            editId = null
                            tagSheetOpen = !tagSheetOpen
                        }
                    },
                    onEdit = {
                        if (selection.size == 1) {
                            tagSheetOpen = false
                            editId = if (editing != null) null else selection.single()
                        }
                    },
                    onDelete = {
                        val ids = visible.map { it.id }.filter { it in selection } + selection.filter { id -> visible.none { it.id == id } }
                        toss(ids)
                    }
                )
            }

            val sheetEnter = fadeIn(tween(if (animationsEnabled) 200 else 0)) +
                androidx.compose.animation.scaleIn(tween(if (animationsEnabled) 260 else 0, easing = StickyNote.SettleEasing), initialScale = 0.97f) +
                androidx.compose.animation.slideInVertically(tween(if (animationsEnabled) 260 else 0, easing = StickyNote.SettleEasing)) { with(density) { 16.dp.roundToPx() } }
            val sheetExit = fadeOut(tween(if (animationsEnabled) 160 else 0)) +
                androidx.compose.animation.slideOutVertically(tween(if (animationsEnabled) 160 else 0, easing = DesignTokens.Motion.exitEasing)) { with(density) { 16.dp.roundToPx() } }
            val sheetPlacement = Modifier
                .align(Alignment.BottomCenter)
                .imePadding()
                .padding(start = 20.dp, end = 20.dp, bottom = 16.dp + 52.dp + 14.dp)
            AnimatedVisibility(visible = selecting && tagSheetOpen && selection.isNotEmpty() && tossing.isEmpty(), enter = sheetEnter, exit = sheetExit, modifier = sheetPlacement) {
                TagSelectedSheet(
                    selected = selectedSongs,
                    library = projects,
                    message = sheetMessage,
                    onSetTag = { tag, add -> setTag(selection, tag, add) },
                    onDone = { tagSheetOpen = false }
                )
            }
            AnimatedVisibility(visible = editing != null && tossing.isEmpty(), enter = sheetEnter, exit = sheetExit, modifier = sheetPlacement) {
                // Kept through the exit so the sheet leaves with the song it showed.
                val shownSong = remember { mutableStateOf(editing) }
                if (editing != null) shownSong.value = editing
                shownSong.value?.let { song ->
                    CustomizeSongSheet(
                        project = song,
                        library = projects,
                        message = sheetMessage,
                        onRename = { name -> onRename(song.id, name) },
                        onColor = { swatch -> onColor(song.id, swatch) },
                        onSetTag = { tag, add -> setTag(setOf(song.id), tag, add) },
                        onSelectMore = { editId = null },
                        onDone = { exitSelect() }
                    )
                }
            }

            FeatherFanMenu(
                state = fan,
                actions = featherActions,
                mirrored = mirrored,
                visible = !selecting && !trashShown && !coveredByTrash,
                margin = DesignTokens.Spacing.lg
            )
        }
    }
}

@Composable
private fun LibraryOptionsMenu(
    expanded: Boolean,
    onDismiss: () -> Unit,
    recordingsService: VoiceMemoService?,
    trashedItemCount: Int,
    onOpenRecordings: () -> Unit,
    onOpenTrash: () -> Unit
) {
    val recordingCount by produceState(0, expanded, recordingsService) {
        value = if (expanded) {
            try {
                val now = System.currentTimeMillis()
                recordingsService?.trashedMemos()?.count { it.deleteAfter > now } ?: 0
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                0
            }
        } else 0
    }
    val count = trashedItemCount + recordingCount
    DropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        if (recordingsService != null) {
            DropdownMenuItem(
                text = { Text("Recordings") },
                leadingIcon = { Icon(Icons.Default.GraphicEq, contentDescription = null) },
                onClick = {
                    onDismiss()
                    onOpenRecordings()
                }
            )
        }
        DropdownMenuItem(
            text = { Text(if (count > 0) "Trash ($count)" else "Trash") },
            leadingIcon = { Icon(Icons.Default.Delete, contentDescription = null) },
            onClick = {
                onDismiss()
                onOpenTrash()
            }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LibrarySearchField(query: String, onQueryChange: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = MaterialTheme.colorScheme
    val interactionSource = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(14.dp)
    val fieldColors = OutlinedTextFieldDefaults.colors(
        unfocusedBorderColor = if (LocalHighTextContrastEnabled.current) colors.outline else Color.Transparent,
        focusedBorderColor = colors.primary,
        unfocusedContainerColor = colors.surfaceContainerHigh,
        focusedContainerColor = colors.surfaceContainerHigh,
        unfocusedPlaceholderColor = colors.onSurfaceVariant,
        focusedPlaceholderColor = colors.onSurfaceVariant,
        unfocusedLeadingIconColor = colors.onSurfaceVariant,
        focusedLeadingIconColor = colors.primary
    )
    BasicTextField(
        value = query,
        onValueChange = onQueryChange,
        modifier = modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget),
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.onSurface),
        cursorBrush = SolidColor(colors.primary),
        interactionSource = interactionSource,
        decorationBox = { innerTextField ->
            OutlinedTextFieldDefaults.DecorationBox(
                value = query,
                innerTextField = innerTextField,
                enabled = true,
                singleLine = true,
                visualTransformation = VisualTransformation.None,
                interactionSource = interactionSource,
                placeholder = { Text("Search songs", fontSize = 16.sp) },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                trailingIcon = if (query.isNotEmpty()) {
                    {
                        IconButton(onClick = { onQueryChange("") }, modifier = Modifier.size(DesignTokens.Touch.minTarget)) {
                            Icon(Icons.Default.Close, contentDescription = "Clear search", tint = colors.onSurfaceVariant, modifier = Modifier.size(18.dp))
                        }
                    }
                } else null,
                colors = fieldColors,
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
                container = {
                    OutlinedTextFieldDefaults.Container(
                        enabled = true,
                        isError = false,
                        interactionSource = interactionSource,
                        colors = fieldColors,
                        shape = shape
                    )
                }
            )
        }
    )
}
