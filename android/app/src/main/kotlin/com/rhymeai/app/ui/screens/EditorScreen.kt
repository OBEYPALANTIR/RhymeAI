package com.rhymeai.app.ui.screens

import androidx.compose.foundation.layout.RowScope
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.ui.navigation.OneLinerAction
import android.Manifest
import android.content.pm.PackageManager
import com.rhymeai.app.BuildConfig
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.calculateTargetValue
import androidx.compose.animation.rememberSplineBasedDecay
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.updateTransition
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.FormatQuote
import androidx.compose.material.icons.filled.IosShare
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Settings
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.ripple
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.collectLatest
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Alignment
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.zIndex
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.input.pointer.util.addPointerInputChange
import androidx.compose.ui.layout.onSizeChanged
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.SemanticsPropertyKey
import androidx.compose.ui.semantics.SemanticsPropertyReceiver
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import com.rhymeai.app.ui.components.SongRecordingsDialog
import com.rhymeai.app.R
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.sp
import com.rhymeai.app.MainViewModel
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.service.VoiceMemoSession
import com.rhymeai.app.ScriptedSuggestionStream
import com.rhymeai.app.SaveStatus
import com.rhymeai.app.data.model.ExportFormat
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.ui.components.AssistantPanel
import com.rhymeai.app.ui.components.ExportSheet
import com.rhymeai.app.ui.components.EditorUndoRedoControls
import com.rhymeai.app.ui.components.FrostedChromePillSurface
import com.rhymeai.app.ui.components.FrostedTopBarContainer
import com.rhymeai.app.ui.components.KeyboardSafeActionArea
import com.rhymeai.app.ui.components.RewriteChipBar
import com.rhymeai.app.ui.components.chromeEdge
import com.rhymeai.app.ui.components.chromeEdgePadding
import com.rhymeai.app.ui.components.chromeTextAlign
import com.rhymeai.app.ui.components.chromeSide
import com.rhymeai.app.ui.components.rememberAnalysisText
import com.rhymeai.app.ui.components.lyricAnalysisTransformation
import com.rhymeai.app.ui.components.WordInspectorSheet
import com.rhymeai.app.ui.components.analyzeSyllableUnderlines
import com.rhymeai.app.ui.components.colorSyllableUnderlines
import com.rhymeai.app.ui.components.rememberSyllableUnderlineMotion
import com.rhymeai.app.ui.components.LocalImeBottom
import com.rhymeai.app.ui.components.bottomSafeActionPadding
import com.rhymeai.app.ui.components.keyboardAwareBottomPadding
import com.rhymeai.app.ui.components.navigationBarBottomPadding
import com.rhymeai.app.ui.components.syllableUnderlines
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.recordingAccentColor
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.floatingChromeShadow
import com.rhymeai.app.ui.theme.LocalLyricSelectionBackground
import com.rhymeai.app.ui.motion.LightRecordingVoiceBeamOptions
import com.rhymeai.app.ui.motion.RecordingVoiceBeamOptions
import com.rhymeai.app.ui.motion.OffsetMotionState
import com.rhymeai.app.ui.motion.PunchUpPlasmaMath
import com.rhymeai.app.ui.motion.RewriteHighlightColors
import com.rhymeai.app.ui.motion.RewriteHighlightState
import com.rhymeai.app.ui.motion.VoiceBeamOverlay
import com.rhymeai.app.ui.motion.rememberRewriteGradientFloorProgress
import com.rhymeai.app.ui.motion.rememberPunchUpPlasmaFrame
import com.rhymeai.app.ui.motion.rememberPunchUpPlasmaPhase
import com.rhymeai.app.ui.motion.rewriteLoadingHighlight
import com.rhymeai.app.ui.motion.rememberPressScale
import com.rhymeai.app.util.SectionMap
import com.rhymeai.app.util.SyllableCounter
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

internal data class LyricStatsSnapshot(
    val wordCount: Int,
    val syllableCount: Int
)

/**
 * The header counter for the text on screen; never a stale or empty value between edits. Lines
 * come from the shared per-line memo, so a keystroke re-counts only the line it changed.
 */
internal fun lyricStatsFor(lyrics: String): LyricStatsSnapshot {
    var words = 0
    var syllables = 0
    SyllableCounter.forEachLyricLine(lyrics) { _, line ->
        words += line.words
        syllables += line.syllables
    }
    return LyricStatsSnapshot(wordCount = words, syllableCount = syllables)
}

private const val FAKE_RECORDING_EXTRA = "com.rhymeai.app.FAKE_RECORDING"
/** Debug QA only: the 0..1 mic level a fake recording reports (default 0.55). */
private const val FAKE_RECORDING_LEVEL_EXTRA = "com.rhymeai.app.FAKE_RECORDING_LEVEL"

internal fun compactEditorStats(wordCount: Int, syllableCount: Int): String =
    "${wordCount}w · ${syllableCount}s"

// Keep motion mounted through edits with no remaining word spans, so deletions can fade.
internal fun syllableUnderlinesActive(
    focusMode: Boolean, syllables: Boolean, rhymes: Boolean, lyrics: String, rewriting: Boolean
): Boolean = !focusMode && syllables && rhymes && lyrics.isNotEmpty() && !rewriting

internal fun historyControlsVisible(
    editorActionsVisible: Boolean,
    isRecording: Boolean
): Boolean = editorActionsVisible && !isRecording

/**
 * Overlays that leave the lyric selection alone: the Song Notebook offers "Keep selected lyrics",
 * One Liners can open from the tile, widget or a link over an in-flight rewrite whose context includes it,
 * and AI setup opened by "Set up model" returns the writer to the selection they wanted to rewrite.
 */
internal fun modalKeepsRewriteSelection(songNotebookOpen: Boolean, oneLinersOpen: Boolean, aiSetupOpen: Boolean): Boolean =
    songNotebookOpen || oneLinersOpen || aiSetupOpen

/** Opacity of the writing column while a newly opened song settles in; 1 at rest. */
internal val EditorOpenSettleAlpha = SemanticsPropertyKey<Float>("EditorOpenSettleAlpha")
private var SemanticsPropertyReceiver.editorOpenSettleAlpha by EditorOpenSettleAlpha

/** Opacity of the Use-line insertion highlight; 0 once the ink has dried. */
internal val EditorInsertionHighlightAlpha = SemanticsPropertyKey<Float>("EditorInsertionHighlightAlpha")
private var SemanticsPropertyReceiver.editorInsertionHighlightAlpha by EditorInsertionHighlightAlpha

/**
 * Song-open settle bookkeeping. Plain fields, written in the composition that first sees a new
 * [MainViewModel.openRevision], so the first frame of the new song is already at alpha 0.
 */
private class SongOpenSettle(var revision: Int) {
    var fadeRequest = 0
    var startedRequest = 0
}

