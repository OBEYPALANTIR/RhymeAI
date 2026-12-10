package com.rhymeai.app.ui.screens

import android.Manifest
import android.content.pm.PackageManager
import android.text.format.DateUtils
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.calculateTargetValue
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.rememberSplineBasedDecay
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.rhymeai.app.MainViewModel
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.model.OneLinerInstantAction
import com.rhymeai.app.data.model.OneLiner
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.repository.OneLinersStore
import com.rhymeai.app.service.MicrophoneOwner
import com.rhymeai.app.service.OneLinerCaptureSession
import com.rhymeai.app.service.OneLinerCaptureSession.Mode as CaptureMode
import com.rhymeai.app.service.OneLinerPlayer
import com.rhymeai.app.service.OneLinerRecorder
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.navigation.OneLinerAction
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.motion.writerRowMotion
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.components.EmptyDrawerState
import com.rhymeai.app.ui.components.chromeEdgePadding
import com.rhymeai.app.ui.components.chromeSide
import com.rhymeai.app.ui.components.navigationBarBottomPadding
import com.rhymeai.app.ui.motion.OffsetMotionState
import com.rhymeai.app.ui.theme.SurfaceLevel
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.floatingChromeShadow
import com.rhymeai.app.ui.theme.raisedSurface
import com.rhymeai.app.ui.theme.recordingAccentColor
import java.io.File
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch


