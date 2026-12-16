package com.rhymeai.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.statusBars
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.lifecycleScope
import androidx.navigation.compose.rememberNavController
import com.rhymeai.app.service.VoiceMemoRecordingService
import com.rhymeai.app.ui.components.LocalImeBottom
import com.rhymeai.app.ui.components.LocalNavBottom
import com.rhymeai.app.ui.components.LocalStatusBarTop
import com.rhymeai.app.ui.components.ProjectsDrawer
import com.rhymeai.app.ui.components.BackupSectionActions
import com.rhymeai.app.ui.components.BackupSectionState
import com.rhymeai.app.ui.components.QuarantineRow
import com.rhymeai.app.ui.components.RecordingAttentionRow
import com.rhymeai.app.ui.components.RecoveredDraftRow
import com.rhymeai.app.ui.components.RestoreOfferSheet
import com.rhymeai.app.ui.components.VoiceMemoRecordingBar
import androidx.compose.ui.Alignment
import com.rhymeai.app.service.VoiceMemoSession
import com.rhymeai.app.ui.components.SettingsDialog
import com.rhymeai.app.ui.components.TemplatesDialog
import com.rhymeai.app.ui.navigation.OneLinerAction
import com.rhymeai.app.ui.navigation.RhymeNavGraph
import com.rhymeai.app.ui.navigation.Routes
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.RhymeAITheme
import com.rhymeai.app.util.PronunciationDictionary
import com.rhymeai.app.util.ProsodyAnalyzer
import com.rhymeai.app.util.WordFrequency
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

@OptIn(ExperimentalComposeUiApi::class)
class MainActivity : ComponentActivity() {
    private val mainViewModel: MainViewModel by viewModels()