@Composable
private fun rememberExportDocumentLauncher(
    format: ExportFormat,
    onExportUriSelected: (android.net.Uri?) -> Unit
) = rememberLauncherForActivityResult(
    contract = ActivityResultContracts.CreateDocument(format.mimeType),
    onResult = onExportUriSelected
)

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun EditorScreen(viewModel: MainViewModel, onNavigateToStart: () -> Unit = {}) {
    var recordingsProjectId by rememberSaveable(viewModel.recordingEditorRevision) { mutableStateOf<String?>(null) }
    var showBottomSheet by remember(viewModel.recordingEditorRevision) { mutableStateOf(false) }
    var lyricsFocused by remember { mutableStateOf(false) }
    var lyricsTextLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
    var titleHeightPx by remember { mutableIntStateOf(0) }
    var metadataHeightPx by remember { mutableIntStateOf(0) }
    var songActionsExpanded by remember(viewModel.recordingEditorRevision) { mutableStateOf(false) }
    var sectionMenuExpanded by remember(viewModel.recordingEditorRevision) { mutableStateOf(false) }
    var focusMode by rememberSaveable(viewModel.recordingEditorRevision) { mutableStateOf(false) }
    var highlightedInsertionId by remember { mutableStateOf<Long?>(null) }

    val colorScheme = MaterialTheme.colorScheme
    val animationsEnabled = LocalAnimationsEnabled.current
    val configuration = LocalConfiguration.current
    val density = LocalDensity.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()
    var micBusy by remember { mutableStateOf(false) }
    val snackbarHostState = remember { SnackbarHostState() }
    var recordingSnackbarJob by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    LaunchedEffect(
        viewModel.voiceMemoOtherSongTitle,
        viewModel.voiceMemoService.isRecording,
        viewModel.voiceMemoService.recordingProjectId
    ) {
        if (
            viewModel.voiceMemoOtherSongTitle == null ||
            !viewModel.voiceMemoService.isRecording ||
            viewModel.voiceMemoService.recordingProjectId == null
        ) {
            recordingSnackbarJob?.cancel()
            recordingSnackbarJob = null
        }
    }
    val insertionSnackbarHostState = remember { SnackbarHostState() }

    // Song-open settle: while the view model fetches another song (openingSong) the writing column
    // fades out on the dismiss tier; when the new song's state lands (openRevision) it fades in on
    // the state tier. Opacity only; the restored cursor and scroll are already underneath.
    val songSettle = remember { SongOpenSettle(viewModel.openRevision) }
    val songColumnAlpha = remember { Animatable(1f) }
    val openingSong = viewModel.openingSong
    LaunchedEffect(openingSong) {
        if (!animationsEnabled) return@LaunchedEffect
        if (openingSong) {
            songColumnAlpha.animateTo(0f, tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing))
        } else if (songSettle.fadeRequest == songSettle.startedRequest && songColumnAlpha.value < 1f) {
            // The open ended without a new song (it failed); bring the column back.
            songColumnAlpha.animateTo(1f, tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing))
        }
    }
    val openRevision = viewModel.openRevision
    if (songSettle.revision != openRevision) {
        songSettle.revision = openRevision
        if (animationsEnabled) songSettle.fadeRequest++
    }
    LaunchedEffect(songSettle.fadeRequest) {
        if (songSettle.fadeRequest == 0) return@LaunchedEffect
        songColumnAlpha.snapTo(0f)
        songSettle.startedRequest = songSettle.fadeRequest
        songColumnAlpha.animateTo(1f, tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing))
    }
    // Animations removed mid-flight: settle at the visible state at once.
    LaunchedEffect(animationsEnabled) {
        if (!animationsEnabled) {
            songSettle.startedRequest = songSettle.fadeRequest
            songColumnAlpha.snapTo(1f)
        }
    }

    // New Song: the caret is already in the title once the blank page is up, for that open only.
    val titleFocusRequester = remember { FocusRequester() }
    val keyboardController = LocalSoftwareKeyboardController.current
    var newSongFocusedRevision by rememberSaveable { mutableIntStateOf(-1) }
    LaunchedEffect(openRevision, viewModel.showProjectsDialog) {
        if (openRevision != viewModel.newSongOpenRevision || openRevision == newSongFocusedRevision || viewModel.showProjectsDialog) return@LaunchedEffect
        newSongFocusedRevision = openRevision
        titleFocusRequester.requestFocus()
        keyboardController?.show()
    }

    val fullSheetHeightPx = with(density) { configuration.screenHeightDp.dp.toPx() }
    // Tablets (>= 760dp) show the Assistant as an inline side column beside the lyrics (iPadOS).
    val assistantColumnWidth = assistantSideColumnWidth(configuration.screenWidthDp.dp)
    val assistantColumnWidthPx = assistantColumnWidth?.let { with(density) { it.toPx() } }
    val assistantSheetHandleHeightPx = with(density) { DesignTokens.Sheet.handleArea.toPx() }
    val assistantSheetCloseThresholdPx =
        ((fullSheetHeightPx - assistantSheetHandleHeightPx).coerceAtLeast(0f)) * 0.5f
    // A medium downward flick dismisses short of halfway; the half-travel projection alone needs ~1,380 dp/s (Material sheets use 125 dp/s).
    val assistantSheetDismissVelocityPx = with(density) { 450.dp.toPx() }
    val assistantSheetOffset = remember(scope) { OffsetMotionState(scope) }
    val assistantSheetDecay = rememberSplineBasedDecay<Float>()
    val keyboardVisible = WindowInsets.ime.getBottom(density) > 0
    var pendingAssistantSheet by remember(viewModel.recordingEditorRevision) { mutableStateOf(false) }
    var rewriteBarHeightPx by remember { mutableIntStateOf(0) }

    val insertion = viewModel.suggestionInsertion
    LaunchedEffect(insertion?.id, showBottomSheet, pendingAssistantSheet) {
        if (insertion == null || showBottomSheet || pendingAssistantSheet) return@LaunchedEffect
        val result = insertionSnackbarHostState.showSnackbar("Line added", actionLabel = "Undo", withDismissAction = true, duration = SnackbarDuration.Short)
        if (result == SnackbarResult.ActionPerformed) viewModel.undoSuggestionInsertion(insertion.id)
        else viewModel.dismissSuggestionInsertion(insertion.id)
    }
    val insertionHighlightAlpha = remember { Animatable(0f) }
    val liveAnimationsEnabled by rememberUpdatedState(animationsEnabled)
    LaunchedEffect(insertion?.id, showBottomSheet, pendingAssistantSheet) {
        highlightedInsertionId = null
        insertionHighlightAlpha.snapTo(0f)
        if (insertion == null || showBottomSheet || pendingAssistantSheet) return@LaunchedEffect
        highlightedInsertionId = insertion.id
        insertionHighlightAlpha.snapTo(1f)
        delay(2_000)
        // The mark dries into the page on the settle spring instead of switching off; animations
        // removed before or during the drying clear it at once, without restarting the hold.
        if (liveAnimationsEnabled) {
            coroutineScope {
                val drying = launch { insertionHighlightAlpha.animateTo(0f, DesignTokens.Motion.settleSpring()) }
                val removed = launch {
                    snapshotFlow { liveAnimationsEnabled }.first { !it }
                    drying.cancel()
                }
                drying.join()
                removed.cancel()
            }
        }
        insertionHighlightAlpha.snapTo(0f)
        highlightedInsertionId = null
    }

    fun beginAssistantSheetPresentation() {
        assistantSheetOffset.snapTo(if (animationsEnabled) fullSheetHeightPx else 0f)
        showBottomSheet = true
        assistantSheetOffset.animateTo(
            target = 0f,
            animationSpec = tween(
                durationMillis = DesignTokens.Motion.sheetPresentMillis,
                easing = DesignTokens.Motion.emphasizedEasing
            ),
            animationsEnabled = animationsEnabled
        )
    }

    LaunchedEffect(pendingAssistantSheet, keyboardVisible) {
        if (pendingAssistantSheet && !keyboardVisible) {
            beginAssistantSheetPresentation()
            pendingAssistantSheet = false
        }
    }

    fun dismissAssistantSheet() {
        pendingAssistantSheet = false
        if (!showBottomSheet) {
            assistantSheetOffset.snapTo(0f)
            return
        }

        assistantSheetOffset.animateTo(
            target = fullSheetHeightPx,
            animationSpec = tween(
                durationMillis = DesignTokens.Motion.dismissMillis,
                easing = DesignTokens.Motion.exitEasing
            ),
            animationsEnabled = animationsEnabled
        ) {
            showBottomSheet = false
            assistantSheetOffset.snapTo(0f)
        }
    }

    fun settleAssistantSheetDrag(velocity: Float) {
        // Like iOS predictedEndTranslation: a downward fling dismisses even when released short of the threshold.
        val projectedOffset = assistantSheetDecay.calculateTargetValue(assistantSheetOffset.value, velocity)
        val dismiss = velocity >= assistantSheetDismissVelocityPx ||
            assistantSheetOffset.value >= assistantSheetCloseThresholdPx ||
            projectedOffset >= assistantSheetCloseThresholdPx
        // Both outcomes start from the finger's velocity, so a dismissing fling does not stall at release.
        assistantSheetOffset.animateTo(
            target = if (dismiss) fullSheetHeightPx else 0f,
            animationSpec = DesignTokens.Motion.settleSpring(visibilityThreshold = 0.5f),
            animationsEnabled = animationsEnabled,
            initialVelocity = velocity,
            stopAtTarget = dismiss
        ) {
            if (dismiss) {
                showBottomSheet = false
                assistantSheetOffset.snapTo(0f)
            }
        }
    }

    fun openAssistantSheet() {
        // Inline beside the lyrics, the keyboard can stay up.
        if (keyboardVisible && assistantColumnWidth == null) {
            focusManager.clearFocus(force = true)
            pendingAssistantSheet = true
        } else {
            beginAssistantSheetPresentation()
        }
    }

    BackHandler(enabled = showBottomSheet || pendingAssistantSheet) {
        dismissAssistantSheet()
    }

    val context = LocalContext.current
    val voiceMemoRecordFailed = stringResource(R.string.voice_memo_record_failed)
    val voiceMemoPermissionDenied = stringResource(R.string.voice_memo_permission_denied)
    val voiceMemoFinishFailed = stringResource(R.string.voice_memo_finish_failed)
    val voiceMemoSaveFailed = stringResource(R.string.voice_memo_save_failed)
    val voiceMemoRetry = stringResource(R.string.voice_memo_retry)
    val txtLauncher = rememberExportDocumentLauncher(ExportFormat.TXT, viewModel::finishSongExport)
    val jsonLauncher = rememberExportDocumentLauncher(ExportFormat.JSON, viewModel::finishSongExport)
    val pdfLauncher = rememberExportDocumentLauncher(ExportFormat.PDF, viewModel::finishSongExport)
    val lrcLauncher = rememberExportDocumentLauncher(ExportFormat.LRC, viewModel::finishSongExport)

    // Android 13+: the notification that keeps Stop at hand while a memo records in the background.
    // Asked once per launch at the first memo; recording never waits for it or needs it.
    val notificationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted -> if (granted) com.rhymeai.app.service.VoiceMemoRecordingService.refresh() }

    fun askToShowRecordingNotification() {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.TIRAMISU) return
        if (viewModel.recordingNotificationAsked) return
        viewModel.recordingNotificationAsked = true
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    // Runtime RECORD_AUDIO permission for the mic FAB — grants lead straight to recording start.
    val audioPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            if (!micBusy) {
                micBusy = true
                scope.launch {
                    try {
                        runCatching {
                            val projectId = viewModel.ensureProjectForRecording()
                            viewModel.voiceMemoService.startRecording(projectId)
                        }
                            .onSuccess { askToShowRecordingNotification() }
                            .onFailure {
                                snackbarHostState.showSnackbar(
                                    voiceMemoRecordFailed
                                )
                            }
                    } finally {
                        micBusy = false
                    }
                }
            }
        } else {
            scope.launch { snackbarHostState.showSnackbar(voiceMemoPermissionDenied) }
        }
    }

    // A take the recorder did not finish is never saved; a finished take whose record
    // could not be written stays in staging and Retry saves it (A22/A24).
    suspend fun reportRecordingFailure(error: Exception) {
        if (error is com.rhymeai.app.service.VoiceMemoService.RecordingNotFinishedException) {
            snackbarHostState.showSnackbar(voiceMemoFinishFailed)
            return
        }
        val retry = snackbarHostState.showSnackbar(
            voiceMemoSaveFailed,
            actionLabel = voiceMemoRetry,
            withDismissAction = true,
            duration = SnackbarDuration.Long
        ) == SnackbarResult.ActionPerformed
        val projectId = (error as? com.rhymeai.app.service.VoiceMemoService.RecordingNotSavedException)?.projectId
        if (!retry || projectId == null) return
        try {
            viewModel.voiceMemoService.retryWaitingTakes(projectId)
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (again: Exception) {
            reportRecordingFailure(again)
        }
    }

    // Called when the mic FAB is tapped while not recording. Checks permission then
    // starts recording immediately — no sheet involved.
    fun onMicFabTap() {
        val hasPerm = ContextCompat.checkSelfPermission(
            context, Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPerm) {
            if (micBusy) return
            micBusy = true
            scope.launch {
                try {
                    runCatching {
                        val projectId = viewModel.ensureProjectForRecording()
                        viewModel.voiceMemoService.startRecording(projectId)
                    }
                        .onSuccess { askToShowRecordingNotification() }
                        .onFailure {
                            snackbarHostState.showSnackbar(
                                voiceMemoRecordFailed
                            )
                        }
                } finally {
                    micBusy = false
                }
            }
        } else {
            audioPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    fun launchExport(format: ExportFormat) {
        val project = viewModel.prepareSongExport(format)
        val safeTitle = project.title
            .replace(Regex("[^A-Za-z0-9_\\- ]"), "")
            .trim()
            .ifEmpty { "Untitled" }
        val filename = "$safeTitle.${format.extension}"
        when (format) {
            ExportFormat.TXT -> txtLauncher.launch(filename)
            ExportFormat.JSON -> jsonLauncher.launch(filename)
            ExportFormat.PDF -> pdfLauncher.launch(filename)
            ExportFormat.LRC -> lrcLauncher.launch(filename)
        }
        viewModel.showExportSheet = false
    }

    val modalOpen = recordingsProjectId != null || viewModel.showSongNotebook || viewModel.showSettingsDialog ||
        viewModel.showProjectsDialog ||
        viewModel.showOneLiners ||
        viewModel.showExportSheet ||
        viewModel.showInspector
    val rewriteReviewVisible = viewModel.hasActiveRewrite &&
        !showBottomSheet &&
        !pendingAssistantSheet &&
        !modalOpen
    val pendingRewriteRange = viewModel.pendingRewriteRange
    val selection = viewModel.lyricsFieldValue.selection
    val singleWordSelection = viewModel.singleWordSelection
    // Any selection raises the rewrite/punch-up chip. A single-word selection
    // additionally exposes a look-up button into the Word Inspector; the chip
    // itself is the same. showInspector is folded into showBottomSheet, so the
    // chip yields while the inspector sheet is open.
    val rewriteVisible = !focusMode && pendingRewriteRange != null &&
        !showBottomSheet &&
        !pendingAssistantSheet &&
        !modalOpen &&
        !viewModel.hasActiveRewrite
    val activeEditorText = if (viewModel.hasActiveRewrite) {
        viewModel.inlineRewriteText
    } else {
        viewModel.lyrics
    }
    val activeEditorRange = if (viewModel.hasActiveRewrite) {
        viewModel.inlineRewriteRange ?: TextRange(viewModel.cursorPosition, viewModel.cursorPosition)
    } else {
        pendingRewriteRange ?: selection
    }

    LaunchedEffect(showBottomSheet, pendingAssistantSheet, modalOpen) {
        if (showBottomSheet || pendingAssistantSheet || modalOpen) {
            if (!modalKeepsRewriteSelection(viewModel.showSongNotebook, viewModel.showOneLiners, viewModel.settingsOpensAiSetup)) {
                viewModel.clearPendingRewriteSelection()
            }
            if (modalOpen) {
                focusManager.clearFocus(force = true)
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .appWritingSurface()
    ) {
        // The rewrite chip bar takes the floating actions' place, so they leave the screen and
        // the accessibility tree until the selection is gone.
        val memoService = viewModel.voiceMemoService
        val fabRowVisible = (!memoService.isRecording || LocalWindowInfo.current.isWindowFocused) &&
            !viewModel.showStartMenu && !songActionsExpanded && !sectionMenuExpanded &&
            !viewModel.showTemplatesDialog && viewModel.cloudAISharingRequest == null &&
            viewModel.visibleRestoreOffer == null && viewModel.persistenceError == null &&
            !focusMode && !showBottomSheet && !pendingAssistantSheet && !modalOpen &&
            !viewModel.hasActiveRewrite && !rewriteVisible
        val floatingChromeVisible = fabRowVisible
        val rewriteSurfaceHeight = with(density) { rewriteBarHeightPx.toDp() }
        LaunchedEffect(memoService) {
            val activity = context as? android.app.Activity
            if ((BuildConfig.DEBUG || BuildConfig.BENCHMARK) &&
                activity?.intent?.getBooleanExtra(FAKE_RECORDING_EXTRA, false) == true
            ) {
                memoService.seedRecordingForTesting(
                    level = activity.intent.getFloatExtra(FAKE_RECORDING_LEVEL_EXTRA, 0.55f)
                )
            }
        }
        // Debug builds only: UI tests and emulator QA can answer Suggest Next
        // Line from a scripted stream (see ScriptedSuggestionStream).
        LaunchedEffect(viewModel) {
            if (!BuildConfig.DEBUG) return@LaunchedEffect
            val intent = (context as? android.app.Activity)?.intent ?: return@LaunchedEffect
            if (intent.getBooleanExtra(ScriptedSuggestionStream.EXTRA, false)) {
                viewModel.enableScriptedSuggestionsForTesting(ScriptedSuggestionStream.fromIntent(intent))
            }
        }
        FrostedTopBarContainer(
            modifier = Modifier
                .fillMaxSize()
                .then(
                    when {
                        // The side column sits beside the lyrics, which stay readable and editable.
                        assistantColumnWidth != null && showBottomSheet -> Modifier.padding(end = assistantColumnWidth)
                        showBottomSheet || pendingAssistantSheet -> Modifier.clearAndSetSemantics { }
                        else -> Modifier
                    }
                ),
            topBar = {
            // Top bar — always visible
            TopAppBar(
                navigationIcon = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = { viewModel.showProjectsDialog = true }) {
                            Icon(
                                Icons.Default.Menu,
                                contentDescription = stringResource(R.string.editor_open_songs_drawer),
                                tint = colorScheme.onSurfaceVariant
                            )
                        }
                        if (
                            historyControlsVisible(
                                editorActionsVisible = !showBottomSheet && !pendingAssistantSheet && !modalOpen && !viewModel.hasActiveRewrite,
                                isRecording = VoiceMemoSession.isRecordingHere(memoService.isRecording, viewModel.voiceMemoOtherSongTitle)
                            )
                        ) {
                            EditorUndoRedoControls(
                                canUndo = viewModel.canUndoLyrics,
                                canRedo = viewModel.canRedoLyrics,
                                undoContentDescription = stringResource(R.string.editor_undo),
                                redoContentDescription = stringResource(R.string.editor_redo),
                                onUndo = viewModel::undoLyrics,
                                onRedo = viewModel::redoLyrics
                            )
                        }
                    }
                },
                title = {
                    val savingLabel = stringResource(R.string.editor_saving)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
                    ) {
                        when (viewModel.saveStatus) {
                            SaveStatus.SAVING -> CircularProgressIndicator(
                                modifier = Modifier
                                    .size(DesignTokens.Indicator.spinnerSm)
                                    .semantics { contentDescription = savingLabel },
                                strokeWidth = DesignTokens.EditorChrome.saveStatusStrokeWidth,
                                color = colorScheme.onSurfaceVariant
                            )
                            SaveStatus.SAVED -> if (animationsEnabled) {
                                SavedFlourish(
                                    contentDescription = stringResource(R.string.editor_saved),
                                    modifier = Modifier.size(DesignTokens.Indicator.spinnerSm)
                                )
                            } else {
                                Icon(
                                    Icons.Default.Check,
                                    contentDescription = stringResource(R.string.editor_saved),
                                    tint = colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(DesignTokens.Indicator.spinnerSm)
                                )
                            }
                            // Stays until a save of the open words commits; the dialog explains it once.
                            SaveStatus.FAILED -> SaveFailedRetryButton(onRetry = viewModel::retrySave)
                            else -> {}
                        }
                    }
                },
                actions = {
                    // Below a standard phone width the bar cannot fit another action beside the save
                    // indicator, so One Liners moves into Song actions there.
                    val oneLinersInBar = configuration.screenWidthDp >= 360
                    val writingToolsAlpha by animateFloatAsState(
                        targetValue = if (focusMode) 0f else 1f,
                        animationSpec = if (animationsEnabled) {
                            tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing)
                        } else snap(),
                        label = "focusWritingTools"
                    )
                    val writingToolVisibility = Modifier
                        .graphicsLayer { alpha = writingToolsAlpha }
                        .then(if (focusMode) Modifier.clearAndSetSemantics { } else Modifier)
                    if (oneLinersInBar) IconButton(
                        onClick = { viewModel.requestOneLinerAction(OneLinerAction.OPEN) },
                        enabled = !focusMode && !viewModel.hasActiveRewrite,
                        modifier = writingToolVisibility.then(if (focusMode) Modifier else Modifier.testTag("oneLinersButton"))
                    ) {
                        Icon(
                            imageVector = Icons.Default.FormatQuote,
                            contentDescription = stringResource(R.string.editor_open_one_liners),
                            tint = colorScheme.onSurfaceVariant
                        )
                    }
                    Box {
                        IconButton(
                            onClick = { songActionsExpanded = true },
                            enabled = !focusMode && !viewModel.hasActiveRewrite,
                            modifier = writingToolVisibility.then(if (focusMode) Modifier else Modifier.testTag("songActionsMenuButton"))
                        ) {
                            Icon(
                                imageVector = Icons.Default.MoreVert,
                                contentDescription = stringResource(R.string.editor_song_actions),
                                tint = colorScheme.onSurfaceVariant
                            )
                        }
                        DropdownMenu(
                            expanded = songActionsExpanded,
                            onDismissRequest = { songActionsExpanded = false }
                        ) {
                            if (!oneLinersInBar) {
                                DropdownMenuItem(
                                    text = { Text(stringResource(R.string.editor_open_one_liners)) },
                                    onClick = {
                                        songActionsExpanded = false
                                        viewModel.requestOneLinerAction(OneLinerAction.OPEN)
                                    },
                                    modifier = Modifier.testTag("oneLinersMenuItem")
                                )
                            }
                            DropdownMenuItem(
                                text = { Text("Insert section") },
                                onClick = {
                                    songActionsExpanded = false
                                    sectionMenuExpanded = true
                                },
                                modifier = Modifier.testTag("sectionMenuButton")
                            )
                            DropdownMenuItem(
                                text = { Text("Song recordings") },
                                onClick = {
                                    songActionsExpanded = false
                                    focusManager.clearFocus()
                                    if (!micBusy) {
                                        micBusy = true
                                        scope.launch {
                                            try {
                                                recordingsProjectId = viewModel.ensureProjectForRecording()
                                            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                                throw cancelled
                                            } catch (_: Exception) {
                                                snackbarHostState.showSnackbar("Could not save this song. Try opening recordings again.")
                                            } finally {
                                                micBusy = false
                                            }
                                        }
                                    }
                                },
                                enabled = !micBusy,
                                modifier = Modifier.testTag("songRecordings")
                            )
                            DropdownMenuItem(
                                text = { Text("Song Notebook") },
                                onClick = {
                                    songActionsExpanded = false
                                    // Open first, so the cursor collapse from losing focus keeps the selection.
                                    viewModel.showSongNotebook = true
                                    focusManager.clearFocus()
                                }
                            )
                            if (!(viewModel.pendingRewriteRange ?: viewModel.lyricsFieldValue.selection).collapsed) {
                                DropdownMenuItem(
                                    text = { Text("Keep selection") },
                                    onClick = {
                                        songActionsExpanded = false
                                        viewModel.keepSelectedLyrics()
                                        viewModel.showSongNotebook = true
                                    }
                                )
                            }
                            DropdownMenuItem(
                                text = { Text("Export") },
                                enabled = viewModel.lyrics.isNotBlank(),
                                onClick = {
                                    songActionsExpanded = false
                                    viewModel.showExportSheet = true
                                }
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.editor_settings)) },
                                onClick = {
                                    songActionsExpanded = false
                                    viewModel.showSettingsDialog = true
                                }
                            )
                            DropdownMenuItem(
                                text = { Text("Back to Song Library") },
                                onClick = {
                                    songActionsExpanded = false
                                    focusManager.clearFocus()
                                    keyboardController?.hide()
                                    onNavigateToStart()
                                }
                            )
                        }
                        DropdownMenu(
                            expanded = sectionMenuExpanded,
                            onDismissRequest = { sectionMenuExpanded = false }
                        ) {
                            SectionMap.standardLabels.forEach { label ->
                                DropdownMenuItem(
                                    text = { Text(label) },
                                    onClick = {
                                        sectionMenuExpanded = false
                                        viewModel.insertSection(label)
                                    },
                                    modifier = Modifier.testTag("sectionMenu${label.filter(Char::isLetter)}")
                                )
                            }
                        }
                    }
                    TextButton(
                        onClick = {
                            focusMode = !focusMode
                            songActionsExpanded = false
                            sectionMenuExpanded = false
                        },
                        enabled = !viewModel.hasActiveRewrite,
                        modifier = Modifier
                            .testTag("focusWritingToggle")
                            .semantics { stateDescription = if (focusMode) "On" else "Off" }
                    ) { Text(if (focusMode) "Exit Focus" else "Focus") }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = Color.Transparent,
                    navigationIconContentColor = colorScheme.onSurfaceVariant,
                    titleContentColor = colorScheme.onSurface,
                    actionIconContentColor = colorScheme.onSurfaceVariant
                )
            )
            },
            overlay = {
                val recordingOtherSong = viewModel.voiceMemoOtherSongTitle
                key(recordingOtherSong != null) {
                    val chromeFade = tween<Float>(
                        durationMillis = if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0,
                        easing = DesignTokens.Motion.standardEasing
                    )
                    AnimatedVisibility(
                        visible = floatingChromeVisible,
                        enter = fadeIn(chromeFade),
                        exit = fadeOut(chromeFade),
                        modifier = Modifier
                            .align(chromeEdge(viewModel.dominantHand))
                            .then(if (floatingChromeVisible) Modifier else Modifier.clearAndSetSemantics { })
                    ) {
                        val chromeLeft = viewModel.dominantHand == DominantHand.LEFT
                        KeyboardSafeActionArea(
                            modifier = Modifier.chromeEdgePadding(viewModel.dominantHand, DesignTokens.Rhythm.standard),
                            extra = DesignTokens.Rhythm.section,
                            horizontalAlignment = chromeSide(viewModel.dominantHand)
                        ) {
                            // Live amplitude polled at ~30 Hz into a plain array so VoiceBeam
                            // samples fresh mic levels each frame without triggering recomposition.
                            // Pauses when the floating chrome hides or the activity leaves RESUMED.
                            val liveAmplitude = remember { floatArrayOf(0f) }
                            val lifecycleOwner = LocalLifecycleOwner.current
                            val lifecycleState by lifecycleOwner.lifecycle.currentStateFlow.collectAsState()
                            val isResumed = lifecycleState.isAtLeast(Lifecycle.State.RESUMED)

                            val isRecordingHere = VoiceMemoSession.isRecordingHere(memoService.isRecording, recordingOtherSong)
                            val voiceBeamActive = isRecordingHere && floatingChromeVisible && isResumed
                            LaunchedEffect(voiceBeamActive) {
                                if (!voiceBeamActive) {
                                    liveAmplitude[0] = 0f
                                    return@LaunchedEffect
                                }
                                while (voiceBeamActive) {
                                    liveAmplitude[0] = memoService.currentAmplitude()
                                    delay(33L)
                                }
                            }

                            val micTransition = updateTransition(
                                targetState = isRecordingHere,
                                label = "micRecording"
                            )

                            val unBlockTextStyle = LocalTextStyle.current.copy(fontWeight = FontWeight.SemiBold)
                            val unBlockTextMeasurer = rememberTextMeasurer()
                            val measuredUnBlockWordmarkWidth = remember(unBlockTextMeasurer, unBlockTextStyle, density) {
                                with(density) {
                                    unBlockTextMeasurer.measure(
                                        text = AnnotatedString("UnBlock"),
                                        style = unBlockTextStyle,
                                        maxLines = 1,
                                        softWrap = false
                                    ).size.width.toDp()
                                }
                            }
                            val maxUnBlockWidth = (
                                configuration.screenWidthDp.dp -
                                    DesignTokens.EditorChrome.fabSize -
                                    DesignTokens.Spacing.sm -
                                    (DesignTokens.Rhythm.standard * 2)
                                ).coerceAtLeast(DesignTokens.EditorChrome.fabSize)
                            val unBlockExtendedWidth = unBlockButtonWidth(
                                measuredWordmarkWidth = measuredUnBlockWordmarkWidth,
                                maxAvailableWidth = maxUnBlockWidth
                            )
                            val unBlockExpandedWordmarkWidth = unBlockWordmarkWidth(measuredUnBlockWordmarkWidth)

                            val recProgress = micTransition.animateFloat(
                                label = "recProgress",
                                transitionSpec = {
                                    if (animationsEnabled) {
                                        tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing)
                                    } else {
                                        snap()
                                    }
                                }
                            ) { recording -> if (recording) 1f else 0f }

                            // The UnBlock wordmark's soft fade, scale and blur into the glow (a snap
                            // when animations are off).
                            val unBlockDissolve = micTransition.animateFloat(
                                label = "unBlockDissolve",
                                transitionSpec = {
                                    if (animationsEnabled) {
                                        tween(DesignTokens.EditorChrome.unBlockDissolveMillis, easing = DesignTokens.Motion.standardEasing)
                                    } else {
                                        snap()
                                    }
                                }
                            ) { recording -> if (recording) 1f else 0f }
                            val recordingStateDescription = stringResource(R.string.voice_memo_recording_state)
                            val openSuggestionsDescription = stringResource(R.string.open_ai_suggestions)

                            val pillShape = RoundedCornerShape(DesignTokens.Radius.pill)
                            val appAppearance = LocalAppAppearance.current

                            val unBlockButton: @Composable () -> Unit = {
                                val unBlockInteractionSource = remember { MutableInteractionSource() }
                                val unBlockPressScale = rememberPressScale(unBlockInteractionSource)
                                FrostedChromePillSurface(
                                    shape = pillShape,
                                    modifier = Modifier
                                        .testTag("unBlockAction")
                                        .width(unBlockExtendedWidth)
                                        .height(DesignTokens.EditorChrome.fabSize)
                                        .graphicsLayer {
                                            scaleX = unBlockPressScale.value
                                            scaleY = unBlockPressScale.value
                                        }
                                        .floatingChromeShadow(pillShape)
                                        .clip(pillShape)
                                        .clickable(
                                            enabled = floatingChromeVisible,
                                            interactionSource = unBlockInteractionSource,
                                            indication = ripple()
                                        ) {
                                            openAssistantSheet()
                                        }
                                        .semantics {
                                            contentDescription = if (isRecordingHere) {
                                                "$openSuggestionsDescription, ${VoiceMemoService.formatDuration(memoService.recordingElapsedMs)}"
                                            } else {
                                                openSuggestionsDescription
                                            }
                                            if (isRecordingHere) stateDescription = recordingStateDescription
                                        },
                                    contentAlignment = Alignment.Center
                                ) {
                                    // While a take records into this song, the pill is the
                                    // sound-reactive rainbow, driven by the live mic level.
                                    if (recordingOtherSong == null) {
                                        VoiceBeamOverlay(
                                            active = voiceBeamActive,
                                            levelProvider = { liveAmplitude[0].toDouble() },
                                            dark = true,
                                            cornerRadius = DesignTokens.Radius.pill,
                                            options = if (appAppearance.isDark) RecordingVoiceBeamOptions else LightRecordingVoiceBeamOptions,
                                            reducedMotion = !animationsEnabled,
                                            modifier = Modifier.matchParentSize()
                                        )
                                    }
                                    Row(
                                        modifier = Modifier.graphicsLayer {
                                            val dissolve = unBlockDissolve.value
                                            alpha = 1f - dissolve
                                            val scale = 1f - (1f - DesignTokens.EditorChrome.unBlockDissolveScale) * dissolve
                                            scaleX = scale
                                            scaleY = scale
                                            val blurPx = DesignTokens.EditorChrome.unBlockDissolveBlur.toPx() * dissolve
                                            renderEffect = if (blurPx >= 0.5f) BlurEffect(blurPx, blurPx) else null
                                        },
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.Center
                                    ) {
                                        Icon(
                                            imageVector = Icons.Default.Edit,
                                            contentDescription = null,
                                            tint = colorScheme.onBackground,
                                            modifier = Modifier.size(DesignTokens.EditorChrome.unBlockIconSize)
                                        )
                                        Box(
                                            modifier = Modifier
                                                .testTag("unBlockWordmark")
                                                .width(unBlockExpandedWordmarkWidth)
                                                .clipToBounds()
                                        ) {
                                            Row(
                                                modifier = Modifier.requiredWidth(unBlockExpandedWordmarkWidth),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Spacer(Modifier.width(DesignTokens.EditorChrome.unBlockWordmarkGap))
                                                UnBlockWordmark()
                                            }
                                        }
                                    }
                                    val unBlockDissolving by remember {
                                        derivedStateOf { unBlockDissolve.value > 0.01f }
                                    }
                                    if (isRecordingHere || unBlockDissolving) {
                                        // The service resets on stop. Hold the last tick through the fade.
                                        // Hide the inner visual text from semantics because UnBlock's
                                        // contentDescription carries the elapsed time on focus without
                                        // double-reading or speaking into the focused mic.
                                        var lastTick by remember { mutableStateOf(0L) }
                                        val elapsed = if (isRecordingHere) memoService.recordingElapsedMs else lastTick
                                        SideEffect { lastTick = elapsed }
                                        Box(Modifier.clearAndSetSemantics { }) {
                                            Text(
                                                text = VoiceMemoService.formatDuration(elapsed),
                                                style = unBlockTextStyle.copy(
                                                    fontSize = 14.sp,
                                                    fontFeatureSettings = "tnum"
                                                ),
                                                color = colorScheme.onBackground,
                                                maxLines = 1,
                                                softWrap = false,
                                                modifier = Modifier.testTag("recordingTimer").graphicsLayer {
                                                    val dissolve = unBlockDissolve.value
                                                    alpha = dissolve
                                                    val scale = DesignTokens.EditorChrome.unBlockDissolveScale
                                                    scaleX = scale + (1f - scale) * dissolve
                                                    scaleY = scaleX
                                                }
                                            )
                                        }
                                    }
                                }
                            }

                            val recordingAccent = recordingAccentColor(appAppearance.isDark)
                            val micButton: @Composable () -> Unit = {
                                val micInteractionSource = remember { MutableInteractionSource() }
                                val micPressScale = rememberPressScale(micInteractionSource)
                                val micContentDescription = stringResource(when {
                                    recordingOtherSong != null -> R.string.voice_memo_record
                                    isRecordingHere -> R.string.voice_memo_stop_recording
                                    else -> R.string.voice_memo_open_sheet
                                })
                                val busyDescription = recordingOtherSong?.let { stringResource(R.string.voice_memo_recording_in, it) }
                                    ?: if (isRecordingHere) recordingStateDescription else null
                                FrostedChromePillSurface(
                                    shape = CircleShape,
                                    modifier = Modifier
                                        .testTag("micButton")
                                        .size(DesignTokens.EditorChrome.fabSize)
                                        .graphicsLayer {
                                            scaleX = micPressScale.value
                                            scaleY = micPressScale.value
                                        }
                                        .floatingChromeShadow(CircleShape)
                                        .clip(CircleShape)
                                        .clickable(
                                            enabled = floatingChromeVisible,
                                            interactionSource = micInteractionSource,
                                            indication = ripple(),
                                            role = Role.Button,
                                            onClickLabel = if (recordingOtherSong != null) "Find recording" else null
                                        ) {
                                            if (micBusy) return@clickable
                                            if (recordingOtherSong != null) {
                                                val recordingId = memoService.recordingProjectId
                                                if (recordingId == null || !memoService.isRecording || recordingSnackbarJob?.isActive == true) {
                                                    return@clickable
                                                }
                                                recordingSnackbarJob = scope.launch {
                                                    try {
                                                        val result = snackbarHostState.showSnackbar(
                                                            message = "Recording in \"$recordingOtherSong\"",
                                                            actionLabel = "Open",
                                                            duration = SnackbarDuration.Long
                                                        )
                                                        if (result == SnackbarResult.ActionPerformed &&
                                                            memoService.isRecording && memoService.recordingProjectId == recordingId
                                                        ) {
                                                            viewModel.openRecordingEditor(onReady = {})
                                                        }
                                                    } finally {
                                                        recordingSnackbarJob = null
                                                    }
                                                }
                                                return@clickable
                                            }
                                            if (isRecordingHere) {
                                                micBusy = true
                                                scope.launch {
                                                    val failure = try {
                                                        memoService.stopRecording()
                                                        null
                                                    } catch (cancelled: kotlinx.coroutines.CancellationException) {
                                                        throw cancelled
                                                    } catch (error: Exception) {
                                                        error
                                                    } finally {
                                                        micBusy = false
                                                    }
                                                    if (failure != null) reportRecordingFailure(failure)
                                                }
                                            } else {
                                                onMicFabTap()
                                            }
                                        }
                                        .semantics {
                                            contentDescription = micContentDescription
                                            if (busyDescription != null) stateDescription = busyDescription
                                        }
                                ) {
                                    Icon(
                                        imageVector = Icons.Default.Mic,
                                        contentDescription = null,
                                        tint = if (recordingOtherSong != null) recordingAccent else colorScheme.onSurfaceVariant,
                                        modifier = Modifier
                                            .align(Alignment.Center)
                                            .size(DesignTokens.EditorChrome.recordingIconSize)
                                            .testTag("micGlyph")
                                            .graphicsLayer {
                                                val progress = if (recordingOtherSong == null) recProgress.value else 0f
                                                alpha = 1f - progress
                                                scaleX = 1f - 0.16f * progress
                                                scaleY = scaleX
                                            }
                                    )
                                    // While this song records, the plain circle shows Pause.
                                    Icon(
                                        imageVector = Icons.Default.Pause,
                                        contentDescription = null,
                                        tint = colorScheme.onSurface,
                                        modifier = Modifier
                                            .align(Alignment.Center)
                                            .size(DesignTokens.EditorChrome.recordingIconSize)
                                            .testTag("micPauseGlyph")
                                            .graphicsLayer {
                                                val progress = if (recordingOtherSong == null) recProgress.value else 0f
                                                alpha = progress
                                                scaleX = 0.84f + 0.16f * progress
                                                scaleY = scaleX
                                            }
                                    )
                                }
                            }

                            // Physical order: the round mic is always outermost at the writer's edge.
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.Absolute.spacedBy(DesignTokens.Spacing.sm)
                            ) {
                                if (chromeLeft) { micButton(); unBlockButton() } else { unBlockButton(); micButton() }
                            }
                        }
                    }
                }
            }
        ) { topContentPadding ->
            // Editor
            val scrollState = androidx.compose.runtime.key(viewModel.editorPositionRevision) {
                // The saved offset only seeds a new scroll state (keyed by revision). Reading it
                // observably would recompose the whole editor on every scroll frame, because the
                // collector below writes it back as the user scrolls.
                val savedOffset = Snapshot.withoutReadObservation { viewModel.editorScrollOffset }
                rememberScrollState(with(density) { savedOffset.dp.roundToPx() })
            }
            LaunchedEffect(scrollState, viewModel.editorPositionRevision) {
                snapshotFlow { scrollState.value }.collectLatest { offset ->
                    viewModel.rememberEditorPosition(with(density) { offset.toDp().value })
                }
            }
            val imeBottom = maxOf(
                LocalImeBottom.current,
                with(density) { WindowInsets.ime.getBottom(density).toDp() }
            )
            val navBarBottom = navigationBarBottomPadding(extra = 0.dp)
            val baseViewportInset = maxOf(imeBottom, navBarBottom)
            val rewriteViewportInset = if (rewriteVisible || rewriteReviewVisible) {
                baseViewportInset +
                    DesignTokens.Rhythm.standard +
                    rewriteSurfaceHeight + DesignTokens.Spacing.md
            } else {
                0.dp
            }
            val editorViewportBottomInset = editorViewportBottomInset(
                keyboardVisible = keyboardVisible,
                imeBottom = imeBottom,
                rewriteBarVisible = rewriteVisible || rewriteReviewVisible,
                rewriteViewportInset = rewriteViewportInset
            )
            val floatingChromeClearance = editorFloatingChromeClearance(
                // Keep the lyric scroll range fixed when the writer toggles Focus.
                fabRowVisible = floatingChromeVisible || focusMode,
                navigationBarBottom = navBarBottom,
                keyboardVisible = keyboardVisible
            )
            BoxWithConstraints(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(bottom = editorViewportBottomInset)
                    .clipToBounds()
            ) {
                val trailingScrollSpace = editorTrailingScrollSpace(
                    keyboardVisible = keyboardVisible,
                    rewriteBarVisible = rewriteVisible || rewriteReviewVisible,
                    viewportMaxHeight = maxHeight,
                    floatingChromeClearance = floatingChromeClearance,
                    navigationBarBottom = navBarBottom
                )
                val viewportHeightPx = with(density) { maxHeight.roundToPx() }
                val editorWidthPx = with(density) {
                    (minOf(maxWidth, DesignTokens.Editor.maxColumnWidth) - DesignTokens.Editor.horizontalPadding - DesignTokens.Editor.horizontalPadding).roundToPx()
                }
                // Fallback metrics before the first layout scale with the Text Size zoom.
                val lyricZoom = viewModel.editorFontSizeSp / DesignTokens.Editor.lyricFontSize.value
                val estimatedCharsPerLine = (editorWidthPx / with(density) { (DesignTokens.Editor.estimatedCharacterWidth * lyricZoom).roundToPx().coerceAtLeast(1) })
                    .coerceAtLeast(1)
                val activeRangeStart = activeEditorRange.min.coerceIn(0, activeEditorText.length)
                val activeRangeEnd = activeEditorRange.max.coerceIn(0, activeEditorText.length)
                val topContentPaddingPx = with(density) { topContentPadding.roundToPx() }
                val resolvedMetadataHeightPx = metadataHeightPx.takeIf { it > 0 }
                    ?: with(density) { DesignTokens.Editor.metadataLineHeight.roundToPx() }
                val lyricsTopPx = topContentPaddingPx + with(density) {
                    (
                        DesignTokens.Rhythm.standard +
                            DesignTokens.Spacing.xs +
                            DesignTokens.Rhythm.standard
                        ).roundToPx()
                } + resolvedMetadataHeightPx + titleHeightPx
                val lineHeightPx = with(density) { (DesignTokens.Editor.lyricMeasureLineHeight * lyricZoom).roundToPx() }
                val activeRangeInLyricsPx = selectedTextVerticalRange(
                    textLayoutResult = lyricsTextLayout,
                    text = activeEditorText,
                    range = TextRange(activeRangeStart, activeRangeEnd),
                    charsPerLine = estimatedCharsPerLine,
                    lineHeightPx = lineHeightPx
                )
                val activeRangeContentTopY = lyricsTopPx + activeRangeInLyricsPx.top
                val activeRangeContentBottomY = lyricsTopPx + activeRangeInLyricsPx.bottom
                val minSafeTopPx = topContentPaddingPx + with(density) {
                    (DesignTokens.Sheet.handleArea + DesignTokens.Spacing.md).roundToPx()
                }
                val floatingChromeClearancePx = with(density) { floatingChromeClearance.roundToPx() }
                val nearbyLineContextPx = if (keyboardVisible) lineHeightPx * 2 else lineHeightPx
                val maxSafeBottomPx = (viewportHeightPx - floatingChromeClearancePx - nearbyLineContextPx)
                    .coerceAtLeast(minSafeTopPx + lineHeightPx)
                val rangeSelectionActive = activeRangeStart != activeRangeEnd || viewModel.hasActiveRewrite
                val selectedRangeSafeBottomPx = if (keyboardVisible || rangeSelectionActive) {
                    val safeHeightPx = (maxSafeBottomPx - minSafeTopPx).coerceAtLeast(lineHeightPx)
                    val goldenBandBottomPx = minSafeTopPx + (safeHeightPx * DesignTokens.Phi.inverse).roundToInt()
                    minOf(maxSafeBottomPx, goldenBandBottomPx)
                } else {
                    maxSafeBottomPx
                }
                // Only a finger drag on the editor collapses the keyboard: Compose's bring-into-view, which keeps
                // the cursor or a new selection on screen, also scrolls as NestedScrollSource.UserInput.
                val editorDragged by scrollState.interactionSource.collectIsDraggedAsState()
                LaunchedEffect(editorDragged) {
                    if (editorDragged && keyboardVisible && lyricsFocused) {
                        focusManager.clearFocus(force = true)
                    }
                }

                LaunchedEffect(
                    keyboardVisible,
                    lyricsFocused,
                    viewModel.hasActiveRewrite,
                    activeRangeStart,
                    activeRangeEnd,
                    activeRangeContentTopY,
                    activeRangeContentBottomY,
                    editorViewportBottomInset,
                    scrollState.maxValue,
                    viewportHeightPx,
                    minSafeTopPx,
                    selectedRangeSafeBottomPx,
                    lineHeightPx
                ) {
                    if (!lyricsFocused) return@LaunchedEffect
                    if (!keyboardVisible && activeRangeStart == activeRangeEnd && !viewModel.hasActiveRewrite) {
                        return@LaunchedEffect
                    }

                    val rangeTopOnScreen = activeRangeContentTopY - scrollState.value
                    val rangeBottomOnScreen = activeRangeContentBottomY - scrollState.value
                    val targetScroll = when {
                        rangeBottomOnScreen > selectedRangeSafeBottomPx -> activeRangeContentBottomY - selectedRangeSafeBottomPx
                        rangeTopOnScreen < minSafeTopPx -> activeRangeContentTopY - minSafeTopPx
                        else -> null
                    }?.coerceIn(0, scrollState.maxValue)

                    if (targetScroll != null && abs(targetScroll - scrollState.value) > lineHeightPx / 2) {
                        scrollState.scrollTo(targetScroll)
                    }
                }

                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .testTag("editorScrollContainer")
                        .semantics { editorOpenSettleAlpha = songColumnAlpha.value }
                        .graphicsLayer {
                            // A fade-in that has not started yet holds the new song's first frame at 0.
                            alpha = when {
                                !animationsEnabled -> 1f
                                songSettle.fadeRequest != songSettle.startedRequest -> 0f
                                else -> songColumnAlpha.value
                            }
                        }
                        .verticalScroll(scrollState)
                        // Tablets: a readable measure, centred; the scroll area still spans the screen.
                        .wrapContentWidth(Alignment.CenterHorizontally)
                        .widthIn(max = DesignTokens.Editor.maxColumnWidth)
                        .padding(horizontal = DesignTokens.Editor.horizontalPadding)
                ) {
                    Spacer(Modifier.height(topContentPadding + DesignTokens.Rhythm.standard))

                    // Title field
                    val titleStyle = MaterialTheme.typography.headlineLarge.copy(
                        color = colorScheme.onBackground,
                        fontSize = DesignTokens.Editor.titleFontSize,
                        lineHeight = DesignTokens.Editor.titleLineHeight
                    )
                    BasicTextField(
                        value = viewModel.title,
                        onValueChange = { viewModel.onTitleChanged(it) },
                        // The song that is leaving for another one takes no input.
                        readOnly = viewModel.openingSong || viewModel.editorHeld,
                        // Not singleLine so long titles wrap; Enter (soft Next or a hardware key) moves to the lyrics.
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                        keyboardActions = KeyboardActions(onNext = { focusManager.moveFocus(FocusDirection.Down) }),
                        textStyle = titleStyle,
                        cursorBrush = SolidColor(colorScheme.primary),
                        modifier = Modifier
                            .fillMaxWidth()
                            .testTag("songTitleEditor")
                            .focusRequester(titleFocusRequester)
                            .onPreviewKeyEvent {
                                if (!isTitleSubmitKey(it.type, it.key, modified = it.isShiftPressed || it.isCtrlPressed || it.isAltPressed || it.isMetaPressed)) return@onPreviewKeyEvent false
                                focusManager.moveFocus(FocusDirection.Down)
                                true
                            }
                            .onSizeChanged { titleHeightPx = it.height },
                        decorationBox = { innerTextField ->
                            Box {
                                if (viewModel.title.isEmpty()) {
                                    Text(
                                        "Song Title...",
                                        style = titleStyle,
                                        color = colorScheme.onSurfaceVariant
                                    )
                                }
                                innerTextField()
                            }
                        }
                    )

                    Spacer(Modifier.height(DesignTokens.Spacing.xs))
                    val measuredLyricStats = remember(viewModel.lyrics) { lyricStatsFor(viewModel.lyrics) }
                    val secondaryContentAlpha by animateFloatAsState(
                        targetValue = if (focusMode) 0f else 1f,
                        animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0),
                        label = "focusSecondaryContent"
                    )
                    Text(
                        text = buildAnnotatedString {
                            withStyle(
                                SpanStyle(
                                    color = colorScheme.onSurfaceVariant,
                                    fontWeight = FontWeight.SemiBold
                                )
                            ) {
                                append("${measuredLyricStats.wordCount}w")
                            }
                            withStyle(SpanStyle(color = colorScheme.onSurfaceVariant)) {
                                append(" · ")
                            }
                            withStyle(
                                SpanStyle(
                                    color = colorScheme.onSurfaceVariant,
                                    fontWeight = FontWeight.SemiBold
                                )
                            ) {
                                append("${measuredLyricStats.syllableCount}s")
                            }
                        },
                        fontSize = DesignTokens.Editor.metadataFontSize,
                        lineHeight = DesignTokens.Editor.metadataLineHeight,
                        textAlign = chromeTextAlign(viewModel.dominantHand),
                        style = LocalTextStyle.current.copy(fontFeatureSettings = "tnum"),
                        modifier = Modifier
                            .fillMaxWidth()
                            .onSizeChanged { metadataHeightPx = it.height }
                            .graphicsLayer { alpha = secondaryContentAlpha }
                            .then(
                                if (focusMode) {
                                    Modifier.clearAndSetSemantics { }
                                } else {
                                    Modifier.testTag("editorStats")
                                }
                            )
                    )
                    Spacer(Modifier.height(DesignTokens.Rhythm.standard))

                    // Analysis follows the text on screen every keystroke (per-word results are cached); a
                    // debounced copy blanked the colours, underlines and counter after each edit.
                    // It stays on while text is selected: the field draws its selection behind the coloured words.
                    val analysisOverlayActive = (
                        viewModel.isRhymeHighlightEnabled || viewModel.isSyllableColoringEnabled
                    ) &&
                        viewModel.lyrics.isNotEmpty() &&
                        !viewModel.hasActiveRewrite
                    // Underlines only when rhyme coloring owns the foreground; otherwise syllables tint the word itself.
                    val syllableUnderlineActive = syllableUnderlinesActive(
                        focusMode, viewModel.isSyllableColoringEnabled, viewModel.isRhymeHighlightEnabled,
                        viewModel.lyrics, viewModel.hasActiveRewrite
                    )
                    // Center glyphs in the line box and drop legacy font padding so the
                    // cursor, placeholder, and color overlays all share one vertical metric.
                    // The size is the writer's Text Size zoom; the line box keeps its rhythm.
                    val lyricsTextStyle = TextStyle(
                        fontSize = viewModel.editorFontSizeSp.sp,
                        lineHeight = com.rhymeai.app.ui.components.editorLyricLineHeightSp(viewModel.editorFontSizeSp).sp,
                        fontFamily = FontFamily.Default,
                        lineHeightStyle = LineHeightStyle(
                            alignment = LineHeightStyle.Alignment.Center,
                            trim = LineHeightStyle.Trim.None
                        ),
                        platformStyle = PlatformTextStyle(includeFontPadding = false)
                    )
                    val syllableIsDark = LocalAppAppearance.current.isDark
                    val inlineRewriteRange = viewModel.inlineRewriteRange
                    val rewriteHighlightRange = if (viewModel.hasActiveRewrite) {
                        inlineRewriteRange
                    } else {
                        pendingRewriteRange
                    }
                    val inlineRewriteText = viewModel.inlineRewriteText
                    val inlineRewriteValue = remember(
                        viewModel.hasActiveRewrite,
                        inlineRewriteText,
                        inlineRewriteRange
                    ) {
                        TextFieldValue(
                            text = inlineRewriteText,
                            selection = inlineRewriteRange ?: TextRange(
                                viewModel.cursorPosition.coerceIn(0, inlineRewriteText.length)
                            )
                        )
                    }
                    val analysisTextActive = analysisOverlayActive && !focusMode
                    val analysisText = rememberAnalysisText(
                        text = viewModel.lyrics,
                        enabled = analysisTextActive && viewModel.isRhymeHighlightEnabled,
                        syllablesEnabled = analysisTextActive && viewModel.isSyllableColoringEnabled,
                        wordCount = measuredLyricStats.wordCount
                    )
                    val analysisTransformation = remember(analysisTextActive, analysisText) {
                        lyricAnalysisTransformation(analysisTextActive, analysisText)
                    }
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .then(if (analysisTextActive) Modifier.testTag("lyricAnalysisOverlay") else Modifier)
                    ) {
                        val lyricSelectionBackground = LocalLyricSelectionBackground.current
                        val rewriteHighlight = RewriteHighlightState(
                            range = if (focusMode) null else rewriteHighlightRange,
                            isLoading = viewModel.hasActiveRewrite && viewModel.rewriteLoading,
                            isError = viewModel.hasActiveRewrite && viewModel.rewriteError != null,
                            isPunchUp = viewModel.rewriteAction == RewriteAction.PUNCH_UP,
                            hasPreview = viewModel.rewritePreview != null
                        )
                        val rewriteFloorProgress = rememberRewriteGradientFloorProgress(
                            active = rewriteHighlight.showsGradientFloor,
                            animationsEnabled = animationsEnabled
                        )
                        val plasmaPhase = rememberPunchUpPlasmaPhase(rewriteHighlight)
                        val plasmaActive = plasmaPhase != PunchUpPlasmaMath.Phase.IDLE
                        // The replacement can wrap onto a different line or have a different width.
                        val highlightLayout = if (plasmaActive) {
                            lyricsTextLayout?.takeIf { it.layoutInput.text.text == inlineRewriteText }
                        } else {
                            lyricsTextLayout
                        }
                        val plasmaFrame = rememberPunchUpPlasmaFrame(
                            phase = plasmaPhase,
                            animationsEnabled = animationsEnabled,
                            layoutReady = highlightLayout != null
                        )
                        val selectionColors = TextSelectionColors(
                            handleColor = colorScheme.primary,
                            backgroundColor = if (rewriteHighlight.showsGradientFloor ||
                                plasmaPhase == PunchUpPlasmaMath.Phase.CONSUME
                            ) Color.Transparent else lyricSelectionBackground
                        )
                        CompositionLocalProvider(LocalTextSelectionColors provides selectionColors) {
                        BasicTextField(
                            value = if (viewModel.hasActiveRewrite) inlineRewriteValue else viewModel.lyricsFieldValue,
                            onValueChange = {
                                if (!viewModel.hasActiveRewrite) {
                                    viewModel.onLyricsChanged(it)
                                }
                            },
                            onTextLayout = { lyricsTextLayout = it },
                            readOnly = viewModel.hasActiveRewrite || viewModel.openingSong || viewModel.editorHeld,
                            textStyle = lyricsTextStyle.copy(color = colorScheme.onBackground),
                            visualTransformation = analysisTransformation,
                            cursorBrush = SolidColor(colorScheme.primary),
                            modifier = Modifier
                                .fillMaxWidth()
                                .testTag("lyricsEditor")
                                .semantics { editorInsertionHighlightAlpha = insertionHighlightAlpha.value }
                                .drawWithCache {
                                    // Focus mode shows no highlight (board #4).
                                    val range = if (focusMode) null else insertion?.takeIf { it.id == highlightedInsertionId }?.range
                                    val layout = lyricsTextLayout?.takeIf { it.layoutInput.text.text == viewModel.lyrics }
                                    val path = if (range != null && layout != null && range.min < range.max) {
                                        layout.getPathForRange(range.min, range.max.coerceAtMost(viewModel.lyrics.length))
                                    } else null
                                    onDrawBehind {
                                        if (path != null) {
                                            // A 12% fill with a 45% outline (Apple RewriteHighlightColors insertion opacities).
                                            val fade = insertionHighlightAlpha.value
                                            drawPath(path, colorScheme.onSurface.copy(alpha = INSERTION_FILL_ALPHA * fade))
                                            drawPath(
                                                path, colorScheme.onSurface.copy(alpha = INSERTION_STROKE_ALPHA * fade),
                                                style = androidx.compose.ui.graphics.drawscope.Stroke(width = 1.dp.toPx())
                                            )
                                        }
                                    }
                                }
                                .rewriteLoadingHighlight(
                                    textLayoutResult = highlightLayout,
                                    state = rewriteHighlight,
                                    colors = if (viewModel.hasActiveRewrite && viewModel.rewriteError != null) {
                                        RewriteHighlightColors(
                                            fill = colorScheme.error.copy(alpha = 0.22f),
                                            stroke = colorScheme.error.copy(alpha = 0.70f),
                                            isDark = syllableIsDark
                                        )
                                    } else {
                                        RewriteHighlightColors(
                                            fill = lyricSelectionBackground,
                                            stroke = colorScheme.outline,
                                            isDark = syllableIsDark
                                        )
                                    },
                                    progressState = rewriteFloorProgress,
                                    plasmaState = plasmaFrame.takeIf { plasmaActive },
                                    fallbackTextLayoutResult = lyricsTextLayout.takeIf { plasmaActive }
                                )
                                .onFocusChanged { lyricsFocused = it.isFocused },
                            decorationBox = { innerTextField ->
                                Box {
                                    if (viewModel.lyrics.isEmpty()) {
                                        Text(
                                            "Start writing your lyrics here...",
                                            style = lyricsTextStyle,
                                            color = colorScheme.onSurfaceVariant
                                        )
                                    }
                                    innerTextField()
                                }
                            }
                        )
                        }
                        if (syllableUnderlineActive) {
                            val analysis = remember(viewModel.lyrics) {
                                analyzeSyllableUnderlines(viewModel.lyrics, enabled = true)
                            }
                            val spans = remember(analysis, syllableIsDark) {
                                colorSyllableUnderlines(analysis, syllableIsDark)
                            }
                            val motion = rememberSyllableUnderlineMotion(viewModel.openRevision)
                            // Over the field in its own layer: an easing underline redraws only itself, never the
                            // whole lyric's text. It sits below each row, clear of the glyphs and the cursor.
                            Box(
                                Modifier
                                    .matchParentSize()
                                    .graphicsLayer()
                                    .syllableUnderlines(
                                        text = viewModel.lyrics,
                                        spans = spans,
                                        motion = motion,
                                        animate = animationsEnabled,
                                        // Read at draw time: the field's layout for this frame's text, not the last one.
                                        textLayoutResult = { lyricsTextLayout },
                                        underlineGap = with(density) { DesignTokens.Editor.syllableUnderlineGap.toPx() },
                                        strokeWidth = with(density) { DesignTokens.Editor.syllableUnderlineWidth.toPx() }
                                    )
                            )
                        }
                    }

                    // Extra space lets the last line settle around the same point while typing.
                    Spacer(Modifier.height(trailingScrollSpace))
                }
            }
        }

        AnimatedVisibility(
            visible = rewriteVisible || rewriteReviewVisible,
            enter = fadeIn(
                animationSpec = tween(
                    durationMillis = if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0,
                    easing = DesignTokens.Motion.standardEasing
                )
            ),
            exit = fadeOut(
                animationSpec = tween(
                    durationMillis = if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0,
                    easing = DesignTokens.Motion.exitEasing
                )
            ),
            modifier = Modifier
                .align(Alignment.BottomCenter)
        ) {
            KeyboardSafeActionArea(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = DesignTokens.Spacing.lg),
                extra = DesignTokens.Spacing.lg
            ) {
                Box(
                    // The viewport follows the bar's displayed height.
                    modifier = Modifier
                        .onSizeChanged { rewriteBarHeightPx = it.height }
                        .then(
                            if (animationsEnabled) Modifier.animateContentSize(
                                animationSpec = DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold),
                                alignment = Alignment.BottomCenter
                            ) else Modifier
                        )
                ) {
                    if (rewriteVisible) {
                        RewriteChipBar(
                            onAction = { viewModel.requestRewrite(it) },
                            onInspect = singleWordSelection?.let { { viewModel.openInspectorForSelection() } }
                        )
                    } else {
                        viewModel.rewriteAction?.let { action ->
                            InlineRewriteReviewBar(
                                action = action,
                                loading = viewModel.rewriteLoading,
                                preview = viewModel.rewritePreview,
                                error = viewModel.rewriteError,
                                onApply = { viewModel.applyRewrite() },
                                onCancel = { viewModel.cancelRewriteReview() },
                                onRetry = { viewModel.retryRewrite() },
                                needsModelSetup = viewModel.rewriteNeedsModelSetup,
                                // Close the no-model bar, keep the selection, then open AI setup.
                                onModelSetup = {
                                    viewModel.cancelRewriteReview()
                                    viewModel.openModelSetup()
                                }
                            )
                        }
                    }
                }
            }
        }

        // Export sheet
        recordingsProjectId?.let { projectId ->
            SongRecordingsDialog(
                projectId = projectId,
                songTitle = viewModel.title.ifBlank { "Untitled Song" },
                service = viewModel.voiceMemoService,
                onDismiss = { recordingsProjectId = null }
            )
        }

        if (viewModel.showExportSheet) {
            ExportSheet(
                onPick = { launchExport(it) },
                onDismiss = { viewModel.showExportSheet = false }
            )
        }

        // Word inspector
        if (viewModel.showInspector) {
            val inspectorWord = viewModel.inspectorWord
            if (inspectorWord != null) {
                WordInspectorSheet(
                    word = inspectorWord,
                    prosody = viewModel.inspectorProsody,
                    matches = viewModel.inspectorMatches,
                    synonyms = viewModel.inspectorSynonyms,
                    synonymsLoading = viewModel.inspectorSynonymsLoading,
                    synonymsError = viewModel.inspectorSynonymsError,
                    onReplace = { replacement -> viewModel.applyInspectorReplacement(replacement) },
                    onRetrySynonyms = { viewModel.retryInspectorSynonyms() },
                    onDismiss = { viewModel.dismissInspector() },
                    synonymsRecovery = viewModel.inspectorSynonymsRecovery,
                    onOpenSettings = { viewModel.openSettingsFromInspector() }
                )
            }
        }

        // Bottom sheet for assistant
        if (showBottomSheet) {
            val rhymeContext = remember(viewModel.lyrics, viewModel.cursorPosition, viewModel.activeRhymeScheme) {
                viewModel.computeRhymeContext()
            }
            AssistantPanel(
                viewModel = viewModel,
                rhymeContext = rhymeContext,
                // Inline, the column stays open while the writer keeps inserting lines.
                onSuggestionInserted = { if (assistantColumnWidth == null) dismissAssistantSheet() },
                onModelSetup = viewModel::openModelSetup,
                topBar = {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .statusBarsPadding()
                            .height(DesignTokens.Sheet.handleArea)
                            .pointerInput(showBottomSheet, fullSheetHeightPx, animationsEnabled) {
                                val velocityTracker = VelocityTracker()
                                detectVerticalDragGestures(
                                    onDragStart = {
                                        velocityTracker.resetTracking()
                                        assistantSheetOffset.snapTo(assistantSheetOffset.value)
                                    },
                                    onVerticalDrag = { change, dragAmount ->
                                        change.consume()
                                        velocityTracker.addPointerInputChange(change)
                                        assistantSheetOffset.snapTo(
                                            (assistantSheetOffset.value + dragAmount)
                                                .coerceIn(0f, fullSheetHeightPx)
                                        )
                                    },
                                    onDragEnd = { settleAssistantSheetDrag(velocityTracker.calculateVelocity().y) },
                                    onDragCancel = { settleAssistantSheetDrag(0f) }
                                )
                            },
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            modifier = Modifier
                                .width(DesignTokens.Sheet.handleWidth)
                                .height(DesignTokens.Sheet.handleHeight)
                                .background(colorScheme.outline, RoundedCornerShape(DesignTokens.Sheet.handleHeight / 2))
                        )
                        IconButton(
                            onClick = { dismissAssistantSheet() },
                            modifier = Modifier
                                .align(Alignment.CenterEnd)
                                .padding(end = DesignTokens.Spacing.sm)
                                .size(DesignTokens.Touch.minTarget)
                        ) {
                            Icon(
                                Icons.Default.Close,
                                contentDescription = "Close assistant",
                                tint = colorScheme.onSurfaceVariant
                            )
                        }
                    }
                },
                modifier = if (assistantColumnWidth != null && assistantColumnWidthPx != null) {
                    // The same present/dismiss progress slides the column in from the trailing edge.
                    Modifier
                        .align(Alignment.CenterEnd)
                        .fillMaxHeight()
                        .width(assistantColumnWidth)
                        .offset {
                            val progress = (assistantSheetOffset.value / fullSheetHeightPx).coerceIn(0f, 1f)
                            IntOffset(x = (progress * assistantColumnWidthPx).roundToInt(), y = 0)
                        }
                        .appWritingSurface()
                        // A divider separates the column from the lyrics (DESIGN.md, regular-width assistant).
                        .drawBehind {
                            drawLine(colorScheme.outlineVariant, Offset.Zero, Offset(0f, size.height), strokeWidth = 1.dp.toPx())
                        }
                } else Modifier
                    .fillMaxSize()
                    // Clamped so an upward release cannot spring the sheet past the top edge.
                    .offset { IntOffset(x = 0, y = assistantSheetOffset.value.roundToInt().coerceAtLeast(0)) }
                    .appWritingSurface()
                    .semantics {
                        paneTitle = "Assistant"
                        contentDescription = "Assistant panel"
                    }
            )
        }

        if (viewModel.showSongNotebook) {
            com.rhymeai.app.ui.components.SongNotebookSheet(viewModel) { viewModel.showSongNotebook = false }
        }

        val floatingChromeSnackbarExtra = DesignTokens.EditorChrome.fabSize + DesignTokens.Rhythm.section
        SnackbarHost(
            hostState = insertionSnackbarHostState,
            modifier = Modifier.align(Alignment.BottomCenter)
                .zIndex(1f)
                .padding(bottom = keyboardAwareBottomPadding(extra = if (floatingChromeVisible) floatingChromeSnackbarExtra else DesignTokens.Rhythm.standard))
        )

        SnackbarHost(
            hostState = snackbarHostState,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .zIndex(1f)
                .then(
                    if (floatingChromeVisible) {
                        Modifier.padding(bottom = keyboardAwareBottomPadding(extra = floatingChromeSnackbarExtra))
                    } else {
                        Modifier.bottomSafeActionPadding()
                    }
                )
        )
    }
}