/** The One Liners pool: newest first, search, send to a song, trash, and Record / Type capture. */
@Composable
fun OneLinersScreen(viewModel: MainViewModel, onBack: () -> Unit) {
    val colorScheme = MaterialTheme.colorScheme
    val scope = rememberCoroutineScope()
    val animationsEnabled = LocalAnimationsEnabled.current
    val density = LocalDensity.current
    val fallbackHeightPx = with(density) { LocalConfiguration.current.screenHeightDp.dp.toPx() }
    var containerHeightPx by remember { mutableFloatStateOf(0f) }
    val screenHeightPx = if (containerHeightPx > 0f) containerHeightPx else fallbackHeightPx
    val dismissThresholdPx = screenHeightPx * 0.25f
    // Matches the Assistant sheet handle's downward flick threshold (450 dp/s).
    val dismissVelocityPx = with(density) { 450.dp.toPx() }
    val dragOffset = remember(scope) { OffsetMotionState(scope) }
    val dragDecay = rememberSplineBasedDecay<Float>()
    val currentOnBack by rememberUpdatedState(onBack)
    val liveScreenHeightPx by rememberUpdatedState(screenHeightPx)
    val liveDismissThresholdPx by rememberUpdatedState(dismissThresholdPx)
    val liveDismissVelocityPx by rememberUpdatedState(dismissVelocityPx)
    val liveAnimationsEnabled by rememberUpdatedState(animationsEnabled)
    val snackbarHostState = remember { SnackbarHostState() }
    val player = remember { OneLinerPlayer() }
    DisposableEffect(player) { onDispose { player.stop() } }
    var query by remember { mutableStateOf("") }
    val focusManager = LocalFocusManager.current
    var searchFocused by remember { mutableStateOf(false) }
    val captures = viewModel.oneLinerCaptures
    var sendingLine by remember { mutableStateOf<OneLiner?>(null) }
    val lines = viewModel.oneLiners
    val filtered = remember(lines, query) { OneLinersStore.filter(lines, query) }
    val titles = remember(viewModel.projects) { viewModel.projects.associate { it.id to it.title.ifEmpty { "Untitled Song" } } }

    fun showMessage(message: String) {
        scope.launch { snackbarHostState.showSnackbar(message, duration = SnackbarDuration.Short) }
    }

    /** A take playing would reach the microphone, so playback stops before any capture opens. */
    fun openCapture(mode: CaptureMode) {
        // Nothing opens on a screen that is already on its way out.
        if (!viewModel.showOneLiners) return
        player.stop()
        viewModel.voiceMemoService.stopPlayback()
        captures.open(mode)
    }

    // A cold generic link must wait for the saved preference before choosing a mode.
    val pendingAction = viewModel.pendingOneLinerAction?.takeIf {
        it != OneLinerAction.OPEN || viewModel.initialized
    }
    LaunchedEffect(pendingAction) {
        val action = pendingAction ?: return@LaunchedEffect
        viewModel.pendingOneLinerAction = null
        val mode = when (action) {
            OneLinerAction.RECORD -> CaptureMode.Record
            OneLinerAction.TYPE -> CaptureMode.Type
            OneLinerAction.OPEN -> when (viewModel.oneLinerInstantAction) {
                OneLinerInstantAction.KEYBOARD -> CaptureMode.Type
                OneLinerInstantAction.MIC -> CaptureMode.Record
            }
        }
        // An open capture is never replaced; explicit Record/Type notices it, while a generic Open stays quiet (matching iOS).
        if (captures.current == null) {
            openCapture(mode)
        } else if (action != OneLinerAction.OPEN) {
            captures.open(mode)
        }
    }

    fun trash(line: OneLiner) {
        line.audioFileName?.let { if (player.playingFile == viewModel.oneLinersStore.audioFile(it)) player.stop() }
        scope.launch {
            val trashed = runCatching { viewModel.trashOneLiner(line.id) }.getOrDefault(false)
            if (!trashed) {
                snackbarHostState.showSnackbar("Couldn't move this line to Trash.", duration = SnackbarDuration.Short)
                return@launch
            }
            val result = snackbarHostState.showSnackbar("Line moved to Trash", actionLabel = "Undo", duration = SnackbarDuration.Short)
            if (result == SnackbarResult.ActionPerformed) runCatching { viewModel.restoreOneLiner(line.id) }
        }
    }

    LaunchedEffect(viewModel.showOneLiners) {
        if (viewModel.showOneLiners) dragOffset.snapTo(0f)
    }

    fun settleHeaderDrag(velocity: Float) {
        if (!viewModel.showOneLiners) return
        val canDismiss = captures.current == null && sendingLine == null
        val projectedOffset = dragDecay.calculateTargetValue(dragOffset.value, velocity)
        val dismiss = canDismiss && (
            velocity >= liveDismissVelocityPx ||
                dragOffset.value >= liveDismissThresholdPx ||
                projectedOffset >= liveDismissThresholdPx
            )
        if (dismiss) {
            // Keep the dragged offset so AnimatedVisibility slides out from where the finger let go.
            currentOnBack()
        } else if (dragOffset.value > 0f) {
            dragOffset.animateTo(
                target = 0f,
                animationSpec = DesignTokens.Motion.settleSpring(visibilityThreshold = 0.5f),
                animationsEnabled = liveAnimationsEnabled,
                initialVelocity = velocity,
                stopAtTarget = false
            )
        }
    }

    val headerDragState = rememberDraggableState { delta ->
        if (!viewModel.showOneLiners) return@rememberDraggableState
        dragOffset.snapTo((dragOffset.value + delta).coerceIn(0f, liveScreenHeightPx))
    }

    BackHandler(enabled = captures.current == null && sendingLine == null, onBack = onBack)

    Surface(
        // The capture sheet is in this window now, so the screen under it leaves the accessibility tree itself.
        modifier = Modifier
            .fillMaxSize()
            .onSizeChanged { containerHeightPx = it.height.toFloat() }
            // Clamped so an upward release cannot spring the screen past the top edge.
            .offset { IntOffset(x = 0, y = dragOffset.value.roundToInt().coerceAtLeast(0)) }
            .appWritingSurface()
            .testTag("oneLinersScreen")
            .then(if (captures.current != null) Modifier.clearAndSetSemantics {} else Modifier),
        color = Color.Transparent,
        contentColor = colorScheme.onSurface
    ) {
        Box(Modifier.fillMaxSize().statusBarsPadding().imePadding()) {
            // Tablets: the list and search keep a readable measure, centred (phones fill the width).
            Column(
                Modifier
                    .fillMaxSize()
                    .wrapContentWidth(Alignment.CenterHorizontally)
                    .widthIn(max = DesignTokens.Drawer.expandedWidth)
                    .padding(horizontal = DesignTokens.Rhythm.standard)
            ) {
                // Dragging down on the tab or header dismisses One Liners without fighting LazyColumn scroll or row swipes.
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .draggable(
                            state = headerDragState,
                            orientation = Orientation.Vertical,
                            enabled = viewModel.showOneLiners && captures.current == null && sendingLine == null,
                            onDragStarted = { dragOffset.snapTo(dragOffset.value) },
                            onDragStopped = { velocity -> settleHeaderDrag(velocity) }
                        )
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = DesignTokens.Touch.minTarget)
                            .clip(RoundedCornerShape(DesignTokens.Radius.lg))
                            .clickable(role = Role.Button, onClick = onBack)
                            .semantics { contentDescription = "Close One Liners" }
                            .testTag("oneLinersGrabTab"),
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            modifier = Modifier
                                .width(DesignTokens.Sheet.handleWidth)
                                .height(DesignTokens.Sheet.handleHeight)
                                .background(
                                    colorScheme.outline,
                                    RoundedCornerShape(DesignTokens.Sheet.handleHeight / 2)
                                )
                        )
                    }
                    Text("One Liners", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
                    Text(
                        "${if (lines.size == 1) "1 line" else "${lines.size} lines"}, newest first. Nothing here belongs to a song until you send it.",
                        fontSize = DesignTokens.Typography.caption,
                        color = colorScheme.onSurfaceVariant
                    )
                }
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    singleLine = true,
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                    trailingIcon = if (query.isNotEmpty()) {
                        {
                            IconButton(onClick = { query = "" }) {
                                Icon(Icons.Default.Close, contentDescription = "Clear search", modifier = Modifier.size(18.dp))
                            }
                        }
                    } else null,
                    placeholder = { Text("Search one liners") },
                    shape = RoundedCornerShape(DesignTokens.Radius.lg),
                    // Raised: a tonal slab; the stroke appears only for focus.
                    colors = OutlinedTextFieldDefaults.colors(
                        unfocusedBorderColor = if (LocalHighTextContrastEnabled.current) colorScheme.outline else Color.Transparent,
                        focusedBorderColor = colorScheme.primary,
                        unfocusedContainerColor = colorScheme.surfaceContainerLow,
                        focusedContainerColor = colorScheme.surfaceContainerLow
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = DesignTokens.Rhythm.related)
                        .onFocusChanged { searchFocused = it.isFocused }
                )
                if (lines.isNotEmpty()) {
                    Text(
                        oneLinersSwipeHint(LocalLayoutDirection.current),
                        fontSize = DesignTokens.Typography.caption,
                        color = colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(top = DesignTokens.Spacing.sm)
                    )
                }
                LazyColumn(
                    modifier = Modifier.fillMaxWidth().weight(1f),
                    // Room under the last row for the floating Record and Type actions, which sit
                    // above the navigation bar (3-button nav included).
                    contentPadding = PaddingValues(
                        top = DesignTokens.Rhythm.related,
                        bottom = navigationBarBottomPadding(extra = 0.dp) +
                            DesignTokens.Rhythm.primary + DesignTokens.Rhythm.section * 2
                    ),
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Elevation.rowGap)
                ) {
                    when {
                        lines.isEmpty() -> item(key = "empty") {
                            EmptyLines("No one liners yet.", "Tap Record or Type to catch a line before it slips away.")
                        }
                        filtered.isEmpty() -> item(key = "none") { EmptyLines("No one liners match your search.", null) }
                        else -> items(filtered, key = { it.id }) { line ->
                            SwipeableLineRow(
                                line = line,
                                modifier = Modifier.writerRowMotion(this, animationsEnabled && query.isBlank()),
                                usedTitle = line.usedInProjectId?.let(titles::get),
                                playing = line.audioFileName?.let { player.playingFile == viewModel.oneLinersStore.audioFile(it) } == true,
                                onEdit = { openCapture(CaptureMode.Edit(line)) },
                                onPlay = {
                                    val file = viewModel.oneLinersStore.audioFile(line.audioFileName!!)
                                    if (viewModel.voiceMemoService.isRecording) {
                                        showMessage("Finish recording first")
                                    } else {
                                        if (player.playingFile != file) viewModel.voiceMemoService.stopPlayback()
                                        if (!player.toggle(file)) showMessage("Couldn't play this take.")
                                    }
                                },
                                onSend = {
                                    if (line.text.isBlank()) showMessage("Transcribe or type the words first.") else sendingLine = line
                                },
                                onTrash = { trash(line) }
                            )
                        }
                    }
                }
            }

            // Record and Type hug the writer's hand side, like the editor cluster.
            val hand = viewModel.dominantHand
            Column(
                Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding(),
                horizontalAlignment = chromeSide(hand)
            ) {
                SnackbarHost(
                    snackbarHostState,
                    Modifier.align(Alignment.CenterHorizontally).padding(horizontal = DesignTokens.Spacing.lg)
                )
                CaptureButtons(
                    hand = hand,
                    recording = captures.current?.recorder?.isRecording == true,
                    onType = { openCapture(CaptureMode.Type) },
                    onRecord = { openCapture(CaptureMode.Record) },
                    modifier = Modifier
                        .chromeEdgePadding(hand, DesignTokens.Rhythm.standard)
                        .padding(bottom = DesignTokens.Rhythm.section)
                )
            }
        }
    }

    captures.current?.let { session ->
        OneLinerCaptureSheet(
            session = session,
            // Busy when any other recorder holds the microphone (a song memo, starting or recording).
            microphoneBusy = viewModel.voiceMemoService.isRecording ||
                MicrophoneOwner.current.let { it != null && it !== session.recorder },
            // The memo holding the microphone can be stopped from the sheet; Record then comes back.
            onStopMemo = if (viewModel.voiceMemoService.isRecording) viewModel::stopVoiceMemo else null,
            pendingRoot = viewModel.oneLinersStore.pendingRoot,
            onSave = viewModel::saveOneLinerCapture,
            onDismiss = captures::dismiss
        )
    }

    sendingLine?.let { line ->
        SongPickerSheet(
            projects = remember(viewModel.projects) { viewModel.projects.sortedByDescending { it.updatedAt } },
            isOpenInEditor = { !viewModel.showStartMenu && viewModel.currentProjectId == it.id },
            onPick = { project ->
                sendingLine = null
                viewModel.sendOneLinerToSong(line, project) { message ->
                    scope.launch {
                        // The closing picker hands focus back to the search field; a finished send
                        // leaves none. On this screen's scope, so a send finishing after it left does nothing.
                        if (searchFocused) focusManager.clearFocus()
                        snackbarHostState.showSnackbar(message, duration = SnackbarDuration.Short)
                    }
                }
            },
            onDismiss = { sendingLine = null }
        )
    }
}