    private fun handleNavigationIntent(intent: Intent?) {
        if (intent?.action == VoiceMemoRecordingService.ACTION_OPEN_EDITOR) {
            mainViewModel.requestRecordingEditor()
        } else {
            setIntent(intent)
            OneLinerAction.parse(intent?.dataString)?.let(mainViewModel::requestOneLinerAction)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleNavigationIntent(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen().setKeepOnScreenCondition { !mainViewModel.initialized }
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) handleNavigationIntent(intent)
        lifecycleScope.launch(Dispatchers.IO) {
            runCatching {
                if (PronunciationDictionary.shared.wordCount == 0) {
                    assets.open("cmudict-rhymeai.tsv").use(PronunciationDictionary::initialize)
                }
            }.onFailure { error ->
                Log.w("RhymeAI", "Falling back to heuristic syllable counts; CMU dictionary failed to load.", error)
            }
            runCatching {
                if (!WordFrequency.shared.isLoaded) {
                    assets.open("word-frequency.txt").use(WordFrequency.shared::initialize)
                }
            }.onFailure { error ->
                Log.w("RhymeAI", "Word frequency list failed to load; rhyme candidates will use dictionary order.", error)
            }
            // Ready before the first word lookup or rhyme-constrained suggestion asks for it.
            val indexStart = SystemClock.elapsedRealtime()
            ProsodyAnalyzer.prepareRhymeIndex()
            Log.i("RhymeAI", "Rhyme index ready in ${SystemClock.elapsedRealtime() - indexStart} ms")
        }
        enableEdgeToEdge()
        setContent {
            val viewModel = mainViewModel
            RhymeAITheme(appearance = viewModel.appAppearance) {
                val darkSystemBars = viewModel.appAppearance.isDark
                // Activity edge-to-edge reapplies the OS appearance on configuration changes.
                DisposableEffect(window, darkSystemBars, LocalConfiguration.current) {
                    WindowInsetsControllerCompat(window, window.decorView).apply {
                        isAppearanceLightStatusBars = !darkSystemBars
                        isAppearanceLightNavigationBars = !darkSystemBars
                    }
                    onDispose {}
                }
                val density = LocalDensity.current
                val lifecycleOwner = LocalLifecycleOwner.current

                DisposableEffect(lifecycleOwner, viewModel) {
                    val observer = LifecycleEventObserver { _, event ->
                        if (event == Lifecycle.Event.ON_STOP) {
                            viewModel.onBackground()
                            viewModel.flushCurrentDraft()
                            viewModel.triggerBackgroundDriveSync()
                        }
                    }
                    lifecycleOwner.lifecycle.addObserver(observer)
                    onDispose {
                        lifecycleOwner.lifecycle.removeObserver(observer)
                    }
                }

                // Drive authorization consent screen. After the user approves,
                // retry the same action that requested consent (sync or restore).
                val driveAuthLauncher = rememberLauncherForActivityResult(
                    contract = ActivityResultContracts.StartIntentSenderForResult()
                ) { result ->
                    if (result.resultCode == Activity.RESULT_OK) {
                        viewModel.retryAfterDriveAuthorization()
                    } else {
                        viewModel.cancelDriveAuthorization()
                    }
                }

                androidx.compose.runtime.LaunchedEffect(viewModel.syncPendingIntent) {
                    val intent = viewModel.syncPendingIntent ?: return@LaunchedEffect
                    driveAuthLauncher.launch(
                        IntentSenderRequest.Builder(intent.intentSender).build()
                    )
                }
                val navigationBars = WindowInsets.navigationBars
                val imeInsets = WindowInsets.ime
                val statusBars = WindowInsets.statusBars
                val navBottom by remember(density, navigationBars) {
                    derivedStateOf {
                        with(density) { navigationBars.getBottom(density).toDp() }
                    }
                }
                val imeBottom by remember(density, imeInsets) {
                    derivedStateOf {
                        with(density) { imeInsets.getBottom(density).toDp() }
                    }
                }
                val topInset by remember(density, statusBars) {
                    derivedStateOf {
                        with(density) { statusBars.getTop(density).toDp() }
                    }
                }

                CompositionLocalProvider(
                    LocalNavBottom provides navBottom,
                    LocalImeBottom provides imeBottom,
                    LocalStatusBarTop provides topInset
                ) {
                    val navController = rememberNavController()
                    LaunchedEffect(viewModel.recordingEditorRequested, viewModel.initialized) {
                        if (viewModel.recordingEditorRequested && viewModel.initialized) {
                            viewModel.openRecordingEditor {
                                if (navController.currentDestination?.route != Routes.EDITOR) {
                                    navController.navigate(Routes.EDITOR) {
                                        launchSingleTop = true
                                        popUpTo(Routes.WELCOME) { inclusive = true }
                                    }
                                }
                            }
                        }
                    }

                    // Determine start destination
                    val startDest = if (viewModel.showStartMenu) Routes.WELCOME else Routes.EDITOR
                    // Rises over the editor like the iOS full-screen cover; a bare `if` popped it in with no motion.
                    // While it slides away it is inert and silent, and nothing beneath comes back until it is gone.
                    val animationsEnabled = LocalAnimationsEnabled.current
                    val oneLinersVisibility = remember { MutableTransitionState(viewModel.showOneLiners) }
                    oneLinersVisibility.targetState = viewModel.showOneLiners
                    val oneLinersShown = oneLinersVisibility.currentState || oneLinersVisibility.targetState
                    LaunchedEffect(oneLinersVisibility.isIdle, oneLinersVisibility.currentState) {
                        // Opened from the songs drawer: back returns there, once the screen has left.
                        if (oneLinersVisibility.isIdle && !oneLinersVisibility.currentState && viewModel.oneLinersOpenedFromDrawer) {
                            viewModel.oneLinersOpenedFromDrawer = false
                            viewModel.showProjectsDialog = true
                        }
                    }
                    val navModifier =
                        if (
                            oneLinersShown ||
                            viewModel.showProjectsDialog ||
                            viewModel.showTemplatesDialog ||
                            viewModel.showSettingsDialog
                        ) {
                            Modifier.clearAndSetSemantics {}
                        } else {
                            Modifier
                        }

                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .semantics {
                                testTagsAsResourceId = BuildConfig.BENCHMARK
                            }
                    ) {
                    RhymeNavGraph(
                        navController = navController,
                        viewModel = viewModel,
                        startDestination = startDest,
                        modifier = navModifier
                    )

                    viewModel.cloudAISharingRequest?.let { request ->
                        androidx.compose.material3.AlertDialog(
                            onDismissRequest = viewModel::cancelCloudAISharing,
                            title = { androidx.compose.material3.Text("Share ${request.scope.label.lowercase()} with ${request.provider.displayName}?") },
                            text = {
                                androidx.compose.material3.Text(
                                    "For ${request.purpose}, suggestions share the target line, theme and rhyme settings; rewrites share the selected passage; synonyms share the selected word and current line. " +
                                    (if (request.scope == CloudAISharingScope.WHOLE_SONG) "This request also shares your full lyric. " else "") +
                                    "Your API key is sent directly to ${request.provider.displayName} for authentication. Permission applies to this provider and scope. You can revoke it in Settings."
                                )
                            },
                            confirmButton = { androidx.compose.material3.TextButton(onClick = { viewModel.approveCloudAISharing(request) }, enabled = !viewModel.cloudAIConsentSaving) { androidx.compose.material3.Text("Allow sharing") } },
                            dismissButton = { androidx.compose.material3.TextButton(onClick = viewModel::cancelCloudAISharing) { androidx.compose.material3.Text("Cancel") } }
                        )
                    }

                    viewModel.visibleRestoreOffer?.let { offer ->
                        RestoreOfferSheet(
                            offer = offer,
                            backupPaused = viewModel.backupStatus is com.rhymeai.app.data.sync.BackupStatus.Paused,
                            onRestore = viewModel::acceptRestoreOffer,
                            onNotNow = viewModel::declineRestoreOffer
                        )
                    }

                    viewModel.persistenceError?.let { message ->
                        androidx.compose.material3.AlertDialog(
                            onDismissRequest = { viewModel.persistenceError = null },
                            title = { androidx.compose.material3.Text("Could not complete action") },
                            text = { androidx.compose.material3.Text(message) },
                            confirmButton = { androidx.compose.material3.TextButton(onClick = { viewModel.persistenceError = null }) { androidx.compose.material3.Text("OK") } }
                        )
                    }

                    // Handle dialog navigation to the editor without rebuilding it unnecessarily.
                    if (viewModel.showProjectsDialog) {
                        ProjectsDrawer(
                            projects = viewModel.projects,
                            trashedProjects = viewModel.trashedProjects,
                            currentProjectId = viewModel.currentProjectId,
                            onLoadProject = { project ->
                                viewModel.loadProject(project) {
                                if (navController.currentDestination?.route == Routes.EDITOR) {
                                    // State update only; keep the existing editor destination alive.
                                } else {
                                    navController.navigate(Routes.EDITOR) {
                                        launchSingleTop = true
                                        popUpTo(Routes.WELCOME) { inclusive = true }
                                    }
                                }
                                }
                            },
                            onNewProject = {
                                viewModel.newProject() {
                                if (navController.currentDestination?.route == Routes.EDITOR) {
                                    // State update only; keep the existing editor destination alive.
                                } else {
                                    navController.navigate(Routes.EDITOR) {
                                        launchSingleTop = true
                                        popUpTo(Routes.WELCOME) { inclusive = true }
                                    }
                                }
                                }
                            },
                            onDeleteProject = { id, onCommitted -> viewModel.moveProjectToTrash(id, onCommitted) },
                            onRestoreProject = { id, onCommitted -> viewModel.restoreTrashedProject(id, onCommitted) },
                            onPermanentlyDeleteProject = { viewModel.permanentlyDeleteTrashedProject(it) },
                            onPurgeExpiredTrash = { viewModel.purgeExpiredTrashedProjects() },
                            onRecordingPurgeIncomplete = viewModel::reportRecordingPurgeFailure,
                            onImportProject = { project ->
                                viewModel.importProject(project) {
                                if (navController.currentDestination?.route == Routes.EDITOR) {
                                    // State update only; keep the existing editor destination alive.
                                } else {
                                    navController.navigate(Routes.EDITOR) {
                                        launchSingleTop = true
                                        popUpTo(Routes.WELCOME) { inclusive = true }
                                    }
                                }
                                }
                            },
                            onDismiss = { viewModel.showProjectsDialog = false },
                            service = viewModel.voiceMemoService,
                            oneLiners = viewModel.oneLiners,
                            trashedOneLiners = viewModel.trashedOneLiners,
                            onOpenOneLiners = {
                                viewModel.oneLinersOpenedFromDrawer = true
                                viewModel.requestOneLinerAction(OneLinerAction.OPEN)
                            },
                            onRestoreOneLiner = viewModel::restoreOneLiner,
                            onDeleteOneLinerForever = viewModel::permanentlyDeleteOneLiner,
                            onOpenTemplates = { viewModel.showTemplatesDialog = true },
                            onMoveProjectsToTrash = viewModel::moveProjectsToTrash,
                            onRestoreProjects = viewModel::restoreTrashedProjects,
                            onRenameProject = viewModel::renameSong,
                            onSetNoteColor = viewModel::setSongNoteColor,
                            onSetTag = viewModel::setTagOnSongs,
                            dominantHand = viewModel.dominantHand
                        )
                    }

                    AnimatedVisibility(
                        visibleState = oneLinersVisibility,
                        enter = if (animationsEnabled) {
                            fadeIn(tween(DesignTokens.Motion.sheetPresentMillis, easing = DesignTokens.Motion.emphasizedEasing)) +
                                slideInVertically(tween(DesignTokens.Motion.sheetPresentMillis, easing = DesignTokens.Motion.emphasizedEasing)) { it }
                        } else EnterTransition.None,
                        exit = if (animationsEnabled) {
                            fadeOut(tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing)) +
                                slideOutVertically(tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing)) { it }
                        } else ExitTransition.None
                    ) {
                        val leaving = !oneLinersVisibility.targetState
                        // Keys are judged on the live flag, so a hardware keyboard is shut out from the
                        // moment Back lands, before this recomposes; taps and talkback once it has.
                        Box(
                            Modifier.onPreviewKeyEvent { !viewModel.showOneLiners }
                                .then(if (leaving) Modifier.clearAndSetSemantics {} else Modifier)
                        ) {
                            com.rhymeai.app.ui.screens.OneLinersScreen(
                                viewModel = viewModel,
                                onBack = { viewModel.showOneLiners = false }
                            )
                            if (leaving) {
                                // A tap on the outgoing Record control would start a take nobody can see.
                                Box(
                                    Modifier.matchParentSize().clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = null,
                                        onClick = {}
                                    )
                                )
                            }
                        }
                    }

                    if (viewModel.showTemplatesDialog) {
                        TemplatesDialog(
                            onSelectTemplate = { name, theme, lyrics ->
                                viewModel.applyTemplate(name, theme, lyrics) {
                                if (navController.currentDestination?.route == Routes.EDITOR) {
                                    // State update only; keep the existing editor destination alive.
                                } else {
                                    navController.navigate(Routes.EDITOR) {
                                        launchSingleTop = true
                                        popUpTo(Routes.WELCOME) { inclusive = true }
                                    }
                                }
                                }
                            },
                            onDismiss = { viewModel.showTemplatesDialog = false }
                        )
                    }

                    if (viewModel.showSettingsDialog) {
                        // Backup settings' recovery lists are read each time Settings opens.
                        LaunchedEffect(Unit) { viewModel.refreshBackupRecovery() }
                        SettingsDialog(
                            currentAppearance = viewModel.appAppearance,
                            onAppearanceChange = viewModel::setAppAppearance,
                            apiKeyPresence = viewModel.apiKeyPresence,
                            currentProvider = viewModel.selectedProvider,
                            currentModel = viewModel.selectedModel,
                            localModelLoading = viewModel.localModelLoading,
                            localModelLoaded = viewModel.localModelLoaded,
                            localModelPath = viewModel.localModelPath,
                            localModelError = viewModel.localModelError,
                            savedLocalModels = viewModel.savedLocalModels,
                            selectedLocalModelId = viewModel.selectedLocalModelId,
                            onApplyAISettings = viewModel::applyAISettings,
                            hasCloudAISharingConsent = viewModel::hasCloudAISharingConsent,
                            onCloudAISharingConsentChange = viewModel::setCloudAISharingConsent,
                            onSelectSavedLocalModel = viewModel::selectSavedLocalModel,
                            onUnloadLocalModel = { viewModel.unloadLocalModel() },
                            gemmaDownloadingModel = viewModel.gemmaDownloadingModel,
                            gemmaDownloadProgress = viewModel.gemmaDownloadProgress,
                            gemmaDownloadVerifying = viewModel.gemmaDownloadVerifying,
                            gemmaDownloadError = viewModel.gemmaDownloadError,
                            gemmaLastDownloadAttempt = viewModel.gemmaLastDownloadAttempt,
                            gemmaDownloadRevision = viewModel.gemmaDownloadRevision,
                            verifiedGemmaFileNames = viewModel.verifiedGemmaFileNames,
                            onStartGemmaDownload = { viewModel.startGemmaDownload(it) },
                            onUseDownloadedGemma = { viewModel.useDownloadedGemmaFromSettings(it) },
                            onDeleteDownloadedGemma = { viewModel.deleteDownloadedGemma(it) },
                            gemmaDeletingModel = viewModel.gemmaDeletingModel,
                            onDeleteCustomLocalModel = viewModel::deleteCustomLocalModel,
                            customModelDeletingId = viewModel.customModelDeletingId,
                            localModelInstalling = viewModel.localModelInstalling,
                            localModelImportError = viewModel.localModelImportError,
                            localModelInstallCompletions = viewModel.localModelInstallCompletions,
                            onImportLocalModel = viewModel::importLocalModel,
                            onClearLocalModelImportError = viewModel::clearLocalModelImportError,
                            localModelGenerating = viewModel.isLoading || viewModel.rewriteLoading ||
                                viewModel.inspectorSynonymsLoading,
                            backup = BackupSectionState(
                                status = viewModel.backupStatus,
                                notice = viewModel.backupNotice,
                                busyLabel = viewModel.backupBusyLabel,
                                legacyBackupPresent = viewModel.legacyBackupPresent,
                                migrationInProgress = viewModel.migrationInProgress,
                                migrationError = viewModel.migrationError,
                                emptyBackupConfirm = viewModel.emptyBackupConfirm,
                                revisions = viewModel.backupRevisions,
                                chosenRevision = viewModel.chosenRevision,
                                recoveredDrafts = viewModel.recoveredSongs.map { kept ->
                                    RecoveredDraftRow(recoveredSongKey(kept), kept.project.title.ifBlank { "Untitled song" }, kept.project.lyrics)
                                },
                                oversizedRecordings = viewModel.oversizedRecordingCount,
                                recordingsNeedingAttention = viewModel.recordingsNeedingAttention.map { file ->
                                    RecordingAttentionRow(file.path, viewModel.recordingAttentionLabel(file.parentFile?.name.orEmpty(), file.name))
                                },
                                quarantined = viewModel.quarantinedRecordings.map { item ->
                                    QuarantineRow(
                                        item.file.path,
                                        viewModel.recordingAttentionLabel(item.projectId, item.file.name),
                                        "Set aside " + java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM).format(java.util.Date(item.movedAt))
                                    )
                                }
                            ),
                            backupActions = remember(viewModel) {
                                BackupSectionActions(
                                    onConnect = viewModel::connectDrive,
                                    onDisconnect = viewModel::disconnectDrive,
                                    onBackUpNow = viewModel::backUpNow,
                                    onRestore = viewModel::restoreFromBackup,
                                    onMigrate = viewModel::migrateLegacyBackup,
                                    exportFileName = viewModel::exportFileName,
                                    onExport = viewModel::exportBackup,
                                    onImport = viewModel::importBackup,
                                    onConfirmEmptyBackup = viewModel::confirmEmptyBackup,
                                    onCancelEmptyBackup = viewModel::cancelEmptyBackup,
                                    onListRevisions = viewModel::listBackupRevisions,
                                    onCloseRevisions = viewModel::closeBackupRevisions,
                                    onChooseRevision = viewModel::chooseBackupRevision,
                                    onRecoverRevision = viewModel::recoverBackupRevision,
                                    onRestoreDraft = { key -> viewModel.recoveredSongs.firstOrNull { recoveredSongKey(it) == key }?.let(viewModel::restoreRecoveredSong) },
                                    onDismissDraft = { key -> viewModel.recoveredSongs.firstOrNull { recoveredSongKey(it) == key }?.let(viewModel::dismissRecoveredSong) },
                                    onKeepSeparately = { key -> viewModel.recordingsNeedingAttention.firstOrNull { it.path == key }?.let(viewModel::keepRecordingSeparately) },
                                    onRestoreQuarantined = { key -> viewModel.quarantinedRecordings.firstOrNull { it.file.path == key }?.let(viewModel::restoreQuarantinedRecording) },
                                    onDeleteQuarantined = { key -> viewModel.quarantinedRecordings.firstOrNull { it.file.path == key }?.let(viewModel::deleteQuarantinedRecordingForever) }
                                )
                            },
                            // Editor toggles — each change is persisted via viewModel.persistEditorToggles().
                            useWholeSongContext = viewModel.useWholeSongContext,
                            onWholeSongContextChange = viewModel::saveUseWholeSongContext,
                            isStressPreviewEnabled = viewModel.isStressPreviewEnabled,
                            onStressPreviewChange = { viewModel.isStressPreviewEnabled = it; viewModel.persistEditorToggles() },
                            isHighlightEnabled = viewModel.isHighlightEnabled,
                            onHighlightChange = { viewModel.isHighlightEnabled = it; viewModel.persistEditorToggles() },
                            isSyllableColoringEnabled = viewModel.isSyllableColoringEnabled,
                            onSyllableColoringChange = { viewModel.isSyllableColoringEnabled = it; viewModel.persistEditorToggles() },
                            isRhymeHighlightEnabled = viewModel.isRhymeHighlightEnabled,
                            onRhymeHighlightChange = { viewModel.isRhymeHighlightEnabled = it; viewModel.persistEditorToggles() },
                            isBeatGridEnabled = viewModel.isBeatGridEnabled,
                            onBeatGridChange = { viewModel.isBeatGridEnabled = it; viewModel.persistEditorToggles() },
                            dominantHand = viewModel.dominantHand,
                            onDominantHandChange = viewModel::setDominantHand,
                            oneLinerInstantAction = viewModel.oneLinerInstantAction,
                            onOneLinerInstantActionChange = viewModel::saveOneLinerInstantAction,
                            editorFontSizeSp = viewModel.editorFontSizeSp,
                            onEditorFontSizeChange = viewModel::setEditorFontSize,
                            openAiSetup = viewModel.settingsOpensAiSetup,
                            onDismiss = viewModel::dismissSettings
                        )
                    }

                    // A take keeps recording off its editor; the bar keeps Open Song and Stop in reach.
                    val memoService = viewModel.voiceMemoService
                    VoiceMemoRecordingBar(
                        visible = VoiceMemoSession.showsRecordingBar(
                            isRecording = memoService.isRecording,
                            recordingProjectId = memoService.recordingProjectId,
                            offEditorScreen = viewModel.showStartMenu || viewModel.showProjectsDialog ||
                                viewModel.showTemplatesDialog || viewModel.showSettingsDialog,
                            oneLinersShown = oneLinersShown
                        ),
                        songTitle = viewModel.voiceMemoRecordingSongTitle.orEmpty(),
                        elapsedMs = memoService.recordingElapsedMs,
                        onOpenSong = viewModel::requestRecordingEditor,
                        onStop = viewModel::stopVoiceMemo,
                        modifier = Modifier.align(Alignment.BottomCenter)
                    )
                    }
                }
            }
        }
    }
}

/** A stable key for a kept-aside song row. */
internal fun recoveredSongKey(kept: com.rhymeai.app.data.repository.RecoveredSong): String =
    "${kept.project.id}:${kept.keptAt}:${kept.wasInTrash}:${kept.trashedAt}"