private data class TextVerticalRangePx(
    val top: Int,
    val bottom: Int
)

private fun selectedTextVerticalRange(
    textLayoutResult: TextLayoutResult?,
    text: String,
    range: TextRange,
    charsPerLine: Int,
    lineHeightPx: Int
): TextVerticalRangePx {
    val layout = textLayoutResult
    if (layout == null || text.isEmpty() || layout.layoutInput.text.text != text) {
        val top = estimateCursorVisualLine(text, range.min, charsPerLine) * lineHeightPx
        return TextVerticalRangePx(top, top + lineHeightPx)
    }

    val textLength = text.length
    val start = range.min.coerceIn(0, textLength)
    val end = range.max.coerceIn(0, textLength)
    if (start >= end) {
        val cursor = layout.getCursorRect(start)
        val top = cursor.top.roundToInt()
        return TextVerticalRangePx(
            top = top,
            bottom = cursor.bottom.roundToInt().coerceAtLeast(top + lineHeightPx)
        )
    }

    val startLine = layout.getLineForOffset(start)
    val endOffset = (end - 1).coerceIn(start, textLength - 1)
    val endLine = layout.getLineForOffset(endOffset)
    return TextVerticalRangePx(
        top = layout.getLineTop(startLine).roundToInt(),
        bottom = layout.getLineBottom(endLine).roundToInt()
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun InlineRewriteReviewBar(
    action: RewriteAction,
    loading: Boolean,
    preview: String?,
    error: String?,
    onApply: () -> Unit,
    onCancel: () -> Unit,
    onRetry: () -> Unit,
    needsModelSetup: Boolean,
    onModelSetup: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    Column(
        modifier = modifier
            .fillMaxWidth()
            .testTag("inlineRewriteReviewBar")
            .background(colorScheme.surfaceContainerHigh, RoundedCornerShape(DesignTokens.Radius.sheet))
            .border(1.dp, colorScheme.outlineVariant, RoundedCornerShape(DesignTokens.Radius.sheet))
            .padding(horizontal = DesignTokens.Spacing.md, vertical = DesignTokens.Spacing.sm),
        verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
        ) {
            if (loading) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    color = colorScheme.primary,
                    strokeWidth = 2.dp
                )
            } else {
                Icon(
                    if (error == null) Icons.Default.AutoAwesome else Icons.Default.ErrorOutline,
                    contentDescription = null,
                    tint = if (error == null) colorScheme.primary else colorScheme.error,
                    modifier = Modifier.size(18.dp)
                )
            }

            Text(
                text = inlineRewriteStatusText(action, loading, preview, error),
                color = if (error == null) colorScheme.onSurface else colorScheme.error,
                fontSize = DesignTokens.Typography.caption,
                fontWeight = FontWeight.Medium,
                modifier = Modifier.weight(1f)
            )
        }

        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm, Alignment.End),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
        ) {
            if (error == null && preview != null && !loading) {
                Button(
                    onClick = onApply,
                    colors = ButtonDefaults.buttonColors(
                        containerColor = colorScheme.primary,
                        contentColor = colorScheme.onPrimary
                    ),
                    shape = RoundedCornerShape(DesignTokens.Radius.pill)
                ) {
                    Text("Apply", fontSize = 12.sp)
                }
                TextButton(onClick = onRetry) {
                    Text("Regenerate", fontSize = 12.sp)
                }
            }
            if (error != null) {
                Button(
                    // No local model: Retry cannot succeed, so open the same AI setup as the Assistant.
                    onClick = if (needsModelSetup) onModelSetup else onRetry,
                    colors = ButtonDefaults.buttonColors(
                        containerColor = colorScheme.primary,
                        contentColor = colorScheme.onPrimary
                    ),
                    shape = RoundedCornerShape(DesignTokens.Radius.pill)
                ) {
                    Text(
                        if (needsModelSetup) stringResource(R.string.assistant_set_up_model) else "Retry",
                        fontSize = 12.sp
                    )
                }
            }
            InlineRewriteCancelButton(onCancel)
        }
    }
}