@Composable
private fun EmptyLines(title: String, caption: String?) {
    EmptyDrawerState(
        icon = if (caption != null) ({ Icon(Icons.Default.Keyboard, contentDescription = null) }) else null,
        text = title,
        caption = caption
    )
}

internal fun oneLinersSwipeHint(layoutDirection: LayoutDirection): String =
    if (layoutDirection == LayoutDirection.Rtl) "Swipe left to send to a song, swipe right to trash. Used lines stay."
    else "Swipe right to send to a song, swipe left to trash. Used lines stay."

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SwipeableLineRow(
    line: OneLiner,
    usedTitle: String?,
    playing: Boolean,
    onEdit: () -> Unit,
    onPlay: () -> Unit,
    onSend: () -> Unit,
    onTrash: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    // The state is saved once per row and keeps its first confirmValueChange, so the
    // swipe reads the current actions, which carry the line's current words.
    val currentOnSend by rememberUpdatedState(onSend)
    val currentOnTrash by rememberUpdatedState(onTrash)
    // Both swipes act and spring back: a trashed row leaves when the pool changes.
    val state = rememberSwipeToDismissBoxState(confirmValueChange = { value ->
        when (value) {
            SwipeToDismissBoxValue.StartToEnd -> currentOnSend()
            SwipeToDismissBoxValue.EndToStart -> currentOnTrash()
            SwipeToDismissBoxValue.Settled -> Unit
        }
        false
    })
    SwipeToDismissBox(
        state = state,
        modifier = modifier,
        backgroundContent = {
            val toSong = state.dismissDirection == SwipeToDismissBoxValue.StartToEnd
            val toTrash = state.dismissDirection == SwipeToDismissBoxValue.EndToStart
            Row(
                Modifier.fillMaxSize().background(
                    when {
                        toSong -> colorScheme.primary
                        toTrash -> colorScheme.error
                        else -> Color.Transparent
                    },
                    RoundedCornerShape(DesignTokens.Radius.lg)
                ).padding(horizontal = DesignTokens.Rhythm.standard),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = if (toTrash) Arrangement.End else Arrangement.Start
            ) {
                if (toSong) Text("Send to Song", color = colorScheme.onPrimary, fontWeight = FontWeight.Medium)
                if (toTrash) Icon(Icons.Default.Delete, contentDescription = null, tint = colorScheme.onError)
            }
        }
    ) {
        LineRow(line, usedTitle, playing, onEdit, onPlay, onSend, onTrash)
    }
}