@Composable
private fun SaveFailedRetryButton(onRetry: () -> Unit) {
    val label = stringResource(R.string.editor_save_failed)
    val description = stringResource(R.string.editor_save_failed_retry)
    val error = MaterialTheme.colorScheme.error
    val textStyle = MaterialTheme.typography.labelLarge
    val textMeasurer = rememberTextMeasurer()
    val textWidth = remember(label, textStyle) {
        textMeasurer.measure(label, style = textStyle, maxLines = 1, softWrap = false).size.width
    }
    val labelWidth = with(LocalDensity.current) { textWidth.toDp() }
    val horizontalPadding = DesignTokens.Spacing.md
    val modifier = Modifier.testTag("retrySave").semantics { contentDescription = description }
    BoxWithConstraints {
        if (maxWidth >= labelWidth + horizontalPadding * 2) {
            TextButton(
                onClick = onRetry,
                modifier = modifier.heightIn(min = DesignTokens.Touch.minTarget),
                contentPadding = PaddingValues(horizontal = horizontalPadding),
                colors = ButtonDefaults.textButtonColors(contentColor = error)
            ) {
                Text(label, style = textStyle, maxLines = 1, softWrap = false, modifier = Modifier.clearAndSetSemantics { })
            }
        } else {
            IconButton(onClick = onRetry, modifier = modifier.size(DesignTokens.Touch.minTarget)) {
                Icon(Icons.Default.Warning, contentDescription = null, tint = error)
            }
        }
    }
}

@Composable
private fun InlineRewriteCancelButton(onCancel: () -> Unit) {
    val colorScheme = MaterialTheme.colorScheme
    Button(
        onClick = onCancel,
        colors = ButtonDefaults.buttonColors(
            containerColor = colorScheme.surfaceContainer,
            contentColor = colorScheme.onSurfaceVariant
        ),
        shape = RoundedCornerShape(DesignTokens.Radius.pill)
    ) {
        Text("Cancel", fontSize = 12.sp)
    }
}

private fun inlineRewriteStatusText(
    action: RewriteAction,
    loading: Boolean,
    preview: String?,
    error: String?
): String {
    if (!error.isNullOrBlank()) {
        return if (error.contains("No API key", ignoreCase = true)) {
            "API key missing"
        } else {
            error
        }
    }
    if (loading) return "${action.label}..."
    if (preview != null) return "Previewing ${action.label}"
    return action.label
}

@Composable
private fun SavedFlourish(
    contentDescription: String,
    modifier: Modifier = Modifier
) {
    val color = MaterialTheme.colorScheme.onSurfaceVariant

    Canvas(
        modifier = modifier
            .semantics { this.contentDescription = contentDescription }
    ) {
        val strokeWidth = 1.8.dp.toPx()
        drawLine(
            color = color,
            start = Offset(size.width * 0.08f, size.height * 0.56f),
            end = Offset(size.width * 0.38f, size.height * 0.82f),
            strokeWidth = strokeWidth,
            cap = StrokeCap.Round
        )
        drawLine(
            color = color,
            start = Offset(size.width * 0.38f, size.height * 0.82f),
            end = Offset(size.width * 0.94f, size.height * 0.16f),
            strokeWidth = strokeWidth,
            cap = StrokeCap.Round
        )
    }
}