@Composable
private fun LineRow(
    line: OneLiner,
    usedTitle: String?,
    playing: Boolean,
    onEdit: () -> Unit,
    onPlay: () -> Unit,
    onSend: () -> Unit,
    onTrash: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val voiceOnly = line.text.isEmpty()
    val shape = RoundedCornerShape(DesignTokens.Radius.lg)
    Surface(
        modifier = Modifier.raisedSurface(SurfaceLevel.Raised, shape, topHighlight = true),
        shape = shape,
        color = Color.Transparent
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = DesignTokens.Rhythm.related, vertical = DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(
                Modifier.weight(1f)
                    .clickable(onClickLabel = "Edit the words", onClick = onEdit)
                    .semantics {
                        customActions = listOf(
                            androidx.compose.ui.semantics.CustomAccessibilityAction("Send to Song") { onSend(); true },
                            androidx.compose.ui.semantics.CustomAccessibilityAction("Move to Trash") { onTrash(); true }
                        )
                    },
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
            ) {
                Text(
                    if (voiceOnly) "Voice line" else line.text,
                    style = MaterialTheme.typography.bodyLarge,
                    fontStyle = if (voiceOnly) FontStyle.Italic else FontStyle.Normal,
                    color = if (line.usedInProjectId == null && !voiceOnly) colorScheme.onSurface else colorScheme.onSurfaceVariant
                )
                if (voiceOnly) {
                    Text("Transcribe or type the words first. Tap to add them.", fontSize = DesignTokens.Typography.caption, color = colorScheme.onSurfaceVariant)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
                    val meta = MaterialTheme.typography.labelMedium
                    Text(relativeDateText(line.createdAt), style = meta, color = colorScheme.onSurfaceVariant)
                    if (line.audioFileName != null) {
                        Icon(Icons.Default.Mic, contentDescription = null, tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(14.dp))
                        Text(VoiceMemoService.formatDuration(line.audioDurationMs), style = meta, color = colorScheme.onSurfaceVariant)
                    }
                    if (usedTitle != null) {
                        Text(
                            "In $usedTitle",
                            style = meta,
                            color = colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false)
                                .background(colorScheme.surfaceContainerHigh, CircleShape)
                                .padding(horizontal = DesignTokens.Spacing.sm, vertical = 1.dp)
                        )
                    }
                    Spacer(Modifier.weight(1f))
                    if (!voiceOnly) Text(line.prosodyBadge, style = meta, color = colorScheme.onSurfaceVariant, maxLines = 1)
                }
            }
            if (line.audioFileName != null) {
                IconButton(
                    onClick = onPlay,
                    modifier = Modifier.size(DesignTokens.Touch.minTarget).border(1.dp, colorScheme.outline, CircleShape)
                ) {
                    Icon(
                        if (playing) Icons.Default.Stop else Icons.Default.PlayArrow,
                        contentDescription = if (playing) "Stop take" else "Play take",
                        tint = if (playing) recordingAccentColor(MaterialTheme.colorScheme.isDarkScheme()) else colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

@Composable
private fun CaptureButtons(hand: DominantHand, recording: Boolean, onType: () -> Unit, onRecord: () -> Unit, modifier: Modifier = Modifier) {
    val colorScheme = MaterialTheme.colorScheme
    val record: @Composable () -> Unit = {
        Surface(
            onClick = onRecord,
            shape = RoundedCornerShape(DesignTokens.Radius.pill),
            // The action fill at rest, like UnBlock; the recording accent only while a line is recording.
            color = if (recording) recordingAccentColor(colorScheme.isDarkScheme()) else colorScheme.primary,
            contentColor = if (recording) colorScheme.background else colorScheme.onPrimary,
            modifier = Modifier.heightIn(min = DesignTokens.Rhythm.primary)
                .floatingChromeShadow(RoundedCornerShape(DesignTokens.Radius.pill))
                .semantics { contentDescription = "Record a one liner" }
        ) {
            Row(
                Modifier.padding(horizontal = DesignTokens.Rhythm.section),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
            ) {
                Icon(Icons.Default.Mic, contentDescription = null)
                Text("Record", fontWeight = FontWeight.SemiBold)
            }
        }
    }
    val type: @Composable () -> Unit = {
        Surface(
            onClick = onType,
            shape = CircleShape,
            color = colorScheme.surface,
            border = BorderStroke(1.dp, colorScheme.outline),
            modifier = Modifier.size(DesignTokens.Rhythm.primary)
                .floatingChromeShadow(CircleShape)
                .semantics { contentDescription = "Type a one liner" }
        ) {
            Box(contentAlignment = Alignment.Center) { Icon(Icons.Default.Keyboard, contentDescription = null) }
        }
    }
    // Physical order: the round Type button is always outermost at the writer's edge.
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Absolute.spacedBy(DesignTokens.Spacing.sm)) {
        if (hand == DominantHand.LEFT) { type(); record() } else { record(); type() }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun OneLinerCaptureSheet(
    session: OneLinerCaptureSession,
    microphoneBusy: Boolean,
    onStopMemo: (() -> Unit)?,
    pendingRoot: File,
    onSave: () -> Unit,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val colorScheme = MaterialTheme.colorScheme
    val scope = rememberCoroutineScope()
    val mode = session.mode
    val recorder = session.recorder
    val focusRequester = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    var fieldFocused by remember { mutableStateOf(false) }
    val keyboard = LocalSoftwareKeyboardController.current
    val windowInfo = LocalWindowInfo.current
    val imeVisible = rememberUpdatedState(WindowInsets.isImeVisible)
    // Words, take and errors live in the session (the ViewModel's), so a recreated activity keeps them.
    var text by session::text
    var saveError by session::saveError
    val saving = session.saving
    val isEdit = mode is CaptureMode.Edit
    val canRecord = !isEdit && !microphoneBusy
    val canSave = !saving && (text.isNotBlank() || (!isEdit && (recorder.takeFile != null || recorder.isRecording)))

    fun startTake() {
        recorder.start(File(pendingRoot, "${java.util.UUID.randomUUID()}.wav"), context.applicationContext) { started ->
            if (started) session.takeStarted()
            // The answer comes after the mic opens; a sheet recreated meanwhile has a new field.
            else runCatching { focusRequester.requestFocus() }
        }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) startTake() else {
            recorder.notice = "Microphone access is off. Type the line instead, or allow it in Settings."
            focusRequester.requestFocus()
        }
    }

    fun requestTake() {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) startTake()
        else permission.launch(Manifest.permission.RECORD_AUDIO)
    }

    // The save runs in the ViewModel (see OneLinerCaptures.save): the sheet only shows its state.
    fun save() = onSave()

    // Keyed by the take too, so a new take's first words land even when they match the last take's.
    LaunchedEffect(recorder.startedAt, recorder.transcript) { session.applyTranscript(recorder.transcript) }
    // Once the memo stops, its "stop it to record here" notice has done its job.
    LaunchedEffect(microphoneBusy) {
        if (!microphoneBusy && recorder.notice == OneLinerRecorder.MEMO_RECORDING_NOTICE) recorder.notice = null
    }
    // Leaving the app ends the take where it is, so the microphone never runs on in the background.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP && recorder.isStarting) recorder.stop()
            if (event == Lifecycle.Event.ON_STOP && recorder.isRecording && recorder.stop()) {
                recorder.notice = "Recording stopped when Writers Block went to the background. The take so far is kept."
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        // Only an explicit close discards the take (see OneLinerCaptures), never a disposal.
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    // Drawn in the activity window, not ModalBottomSheet's dialog window: there the IME inset
    // jumps after the keyboard settles, here adjustResize + edge-to-edge move it with the keyboard frame by frame.
    BackHandler(onBack = onDismiss)
    val sheetMillis = if (LocalAnimationsEnabled.current) DesignTokens.Motion.sheetPresentMillis else 0
    val presented = remember { MutableTransitionState(false).apply { targetState = true } }
    AnimatedVisibility(visibleState = presented, enter = EnterTransition.None, exit = ExitTransition.None) {
        Box(Modifier.fillMaxSize()) {
            Box(
                Modifier.fillMaxSize()
                    .animateEnterExit(enter = fadeIn(tween(sheetMillis)))
                    .background(BottomSheetDefaults.ScrimColor)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClickLabel = "Close",
                        onClick = onDismiss
                    )
                    .semantics { contentDescription = "Close one liner sheet" }
            )
            Surface(
                modifier = Modifier.align(Alignment.BottomCenter).statusBarsPadding()
                    .animateEnterExit(enter = slideInVertically(tween(sheetMillis, easing = DesignTokens.Motion.emphasizedEasing)) { it })
                    .widthIn(max = BottomSheetDefaults.SheetMaxWidth).fillMaxWidth()
                    .semantics { paneTitle = if (isEdit) "Edit one liner" else "New one liner" },
                shape = BottomSheetDefaults.ExpandedShape,
                color = BottomSheetDefaults.ContainerColor
            ) {
                Column(
                    Modifier.fillMaxWidth()
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                        .padding(top = DesignTokens.Rhythm.standard)
                        .padding(horizontal = DesignTokens.Rhythm.standard)
                        .padding(bottom = DesignTokens.Rhythm.related)
                        .testTag("oneLinerCaptureSheet"),
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
                ) {
                    Row(verticalAlignment = Alignment.Top) {
                        Column(Modifier.weight(1f)) {
                            Text(if (isEdit) "Edit one liner" else "New one liner", fontWeight = FontWeight.SemiBold, fontSize = DesignTokens.Typography.caption, color = colorScheme.onSurfaceVariant)
                            Text(
                                if (isEdit) "Change the words. A recorded take stays as it was." else "Lands in One Liners. Pick a song later, or never.",
                                fontSize = DesignTokens.Typography.caption,
                                color = colorScheme.onSurfaceVariant
                            )
                        }
                        // The sheet has no drag handle, so closing is a visible 48 dp control too.
                        IconButton(onClick = onDismiss, modifier = Modifier.size(DesignTokens.Touch.minTarget)) {
                            Icon(Icons.Default.Close, contentDescription = "Close")
                        }
                    }
                    TextField(
                        value = text,
                        onValueChange = { text = it; saveError = null },
                        placeholder = { Text("Say it or type it") },
                        textStyle = MaterialTheme.typography.headlineSmall,
                        minLines = 2,
                        maxLines = 6,
                        colors = TextFieldDefaults.colors(
                            focusedContainerColor = Color.Transparent,
                            unfocusedContainerColor = Color.Transparent,
                            focusedIndicatorColor = colorScheme.outline,
                            unfocusedIndicatorColor = colorScheme.outline
                        ),
                        modifier = Modifier.fillMaxWidth().focusRequester(focusRequester)
                            .onFocusChanged { fieldFocused = it.isFocused }
                            .testTag("oneLinerField")
                    )
                    LaunchedEffect(session) {
                        // Start only once, after the animated sheet has attached its field.
                        if (session.opened) return@LaunchedEffect
                        snapshotFlow { windowInfo.isWindowFocused }.first { it }
                        session.opened = true
                        if (mode is CaptureMode.Record && !microphoneBusy && recorder.takeFile == null) {
                            requestTake()
                        } else {
                            if (mode is CaptureMode.Record && microphoneBusy) {
                                recorder.notice = OneLinerRecorder.MEMO_RECORDING_NOTICE
                            }
                            focusRequester.requestFocus()
                            // The input session may take a frame to attach on entry.
                            repeat(3) {
                                if (imeVisible.value) return@LaunchedEffect
                                keyboard?.show()
                                delay(100)
                            }
                        }
                    }
                    if (recorder.isRecording) RecordingRow(recorder)
                    if (showsStoppedTake(isEdit, recorder.isRecording, recorder.takeFile != null)) {
                        TakeRow(recorder.takeDurationMs, enabled = !saving, onDiscard = session::discardTake)
                    }
                    (saveError ?: recorder.notice)?.let { notice ->
                        Text(
                            notice,
                            fontSize = DesignTokens.Typography.caption,
                            color = if (saveError != null) colorScheme.error else colorScheme.onSurfaceVariant
                        )
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
                        RoundButton(if (fieldFocused) "Hide keyboard" else "Switch to keyboard", onClick = {
                            if (fieldFocused) focusManager.clearFocus() else focusRequester.requestFocus()
                        }) { Icon(Icons.Default.Keyboard, contentDescription = null) }
                        val accent = recordingAccentColor(colorScheme.isDarkScheme())
                        if (recorder.isRecording) {
                            RoundButton("Stop recording", border = accent, onClick = { recorder.stop() }) {
                                Box(Modifier.size(18.dp).background(accent, RoundedCornerShape(4.dp)))
                            }
                        } else if (recorder.takeFile == null && canRecord) {
                            RoundButton("Record", onClick = ::requestTake) { Icon(Icons.Default.Mic, contentDescription = null) }
                        } else if (!isEdit && recorder.takeFile == null && onStopMemo != null) {
                            RoundButton("Stop voice memo", border = accent, onClick = onStopMemo) {
                                Box(Modifier.size(18.dp).background(accent, RoundedCornerShape(4.dp)))
                            }
                        }
                        Spacer(Modifier.weight(1f))
                        Surface(
                            onClick = ::save,
                            enabled = canSave,
                            shape = RoundedCornerShape(DesignTokens.Radius.pill),
                            color = colorScheme.primary.copy(alpha = if (canSave) 1f else 0.4f),
                            contentColor = colorScheme.onPrimary,
                            modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget)
                        ) {
                            Box(Modifier.padding(horizontal = DesignTokens.Rhythm.section, vertical = DesignTokens.Rhythm.related), contentAlignment = Alignment.Center) {
                                Text("Save", fontWeight = FontWeight.SemiBold)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RoundButton(label: String, onClick: () -> Unit, border: Color = MaterialTheme.colorScheme.outline, content: @Composable () -> Unit) {
    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = MaterialTheme.colorScheme.surface,
        border = BorderStroke(1.dp, border),
        modifier = Modifier.size(DesignTokens.Touch.minTarget).semantics { contentDescription = label }
    ) {
        Box(contentAlignment = Alignment.Center) { content() }
    }
}

@Composable
private fun RecordingRow(recorder: OneLinerRecorder) {
    val colorScheme = MaterialTheme.colorScheme
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(recorder.startedAt) {
        while (true) { now = System.currentTimeMillis(); delay(1_000) }
    }
    val elapsed = now - (recorder.startedAt ?: now)
    Row(
        Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "Recording, listening" },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
    ) {
        Box(Modifier.size(8.dp).background(recordingAccentColor(colorScheme.isDarkScheme()), CircleShape))
        Text(VoiceMemoService.formatDuration(elapsed), style = MaterialTheme.typography.labelMedium, color = colorScheme.onSurfaceVariant)
        Row(Modifier.weight(1f).height(34.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            recorder.levels.forEach { level ->
                Box(Modifier.width(3.dp).height((level * 34).coerceAtLeast(5f).dp).background(colorScheme.outline, CircleShape))
            }
        }
        Text("Listening", fontSize = DesignTokens.Typography.caption, color = colorScheme.onSurfaceVariant)
    }
}

/** A new capture's stopped take: its length and a way to drop it. Edit keeps its take as it was. */
internal fun showsStoppedTake(isEdit: Boolean, isRecording: Boolean, hasTake: Boolean): Boolean =
    !isEdit && !isRecording && hasTake

@Composable
private fun TakeRow(durationMs: Long, enabled: Boolean, onDiscard: () -> Unit) {
    val colorScheme = MaterialTheme.colorScheme
    val duration = VoiceMemoService.formatDuration(durationMs)
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
    ) {
        Row(
            Modifier.weight(1f).clearAndSetSemantics { contentDescription = "Take recorded, $duration" },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)
        ) {
            Icon(Icons.Default.GraphicEq, contentDescription = null, tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(18.dp))
            Text(duration, style = MaterialTheme.typography.labelMedium, color = colorScheme.onSurfaceVariant)
            Text("Take", fontSize = DesignTokens.Typography.caption, color = colorScheme.onSurfaceVariant)
        }
        TextButton(onClick = onDiscard, enabled = enabled, modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget)) {
            Text("Discard take")
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SongPickerSheet(
    projects: List<SongProject>,
    isOpenInEditor: (SongProject) -> Boolean,
    onPick: (SongProject) -> Unit,
    onDismiss: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    ModalBottomSheet(onDismissRequest = onDismiss, modifier = Modifier.statusBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = DesignTokens.Rhythm.standard), verticalAlignment = Alignment.CenterVertically) {
            Text("Send to Song", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            TextButton(onClick = onDismiss) { Text("Cancel") }
        }
        LazyColumn(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = DesignTokens.Rhythm.standard, vertical = DesignTokens.Spacing.sm)) {
            if (projects.isEmpty()) item {
                Text("No songs yet. Create one from the songs drawer first.", color = colorScheme.onSurfaceVariant)
            }
            items(projects, key = { it.id }) { project ->
                Column(
                    Modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget)
                        .clickable { onPick(project) }
                        .padding(vertical = DesignTokens.Spacing.sm)
                ) {
                    Text(project.title.ifEmpty { "Untitled Song" }, style = MaterialTheme.typography.titleMedium)
                    Text(
                        if (isOpenInEditor(project)) "Open now · goes in at the cursor" else "Goes in as the last line",
                        fontSize = DesignTokens.Typography.caption,
                        color = colorScheme.onSurfaceVariant
                    )
                }
            }
        }
    }
}

/** "Just now", "5 min. ago", "Yesterday", "Oct 14". */
private fun relativeDateText(createdAt: Long, now: Long = System.currentTimeMillis()): String =
    if (now - createdAt < DateUtils.MINUTE_IN_MILLIS) "Just now"
    else DateUtils.getRelativeTimeSpanString(createdAt, now, DateUtils.MINUTE_IN_MILLIS, DateUtils.FORMAT_ABBREV_RELATIVE).toString()

private fun androidx.compose.material3.ColorScheme.isDarkScheme(): Boolean = background.luminance() < 0.5f