@Composable
private fun UnBlockWordmark(
    color: Color = MaterialTheme.colorScheme.onBackground
) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(
            text = "UnBlock",
            color = color,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            softWrap = false
        )
        Canvas(
            modifier = Modifier
                .width(DesignTokens.EditorChrome.unBlockScribbleWidth)
                .height(DesignTokens.Spacing.xs)
        ) {
            val strokeWidth = 1.6.dp.toPx()
            drawLine(
                color = color.copy(alpha = 0.9f),
                start = Offset(0f, size.height * 0.55f),
                end = Offset(size.width * 0.18f, size.height * 0.25f),
                strokeWidth = strokeWidth,
                cap = StrokeCap.Round
            )
            drawLine(
                color = color.copy(alpha = 0.9f),
                start = Offset(size.width * 0.18f, size.height * 0.25f),
                end = Offset(size.width * 0.42f, size.height * 0.78f),
                strokeWidth = strokeWidth,
                cap = StrokeCap.Round
            )
            drawLine(
                color = color.copy(alpha = 0.9f),
                start = Offset(size.width * 0.42f, size.height * 0.78f),
                end = Offset(size.width * 0.68f, size.height * 0.28f),
                strokeWidth = strokeWidth,
                cap = StrokeCap.Round
            )
            drawLine(
                color = color.copy(alpha = 0.9f),
                start = Offset(size.width * 0.68f, size.height * 0.28f),
                end = Offset(size.width, size.height * 0.58f),
                strokeWidth = strokeWidth,
                cap = StrokeCap.Round
            )
        }
    }
}

internal fun estimateCursorVisualLine(text: String, cursor: Int, charsPerLine: Int): Int {
    val end = cursor.coerceIn(0, text.length)
    var lineStart = 0
    var completed = 0
    for (i in 0 until end) {
        if (text[i] != '\n') continue
        // An empty completed line still occupies one row.
        completed += 1 + (i - lineStart - 1).coerceAtLeast(0) / charsPerLine
        lineStart = i + 1
    }
    return completed + (end - lineStart) / charsPerLine
}

/**
 * True only for an unmodified Enter or numpad Enter key-down: the hardware equivalent of the
 * keyboard's Next action. Key-up and any modifier (Shift, Ctrl, Alt, Meta) fall through so
 * ordinary typing and shortcuts are untouched.
 */
internal fun isTitleSubmitKey(type: KeyEventType, key: Key, modified: Boolean): Boolean =
    type == KeyEventType.KeyDown && !modified && (key == Key.Enter || key == Key.NumPadEnter)

/**
 * Bottom padding applied to the clipping lyric viewport. Keeps the viewport clear of the
 * opaque IME keyboard or rewrite bar, while letting lyrics scroll visibly underneath the
 * floating UnBlock pill and mic button with no opaque band.
 */
internal fun editorViewportBottomInset(
    keyboardVisible: Boolean,
    imeBottom: Dp,
    rewriteBarVisible: Boolean,
    rewriteViewportInset: Dp
): Dp = when {
    rewriteBarVisible -> rewriteViewportInset
    keyboardVisible -> imeBottom
    else -> 0.dp
}

/** Vertical height reserved above the viewport bottom for the floating UnBlock/mic row. */
internal fun editorFloatingChromeClearance(
    fabRowVisible: Boolean,
    navigationBarBottom: Dp,
    keyboardVisible: Boolean
): Dp = if (fabRowVisible) {
    (if (keyboardVisible) 0.dp else navigationBarBottom) +
        DesignTokens.Rhythm.section +
        DesignTokens.EditorChrome.fabSize +
        DesignTokens.Rhythm.related
} else {
    0.dp
}

/** Trailing scroll rest space inside the editor so the last lyric line can scroll clear of floating controls. */
internal fun editorTrailingScrollSpace(
    keyboardVisible: Boolean,
    rewriteBarVisible: Boolean,
    viewportMaxHeight: Dp,
    floatingChromeClearance: Dp,
    navigationBarBottom: Dp
): Dp = if (keyboardVisible || rewriteBarVisible) {
    maxOf(
        DesignTokens.Editor.keyboardOffset + floatingChromeClearance,
        viewportMaxHeight * (1f - DesignTokens.Phi.inverse)
    )
} else {
    maxOf(
        DesignTokens.Editor.bottomRest,
        floatingChromeClearance + navigationBarBottom + DesignTokens.Rhythm.section
    )
}

/** The inserted-line highlight's fill and outline opacity (Apple `insertionFillOpacity` / `insertionStrokeOpacity`). */
internal const val INSERTION_FILL_ALPHA = 0.12f
internal const val INSERTION_STROKE_ALPHA = 0.45f

/** Window width from which the Assistant is an inline side column (iPadOS regular width). */
internal val TABLET_MIN_WIDTH = 760.dp

/** The Assistant column's width on a tablet: 38.2% of the window, at least 380dp; null on a phone. */
internal fun assistantSideColumnWidth(windowWidth: Dp): Dp? =
    if (windowWidth < TABLET_MIN_WIDTH) null else maxOf(380.dp, windowWidth * 0.382f)
