package com.rhymeai.app.ui.components

import com.rhymeai.app.data.sync.backupStatusLine
import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import kotlinx.coroutines.launch
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.FileOpen
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenu
import androidx.compose.material3.ExposedDropdownMenuAnchorType
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.Surface
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import com.rhymeai.app.data.model.AppAppearance
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.model.SavedLocalModel
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.LocalAppearancePlaceholder
import com.rhymeai.app.ui.theme.subtleColorFor
import java.io.File

internal data class AISettingsDraft(
    val provider: AIProvider? = null,
    val model: AIModel? = null,
    val geminiKey: String = "",
    val openaiKey: String = "",
    val claudeKey: String = "",
    val keysToRemove: Set<AIProvider> = emptySet()
) {
    fun clearSelectionOnLocalInstall(): AISettingsDraft = copy(provider = null, model = null)

    fun hasPendingChanges(currentProvider: AIProvider, currentModel: AIModel): Boolean =
        hasPendingAISettings(
            currentProvider = currentProvider,
            currentModel = currentModel,
            draftProvider = provider ?: currentProvider,
            draftModel = model ?: currentModel,
            keyDrafts = listOf(geminiKey, openaiKey, claudeKey),
            keysToRemove = keysToRemove
        )
}

internal fun hasPendingAISettings(
    currentProvider: AIProvider,
    currentModel: AIModel,
    draftProvider: AIProvider,
    draftModel: AIModel,
    keyDrafts: List<String>,
    keysToRemove: Set<AIProvider>
): Boolean = draftProvider != currentProvider || draftModel != currentModel ||
    keyDrafts.any(String::isNotBlank) || keysToRemove.isNotEmpty()

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
internal fun SettingsDialog(
    currentAppearance: AppAppearance,
    onAppearanceChange: (AppAppearance) -> Unit,
    apiKeyPresence: Map<String, Boolean>,
    currentProvider: AIProvider,
    currentModel: AIModel,
    localModelLoading: Boolean,
    localModelLoaded: Boolean,
    localModelPath: String?,
    localModelError: String?,
    savedLocalModels: List<SavedLocalModel>,
    selectedLocalModelId: String?,
    onApplyAISettings: suspend (AIProvider, AIModel, Map<AIProvider, String>) -> Result<Unit>,
    hasCloudAISharingConsent: (AIProvider, com.rhymeai.app.CloudAISharingScope) -> Boolean = { _, _ -> false },
    onCloudAISharingConsentChange: (AIProvider, com.rhymeai.app.CloudAISharingScope, Boolean) -> Unit = { _, _, _ -> },
    onSelectSavedLocalModel: (String) -> Unit,
    onUnloadLocalModel: () -> Unit,
    // Gemma download state lives in MainViewModel so it survives leaving this
    // screen; the dialog only renders it and forwards intents.
    gemmaDownloadingModel: GemmaDownload? = null,
    gemmaDownloadProgress: Float? = null,
    gemmaDownloadVerifying: Boolean = false,
    gemmaDownloadError: String? = null,
    gemmaLastDownloadAttempt: GemmaDownload? = null,
    gemmaDownloadRevision: Int = 0,
    verifiedGemmaFileNames: Set<String> = emptySet(),
    onStartGemmaDownload: (GemmaDownload) -> Unit = {},
    onUseDownloadedGemma: (GemmaDownload) -> Unit = {},
    onDeleteDownloadedGemma: (GemmaDownload) -> Unit = {},
    gemmaDeletingModel: GemmaDownload? = null,
    // A custom import or a "Use" runs in MainViewModel so closing Settings does not cancel it;
    // the dialog renders its state and follows its completions.
    localModelInstalling: Boolean = false,
    localModelImportError: String? = null,
    localModelInstallCompletions: Int = 0,
    onImportLocalModel: (Uri) -> Unit = {},
    onClearLocalModelImportError: () -> Unit = {},
    // True while a suggestion, rewrite or synonym request is running on the local model.
    localModelGenerating: Boolean = false,
    // Backup
    backup: BackupSectionState = BackupSectionState(),
    backupActions: BackupSectionActions = BackupSectionActions(),
    // Editor toggles — moved from AssistantPanel to Settings so the panel stays clean.
    useWholeSongContext: Boolean = false,
    onWholeSongContextChange: (Boolean) -> Unit = {},
    isStressPreviewEnabled: Boolean = false,
    onStressPreviewChange: (Boolean) -> Unit = {},
    isHighlightEnabled: Boolean = true,
    onHighlightChange: (Boolean) -> Unit = {},
    isSyllableColoringEnabled: Boolean = true,
    onSyllableColoringChange: (Boolean) -> Unit = {},
    isRhymeHighlightEnabled: Boolean = false,
    onRhymeHighlightChange: (Boolean) -> Unit = {},
    isBeatGridEnabled: Boolean = false,
    onBeatGridChange: (Boolean) -> Unit = {},
    dominantHand: DominantHand = DominantHand.RIGHT,
    onDominantHandChange: (DominantHand) -> Unit = {},
    /** Opened from "Set up model": AI setup starts expanded. */
    initialAiSetupExpanded: Boolean = false,
    onDismiss: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val placeholderColor = LocalAppearancePlaceholder.current
    val subtleColor = subtleColorFor(appearance)
    val outlineStrongColor = outlineStrongColorFor(appearance)
    val context = LocalContext.current
    val animationsEnabled = com.rhymeai.app.ui.theme.LocalAnimationsEnabled.current

    // Read total RAM once — used to show which Gemma model fits this device.
    val deviceTotalRamBytes = remember(context) {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val info = ActivityManager.MemoryInfo()
        am.getMemoryInfo(info)
        info.totalMem
    }
    val recommendedModel = remember(deviceTotalRamBytes) {
        recommendedGemmaModel(deviceTotalRamBytes)
    }

    // "General" = 0, "Editor" = 1 — which tab of the settings dialog is shown.
    var settingsTab by remember { mutableStateOf(0) }
    var activeHelp by remember { mutableStateOf<FeatureHelp?>(null) }

    activeHelp?.let { help ->
        FeatureHelpDialog(help = help, onDismiss = { activeHelp = null })
    }

    var draft by remember { mutableStateOf(AISettingsDraft()) }
    val selectedProvider = draft.provider ?: currentProvider
    val selectedModel = draft.model ?: currentModel
    var showKey by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    var applyingAISettings by remember { mutableStateOf(false) }
    var applyAIError by remember { mutableStateOf<String?>(null) }
    var confirmClose by remember { mutableStateOf(false) }
    val pendingAISettings = draft.hasPendingChanges(currentProvider, currentModel)
    var aiSetupExpanded by remember { mutableStateOf(initialAiSetupExpanded) }
    var aboutExpanded by remember { mutableStateOf(false) }
    var modelExpanded by remember { mutableStateOf(false) }

    // Progressive disclosure: Backup collapses to a single header row
    // until the user opens it — General stays scannable.
    var syncSectionExpanded by remember { mutableStateOf(false) }

    // Local model import or "Use" in progress, and the last import failure.
    val copyingFile = localModelInstalling
    val copyError = localModelImportError
    val coroutineScope = rememberCoroutineScope()

    // An import or "Use" that selects its model while Settings is open switches the
    // active provider to Local, so clear any stale provider/model draft while keeping typed keys.
    val installCompletionsAtOpen = remember { localModelInstallCompletions }
    LaunchedEffect(localModelInstallCompletions) {
        if (localModelInstallCompletions != installCompletionsAtOpen) {
            draft = draft.clearSelectionOnLocalInstall()
            saved = true
            applyAIError = null
        }
    }

    var gemmaToDelete by remember { mutableStateOf<GemmaDownload?>(null) }
    gemmaToDelete?.let { model ->
        val installedBytes = remember(model) { File(context.filesDir, model.fileName).length() }
        AlertDialog(
            onDismissRequest = { gemmaToDelete = null },
            title = { Text("Delete ${model.label}?") },
            text = { Text("Frees ${formatFileSize(installedBytes)} on this device. You can download it again later.") },
            confirmButton = {
                TextButton(onClick = {
                    gemmaToDelete = null
                    onClearLocalModelImportError() // an older import error must not hide a delete failure
                    onDeleteDownloadedGemma(model)
                }) {
                    Text("Delete", color = colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { gemmaToDelete = null }) { Text("Cancel") }
            }
        )
    }

    val filePicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        uri?.let(onImportLocalModel)
    }

    val textFieldColors = OutlinedTextFieldDefaults.colors(
        unfocusedBorderColor = outlineStrongColor,
        focusedBorderColor = colorScheme.primary,
        unfocusedContainerColor = colorScheme.surfaceContainerLow,
        focusedContainerColor = colorScheme.surfaceContainerLow,
        cursorColor = colorScheme.primary,
        unfocusedTextColor = colorScheme.onSurface,
        focusedTextColor = colorScheme.onSurface,
        unfocusedPlaceholderColor = placeholderColor,
        focusedPlaceholderColor = placeholderColor
    )

    val pageTransition = remember { MutableTransitionState(false).apply { targetState = true } }
    var isClosing by remember { mutableStateOf(false) }
    fun closePage() {
        if (isClosing) return
        isClosing = true
        pageTransition.targetState = false
    }
    fun requestClose() {
        if (applyingAISettings || isClosing) return
        if (pendingAISettings) confirmClose = true else closePage()
    }
    fun applyAISettings(closeAfterApply: Boolean = false) {
        if (applyingAISettings || isClosing) return
        applyingAISettings = true
        applyAIError = null
        saved = false
        val submittedDraft = draft
        val submittedProvider = selectedProvider
        val submittedModel = if (submittedProvider == AIProvider.LOCAL) {
            AIModel.LOCAL_MODEL
        } else {
            selectedModel.takeIf { it.provider == submittedProvider }
                ?: AIModel.modelsForProvider(submittedProvider).first()
        }
        val keyUpdates = buildMap {
            if (submittedDraft.geminiKey.isNotBlank()) put(AIProvider.GEMINI, submittedDraft.geminiKey.trim())
            if (submittedDraft.openaiKey.isNotBlank()) put(AIProvider.OPENAI, submittedDraft.openaiKey.trim())
            if (submittedDraft.claudeKey.isNotBlank()) put(AIProvider.CLAUDE, submittedDraft.claudeKey.trim())
            submittedDraft.keysToRemove.forEach { put(it, "") }
        }
        coroutineScope.launch {
            try {
                onApplyAISettings(submittedProvider, submittedModel, keyUpdates)
                    .onSuccess {
                        if (draft == submittedDraft) {
                            draft = AISettingsDraft()
                            saved = true
                            if (closeAfterApply) closePage()
                        }
                    }.onFailure {
                        applyAIError = "AI settings could not be applied. Your changes are still here."
                    }
            } finally {
                applyingAISettings = false
            }
        }
    }
    LaunchedEffect(pageTransition.isIdle, pageTransition.currentState, isClosing) {
        if (isClosing && pageTransition.isIdle && !pageTransition.currentState) {
            onDismiss()
        }
    }

    BackHandler(onBack = ::requestClose)

    if (confirmClose) {
        AlertDialog(
            onDismissRequest = { confirmClose = false },
            title = { Text("Unsaved AI settings") },
            text = { Text("Apply your changes before closing Settings?") },
            confirmButton = {
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End
                ) {
                    TextButton(onClick = { confirmClose = false }) { Text("Keep editing") }
                    TextButton(onClick = {
                        confirmClose = false
                        closePage()
                    }) { Text("Discard", color = colorScheme.error) }
                    TextButton(onClick = {
                        confirmClose = false
                        applyAISettings(closeAfterApply = true)
                    }) { Text("Apply") }
                }
            }
        )
    }

    val aiSettingsStatus = applyAIError ?: when {
        applyingAISettings -> "Applying AI settings…"
        pendingAISettings -> "Unsaved AI changes"
        else -> null
    }

        Box(modifier = Modifier.fillMaxSize()) {
            AnimatedVisibility(
                visibleState = pageTransition,
                enter = fadeIn(animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.pageFadeMillis else 0, easing = DesignTokens.Motion.standardEasing)),
                exit = fadeOut(animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.pageFadeMillis else 0, easing = DesignTokens.Motion.exitEasing))
            ) {
                Surface(
                    modifier = Modifier
                        .fillMaxSize()
                        .appWritingSurface()
                        .imePadding()
                        .pointerInput(Unit) { detectTapGestures(onTap = {}) }
                        .semantics {
                            paneTitle = "Settings"
                            contentDescription = "Settings page"
                        },
                    shape = RoundedCornerShape(0.dp),
                    color = Color.Transparent,
                    contentColor = colorScheme.onSurface,
                    tonalElevation = 0.dp
                ) {
                    FrostedTopBarContainer(
                        modifier = Modifier.fillMaxSize(),
                        topBar = {
                            // Tablets: the page keeps a readable measure, centred (phones fill the width).
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .wrapContentWidth(Alignment.CenterHorizontally)
                                    .widthIn(max = DesignTokens.Drawer.expandedWidth)
                                    .statusBarsPadding()
                                    .padding(horizontal = DesignTokens.Rhythm.standard)
                                    .padding(top = DesignTokens.Rhythm.standard, bottom = DesignTokens.Rhythm.related)
                            ) {
                                // Header
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(
                                            Icons.Default.Settings,
                                            null,
                                            tint = colorScheme.primary,
                                            modifier = Modifier.size(DesignTokens.Rhythm.standard)
                                        )
                                        Text(
                                            "Settings",
                                            fontWeight = FontWeight.Medium,
                                            fontSize = 21.sp,
                                            color = colorScheme.onSurface
                                        )
                                    }
                                    IconButton(onClick = ::requestClose, enabled = !applyingAISettings) {
                                        Icon(Icons.Default.Close, contentDescription = "Close", tint = colorScheme.onSurfaceVariant)
                                    }
                                }

                                aiSettingsStatus?.let {
                                    Text(
                                        it,
                                        color = if (applyAIError != null) colorScheme.error else colorScheme.onSurfaceVariant,
                                        style = MaterialTheme.typography.bodySmall,
                                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }
                                    )
                                }
                                Spacer(Modifier.height(DesignTokens.Rhythm.standard))

                                // General | Editor tab switcher
                                SlidingSegmentedControl(
                                    labels = listOf("General", "Editor"),
                                    selectedIndex = settingsTab,
                                    onSelect = { settingsTab = it },
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }
                        }
                    ) { topPadding ->
                        // Only the tab content scrolls; header and tabs stay pinned above the frosted edge.
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState())
                                .wrapContentWidth(Alignment.CenterHorizontally)
                                .widthIn(max = DesignTokens.Drawer.expandedWidth)
                                .padding(horizontal = DesignTokens.Rhythm.standard)
                                .padding(
                                    top = topPadding + DesignTokens.Rhythm.tight,
                                    bottom = navigationBarBottomPadding(extra = DesignTokens.Rhythm.section)
                                )
                        ) {

                if (settingsTab == 1) {
                    // ── Editor tab ────────────────────────────────────────────
                    // The six toggles previously living in the assistant panel,
                    // now here so the panel stays focused on generation controls.
                    Text(
                        "Dominant hand",
                        fontSize = DesignTokens.Typography.caption,
                        fontWeight = FontWeight.SemiBold,
                        color = colorScheme.onSurface,
                        modifier = Modifier.semantics { heading() }
                    )
                    Spacer(Modifier.height(DesignTokens.Spacing.sm))
                    // Physical sides: Left reads on the left in right-to-left locales too.
                    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                        SlidingSegmentedControl(
                            labels = DominantHand.entries.map { it.displayName },
                            selectedIndex = DominantHand.entries.indexOf(dominantHand),
                            onSelect = { onDominantHandChange(DominantHand.entries[it]) },
                            modifier = Modifier.fillMaxWidth().testTag("dominantHandSelector")
                        )
                    }
                    Spacer(Modifier.height(DesignTokens.Rhythm.related))
                    EditorTogglesSection(
                        useWholeSongContext = useWholeSongContext,
                        onWholeSongContextChange = onWholeSongContextChange,
                        isStressPreviewEnabled = isStressPreviewEnabled,
                        onStressPreviewChange = onStressPreviewChange,
                        isHighlightEnabled = isHighlightEnabled,
                        onHighlightChange = onHighlightChange,
                        isSyllableColoringEnabled = isSyllableColoringEnabled,
                        onSyllableColoringChange = onSyllableColoringChange,
                        isRhymeHighlightEnabled = isRhymeHighlightEnabled,
                        onRhymeHighlightChange = onRhymeHighlightChange,
                        isBeatGridEnabled = isBeatGridEnabled,
                        onBeatGridChange = onBeatGridChange,
                        onHelp = { activeHelp = it },
                        colorScheme = colorScheme
                    )
                } else {
                // ── General tab (existing content) ────────────────────────────

                AppearanceSelector(
                    currentAppearance = currentAppearance,
                    onAppearanceChange = onAppearanceChange,
                    modifier = Modifier.fillMaxWidth()
                )

                Spacer(Modifier.height(DesignTokens.Rhythm.section))

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(
                            role = Role.Button,
                            onClickLabel = if (aiSetupExpanded) "Collapse AI & Models" else "Expand AI & Models"
                        ) { aiSetupExpanded = !aiSetupExpanded }
                        .semantics { stateDescription = if (aiSetupExpanded) "Expanded" else "Collapsed" }
                        .heightIn(min = DesignTokens.Touch.minTarget),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            "AI & Models",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            color = colorScheme.onSurfaceVariant,
                            modifier = Modifier.semantics { heading() }
                        )
                        Text(
                            "${selectedProvider.displayName} · ${if (selectedProvider == AIProvider.LOCAL) "On-device model" else selectedModel.displayName}",
                            fontSize = 12.sp,
                            color = subtleColor,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    DisclosureChevron(
                        aiSetupExpanded,
                        description = null,
                        tint = colorScheme.onSurfaceVariant
                    )
                }

                DisclosureContent(aiSetupExpanded) {
                Column(Modifier.fillMaxWidth()) {
                Spacer(Modifier.height(DesignTokens.Spacing.sm))
                if (selectedProvider != AIProvider.LOCAL) {
                    Text("Sharing with ${selectedProvider.displayName}", fontWeight = FontWeight.Medium, color = colorScheme.onSurface)
                    Text(
                        "Suggestions send your target line, theme and rhyme settings. Rewrites send the selected passage. Synonyms send the selected word and its current line. Whole Song Context also sends the full lyric for suggestions and rewrites. API keys are stored encrypted on this device and sent to the selected provider for authentication. You can revoke sharing below.",
                        color = colorScheme.onSurfaceVariant,
                        fontSize = DesignTokens.Typography.caption
                    )
                    com.rhymeai.app.CloudAISharingScope.entries.forEach { scope ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Allow ${scope.label.lowercase()}", modifier = Modifier.weight(1f), color = colorScheme.onSurface)
                            Switch(
                                checked = hasCloudAISharingConsent(selectedProvider, scope),
                                onCheckedChange = { onCloudAISharingConsentChange(selectedProvider, scope, it) },
                                modifier = Modifier.semantics { contentDescription = "Allow ${scope.label.lowercase()} with ${selectedProvider.displayName}" }
                            )
                        }
                    }
                    Spacer(Modifier.height(DesignTokens.Spacing.md))
                }
                Text("AI Provider", fontSize = 14.sp, fontWeight = FontWeight.Medium, color = colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(8.dp))

                SlidingSegmentedControl(
                    labels = AIProvider.entries.map { it.displayName },
                    selectedIndex = AIProvider.entries.indexOf(selectedProvider),
                    onSelect = { index ->
                        val provider = AIProvider.entries[index]
                        val models = AIModel.modelsForProvider(provider)
                        val nextModel = if (selectedModel.provider != provider && models.isNotEmpty()) {
                            if (currentModel.provider == provider) null else models.first()
                        } else {
                            draft.model
                        }
                        draft = draft.copy(
                            provider = provider.takeUnless { it == currentProvider },
                            model = nextModel
                        )
                        saved = false
                    },
                    modifier = Modifier.fillMaxWidth(),
                    fontSize = 12.sp
                )

                Spacer(Modifier.height(DesignTokens.Rhythm.section))

                AnimatedContent(
                    targetState = selectedProvider,
                    contentAlignment = Alignment.TopStart,
                    transitionSpec = {
                        ContentTransform(
                            targetContentEnter = fadeIn(
                                animationSpec = tween(
                                    durationMillis = if (animationsEnabled) DesignTokens.Motion.standardMillis else 0,
                                    easing = DesignTokens.Motion.standardEasing
                                )
                            ),
                            initialContentExit = fadeOut(
                                animationSpec = tween(
                                    durationMillis = if (animationsEnabled) DesignTokens.Motion.standardMillis else 0,
                                    easing = DesignTokens.Motion.standardEasing
                                )
                            ),
                            sizeTransform = SizeTransform(clip = false) { _, _ ->
                                tween(
                                    durationMillis = if (animationsEnabled) DesignTokens.Motion.standardMillis else 0,
                                    easing = DesignTokens.Motion.standardEasing
                                )
                            }
                        )
                    },
                    label = "settingsProviderContent"
                ) { providerForContent ->
                    Column(modifier = Modifier.fillMaxWidth()) {
                        if (providerForContent == AIProvider.LOCAL) {
                            // Local model section
                            Text("On-Device Model", fontSize = 14.sp, fontWeight = FontWeight.Medium, color = colorScheme.onSurfaceVariant)
                            Spacer(Modifier.height(4.dp))
                            Text(
                                "Load a Gemma GGUF model to run AI entirely on your device. No data leaves your phone. You can choose your own Gemma file or download a recommended one from Hugging Face; other model families are not supported.",
                                fontSize = 12.sp,
                                color = subtleColor,
                                lineHeight = 16.sp
                            )

                            Spacer(Modifier.height(12.dp))

                            if (savedLocalModels.isNotEmpty()) {
                                Text(
                                    "Saved Models",
                                    fontSize = DesignTokens.Typography.caption,
                                    fontWeight = FontWeight.Medium,
                                    color = colorScheme.onSurfaceVariant
                                )
                                Spacer(Modifier.height(8.dp))
                                savedLocalModels.forEach { model ->
                                    key(model.id) {
                                        val isSelected = model.id == selectedLocalModelId
                                        val selectionFill by animateColorAsState(
                                            targetValue = if (isSelected) colorScheme.primary.copy(alpha = 0.08f) else Color.Transparent,
                                            animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0),
                                            label = "savedModelSelectionFill"
                                        )
                                        val selectionBorder by animateColorAsState(
                                            targetValue = if (isSelected) colorScheme.primary else colorScheme.outline,
                                            animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0),
                                            label = "savedModelSelectionBorder"
                                        )
                                        OutlinedButton(
                                            onClick = { onSelectSavedLocalModel(model.id) },
                                            enabled = !localModelLoading && !copyingFile && gemmaDownloadingModel == null && gemmaDeletingModel == null,
                                            modifier = Modifier.fillMaxWidth(),
                                            shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                            colors = ButtonDefaults.outlinedButtonColors(
                                                containerColor = selectionFill,
                                                disabledContainerColor = selectionFill
                                            ),
                                            border = BorderStroke(1.dp, selectionBorder)
                                        ) {
                                            Icon(
                                                if (isSelected) Icons.Default.CheckCircle else Icons.Default.FileOpen,
                                                null,
                                                modifier = Modifier.size(18.dp)
                                            )
                                            Text(
                                                model.displayName,
                                                modifier = Modifier.weight(1f).padding(start = 8.dp),
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            Text(if (isSelected) "Selected" else "Select", fontSize = 12.sp)
                                        }
                                        Spacer(Modifier.height(8.dp))
                                    }
                                }
                            }

                            // Model status
                            val loadedModelVisible = localModelLoaded && localModelPath != null
                            val loadedStatusContent: @Composable () -> Unit = {
                                Column {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .background(colorScheme.tertiaryContainer, RoundedCornerShape(DesignTokens.Radius.lg))
                                            .border(1.dp, colorScheme.tertiary, RoundedCornerShape(DesignTokens.Radius.lg))
                                            .padding(12.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(Icons.Default.CheckCircle, null, tint = colorScheme.onTertiaryContainer, modifier = Modifier.size(18.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text("Model loaded", fontSize = DesignTokens.Typography.caption, fontWeight = FontWeight.Medium, color = colorScheme.onTertiaryContainer)
                                            Text(
                                                savedLocalModels.firstOrNull { it.id == selectedLocalModelId }
                                                    ?.displayName ?: localModelPath.orEmpty().substringAfterLast("/"),
                                                fontSize = 12.sp,
                                                color = colorScheme.onTertiaryContainer.copy(alpha = 0.8f),
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    }

                                    Spacer(Modifier.height(8.dp))

                                    OutlinedButton(
                                        onClick = onUnloadLocalModel,
                                        enabled = loadedModelVisible,
                                        modifier = Modifier.fillMaxWidth(),
                                        shape = RoundedCornerShape(DesignTokens.Radius.lg)
                                    ) {
                                        Text("Unload Model")
                                    }
                                }
                            }
                            if (animationsEnabled) {
                                AnimatedVisibility(
                                    visible = loadedModelVisible,
                                    enter = expandVertically(
                                        tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing),
                                        expandFrom = Alignment.Top
                                    ),
                                    exit = shrinkVertically(
                                        tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing),
                                        shrinkTowards = Alignment.Top
                                    ) + fadeOut(tween(0))
                                ) {
                                    loadedStatusContent()
                                }
                            } else if (loadedModelVisible) {
                                loadedStatusContent()
                            }

                            run {
                                // Recommended model downloads
                                Text("Recommended Downloads", fontSize = DesignTokens.Typography.caption, fontWeight = FontWeight.Medium, color = colorScheme.onSurfaceVariant)
                                Spacer(Modifier.height(8.dp))

                                GEMMA_DOWNLOADS.forEach { model ->
                                    val installedFile = File(context.filesDir, model.fileName)
                                    val installedError = remember(gemmaDownloadRevision, model.fileName) {
                                        validateDownloadedGemma(model, installedFile)
                                    }
                                    val isInstalled = installedError == null &&
                                        model.fileName in verifiedGemmaFileNames
                                    // Any file under the catalog name is deletable, including a stale
                                    // version that fails the size check, so the user can reclaim it.
                                    val isDeletable = remember(gemmaDownloadRevision, model.fileName) {
                                        installedFile.isFile
                                    }
                                    val installedLabel = if (isInstalled) {
                                        "Downloaded - ${formatFileSize(installedFile.length())}"
                                    } else {
                                        model.description
                                    }
                                    val isDownloadingThis = gemmaDownloadingModel?.fileName == model.fileName
                                    val downloadFill by animateColorAsState(
                                        targetValue = if (isDownloadingThis) colorScheme.primary.copy(alpha = 0.08f) else Color.Transparent,
                                        animationSpec = tween(if (animationsEnabled) DesignTokens.Motion.feedbackMillis else 0),
                                        label = "modelDownloadFill"
                                    )
                                    val isRecommended = model.fileName == recommendedModel.fileName
                                    // Warn only when the model needs more RAM than this device has;
                                    // downloading is still allowed.
                                    val exceedsRam = gemmaModelNeedsMoreMemory(model, deviceTotalRamBytes)
                                    val rowActionEnabled = !localModelLoading && !copyingFile &&
                                        gemmaDownloadingModel == null && gemmaDeletingModel == null
                                    val deleteEnabled = !isDownloadingThis && !localModelLoading &&
                                        !copyingFile && !localModelGenerating && gemmaDeletingModel == null
                                    Surface(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .testTag("gemmaCard.${model.fileName}"),
                                        shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                        color = downloadFill,
                                        border = BorderStroke(
                                            1.dp,
                                            if (rowActionEnabled) colorScheme.outline else colorScheme.outline.copy(alpha = 0.38f)
                                        )
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            modifier = Modifier.fillMaxWidth()
                                        ) {
                                            // A stock Material 3 button inside the card (AGENTS.md: no
                                            // hand-built buttons); the card draws the border instead.
                                            TextButton(
                                                onClick = {
                                                    if (isInstalled) {
                                                        onUseDownloadedGemma(model)
                                                    } else {
                                                        onStartGemmaDownload(model)
                                                    }
                                                },
                                                enabled = rowActionEnabled,
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .heightIn(min = DesignTokens.Touch.minTarget),
                                                shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                                contentPadding = PaddingValues(
                                                    start = 16.dp,
                                                    top = 12.dp,
                                                    bottom = 12.dp,
                                                    end = if (isDeletable) 4.dp else 16.dp
                                                )
                                            ) {
                                                val rowTint = if (rowActionEnabled) {
                                                    colorScheme.primary
                                                } else {
                                                    colorScheme.onSurface.copy(alpha = 0.38f)
                                                }
                                                CompositionLocalProvider(LocalContentColor provides rowTint) {
                                                    // The model name and icon slot stay put as progress changes.
                                                    Box(Modifier.size(18.dp), contentAlignment = Alignment.Center) {
                                                        if (isDownloadingThis) {
                                                            CircularProgressIndicator(
                                                                modifier = Modifier.size(16.dp),
                                                                color = colorScheme.primary,
                                                                strokeWidth = 2.dp
                                                            )
                                                        } else {
                                                            Icon(
                                                                if (isInstalled) Icons.Default.CheckCircle else Icons.Default.Download,
                                                                null,
                                                                modifier = Modifier.size(18.dp)
                                                            )
                                                        }
                                                    }
                                                }
                                                Column(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .padding(start = 8.dp),
                                                    verticalArrangement = Arrangement.spacedBy(2.dp)
                                                ) {
                                                    // Large font scales wrap the title and drop the badge below it instead of overlapping.
                                                    FlowRow(
                                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                        verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
                                                    ) {
                                                        Text(
                                                            model.label,
                                                            fontWeight = FontWeight.Medium,
                                                            color = if (rowActionEnabled) colorScheme.onSurface else colorScheme.onSurface.copy(alpha = 0.38f),
                                                            modifier = Modifier.align(Alignment.CenterVertically)
                                                        )
                                                        if (isRecommended) {
                                                            Text(
                                                                "Recommended",
                                                                fontSize = 12.sp,
                                                                fontWeight = FontWeight.Medium,
                                                                color = colorScheme.onSurfaceVariant,
                                                                modifier = Modifier
                                                                    .align(Alignment.CenterVertically)
                                                                    .background(
                                                                        colorScheme.surfaceVariant,
                                                                        RoundedCornerShape(4.dp)
                                                                    )
                                                                    .padding(horizontal = DesignTokens.Spacing.xs, vertical = 2.dp)
                                                            )
                                                        }
                                                    }
                                                    Text(
                                                        when {
                                                            isDownloadingThis && gemmaDownloadVerifying -> "Verifying download..."
                                                            isDownloadingThis -> formatDownloadProgress(gemmaDownloadProgress)
                                                            else -> installedLabel
                                                        },
                                                        fontSize = 12.sp,
                                                        color = colorScheme.onSurfaceVariant
                                                    )
                                                    if (exceedsRam) {
                                                        Text(
                                                            "May be slow on this device — needs more memory",
                                                            fontSize = 12.sp,
                                                            color = colorScheme.error
                                                        )
                                                    }
                                                }
                                            }
                                            if (isDeletable) {
                                                // Disabled, not hidden, while this entry downloads or the
                                                // local model is loading or generating.
                                                IconButton(
                                                    onClick = { gemmaToDelete = model },
                                                    enabled = deleteEnabled,
                                                    modifier = Modifier
                                                        .padding(end = 4.dp)
                                                        .size(DesignTokens.Touch.minTarget),
                                                    colors = IconButtonDefaults.iconButtonColors(contentColor = colorScheme.error)
                                                ) {
                                                    Icon(Icons.Default.Delete, contentDescription = "Delete ${model.label}")
                                                }
                                            }
                                        }
                                    }
                                    Spacer(Modifier.height(8.dp))
                                }

                                // Load model button
                                Button(
                                    onClick = { filePicker.launch(arrayOf("*/*")) },
                                    enabled = !localModelLoading && !copyingFile && gemmaDownloadingModel == null && gemmaDeletingModel == null,
                                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                                    shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = colorScheme.primary,
                                        contentColor = colorScheme.onPrimary
                                    )
                                ) {
                                    Box(Modifier.size(18.dp), contentAlignment = Alignment.Center) {
                                        if (copyingFile || localModelLoading) {
                                            CircularProgressIndicator(
                                                modifier = Modifier.size(16.dp),
                                                color = colorScheme.onPrimary,
                                                strokeWidth = 2.dp
                                            )
                                        } else {
                                            Icon(Icons.Default.FileOpen, null, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                    Spacer(Modifier.width(8.dp))
                                    Text(
                                        when {
                                            copyingFile -> "Copying file..."
                                            localModelLoading -> "Loading model..."
                                            else -> "Choose Model File"
                                        },
                                        fontWeight = FontWeight.Medium
                                    )
                                }

                            }

                            val displayError = copyError ?: gemmaDownloadError ?: localModelError
                            displayError?.let { errorText ->
                                Spacer(Modifier.height(8.dp))
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        errorText,
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.error,
                                        lineHeight = 16.sp,
                                        modifier = Modifier.weight(1f)
                                    )
                                    val retryTarget = gemmaLastDownloadAttempt
                                    when {
                                        gemmaDownloadError != null && retryTarget != null -> {
                                            TextButton(onClick = { onStartGemmaDownload(retryTarget) }) {
                                                Text("Retry")
                                            }
                                        }
                                        copyError != null -> {
                                            TextButton(onClick = {
                                                onClearLocalModelImportError()
                                                filePicker.launch(arrayOf("*/*"))
                                            }) {
                                                Text("Try again")
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            val keyForContent = when (providerForContent) {
                                AIProvider.GEMINI -> draft.geminiKey
                                AIProvider.OPENAI -> draft.openaiKey
                                AIProvider.CLAUDE -> draft.claudeKey
                                AIProvider.LOCAL -> ""
                            }
                            val providerHasSavedKey = apiKeyPresence[providerForContent.name] == true && providerForContent !in draft.keysToRemove

                            // Cloud API key section
                            Text(
                                "${providerForContent.displayName} API Key",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = colorScheme.onSurfaceVariant
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                when (providerForContent) {
                                    AIProvider.GEMINI -> "Get a key at aistudio.google.com"
                                    AIProvider.OPENAI -> "Get a key at platform.openai.com"
                                    AIProvider.CLAUDE -> "Get a key at console.anthropic.com"
                                    AIProvider.LOCAL -> ""
                                },
                                fontSize = 12.sp,
                                color = subtleColor
                            )

                            Spacer(Modifier.height(8.dp))

                            OutlinedTextField(
                                value = keyForContent,
                                onValueChange = { newKey ->
                                    draft = when (providerForContent) {
                                        AIProvider.GEMINI -> draft.copy(geminiKey = newKey, keysToRemove = draft.keysToRemove - providerForContent)
                                        AIProvider.OPENAI -> draft.copy(openaiKey = newKey, keysToRemove = draft.keysToRemove - providerForContent)
                                        AIProvider.CLAUDE -> draft.copy(claudeKey = newKey, keysToRemove = draft.keysToRemove - providerForContent)
                                        AIProvider.LOCAL -> draft.copy(keysToRemove = draft.keysToRemove - providerForContent)
                                    }
                                    saved = false
                                },
                                placeholder = {
                                    Text(
                                        if (providerHasSavedKey) "Key saved — type to replace" else "Paste your API key here...",
                                        fontSize = 14.sp
                                    )
                                },
                                leadingIcon = {
                                    Icon(Icons.Default.Key, null, tint = placeholderColor, modifier = Modifier.size(18.dp))
                                },
                                trailingIcon = {
                                    IconButton(onClick = { showKey = !showKey }) {
                                        Icon(
                                            if (showKey) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                                            contentDescription = if (showKey) "Hide" else "Show",
                                            tint = placeholderColor,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                },
                                visualTransformation = if (showKey) VisualTransformation.None else PasswordVisualTransformation(),
                                modifier = Modifier.fillMaxWidth(),
                                colors = textFieldColors,
                                shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                singleLine = true,
                                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 14.sp)
                            )

                            if (providerHasSavedKey && keyForContent.isEmpty()) {
                                TextButton(onClick = {
                                    draft = draft.copy(keysToRemove = draft.keysToRemove + providerForContent)
                                    saved = false
                                }) {
                                    Text("Remove saved key", fontSize = 12.sp)
                                }
                            } else if (providerForContent in draft.keysToRemove) {
                                Text("Saved key will be removed when applied", fontSize = 12.sp, color = colorScheme.error)
                            }

                            Spacer(Modifier.height(DesignTokens.Spacing.lg))

                            // Model selection
                            Text("Model", fontSize = 14.sp, fontWeight = FontWeight.Medium, color = colorScheme.onSurfaceVariant)
                            Spacer(Modifier.height(8.dp))

                            val availableModels = AIModel.modelsForProvider(providerForContent)
                            val displayedModel = if (selectedModel.provider == providerForContent) {
                                selectedModel
                            } else {
                                availableModels.firstOrNull() ?: selectedModel
                            }

                            ExposedDropdownMenuBox(
                                expanded = modelExpanded,
                                onExpandedChange = { modelExpanded = !modelExpanded }
                            ) {
                                OutlinedTextField(
                                    value = displayedModel.displayName,
                                    onValueChange = {},
                                    readOnly = true,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable),
                                    textStyle = androidx.compose.ui.text.TextStyle(fontSize = 14.sp, color = colorScheme.onSurface),
                                    trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = modelExpanded) },
                                    colors = textFieldColors,
                                    shape = RoundedCornerShape(DesignTokens.Radius.lg),
                                    singleLine = true
                                )
                                ExposedDropdownMenu(
                                    expanded = modelExpanded,
                                    onDismissRequest = { modelExpanded = false },
                                    containerColor = colorScheme.surfaceContainer
                                ) {
                                    availableModels.forEach { model ->
                                        DropdownMenuItem(
                                            text = {
                                                Column {
                                                    Text(model.displayName, color = colorScheme.onSurface, fontSize = 14.sp)
                                                    Text(model.id, color = subtleColor, fontSize = 12.sp)
                                                }
                                            },
                                            onClick = {
                                                val nextModel = model.takeUnless { it == currentModel }
                                                draft = draft.copy(
                                                    model = nextModel,
                                                    provider = selectedProvider.takeUnless { it == currentProvider && nextModel == null }
                                                )
                                                saved = false
                                                modelExpanded = false
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                Spacer(Modifier.height(DesignTokens.Spacing.lg))
                Button(
                    onClick = { applyAISettings() },
                    enabled = !applyingAISettings,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = DesignTokens.Rhythm.primary)
                        .testTag("applyAISettings"),
                    shape = RoundedCornerShape(DesignTokens.Radius.lg)
                ) {
                    if (applyingAISettings) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(DesignTokens.Indicator.spinnerSm),
                            color = colorScheme.onPrimary,
                            strokeWidth = 2.dp
                        )
                        Spacer(Modifier.width(DesignTokens.Spacing.sm))
                    }
                    Text(if (saved && !pendingAISettings) "AI settings applied" else "Apply AI settings", fontWeight = FontWeight.Medium)
                }
                }
                }

                // ---------------------------------------------------------------
                // Backup section
                // ---------------------------------------------------------------
                Spacer(Modifier.height(DesignTokens.Spacing.xxl))
                androidx.compose.material3.HorizontalDivider(
                    color = colorScheme.outlineVariant.copy(alpha = 0.4f),
                    thickness = 0.5.dp
                )
                Spacer(Modifier.height(DesignTokens.Spacing.lg))

                var backupNow by remember { androidx.compose.runtime.mutableLongStateOf(System.currentTimeMillis()) }
                LaunchedEffect(Unit) {
                    // Keeps "Last backed up 2 min ago" current while Settings is open.
                    while (true) {
                        kotlinx.coroutines.delay(30_000)
                        backupNow = System.currentTimeMillis()
                    }
                }
                val backupLine = backupStatusLine(backup.status, backupNow)

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(
                            role = Role.Button,
                            onClickLabel = if (syncSectionExpanded) "Collapse Backup" else "Expand Backup"
                        ) { syncSectionExpanded = !syncSectionExpanded }
                        .semantics { stateDescription = if (syncSectionExpanded) "Expanded" else "Collapsed" }
                        .heightIn(min = DesignTokens.Touch.minTarget),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            "Backup",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            color = colorScheme.onSurfaceVariant,
                            modifier = Modifier.semantics { heading() }
                        )
                        // Expanded, the status line leads the rows instead.
                        if (!syncSectionExpanded) {
                            Text(backupLine, fontSize = 12.sp, color = subtleColor, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                    DisclosureChevron(
                        syncSectionExpanded,
                        description = null,
                        tint = colorScheme.onSurfaceVariant
                    )
                }

                DisclosureContent(syncSectionExpanded) {
                    BackupSection(
                        state = backup,
                        actions = backupActions,
                        statusLine = backupLine,
                        subtleColor = subtleColor,
                        textFieldColors = textFieldColors
                    )
                }

                Spacer(Modifier.height(DesignTokens.Spacing.xl))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { aboutExpanded = !aboutExpanded }
                        .heightIn(min = DesignTokens.Touch.minTarget),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "About",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        color = colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f)
                    )
                    DisclosureChevron(
                        aboutExpanded,
                        description = if (aboutExpanded) "Collapse About" else "Expand About",
                        tint = colorScheme.onSurfaceVariant
                    )
                }
                DisclosureContent(aboutExpanded) {
                    Text(
                        "Writers Block ${com.rhymeai.app.BuildConfig.VERSION_NAME} (${com.rhymeai.app.BuildConfig.VERSION_CODE}) · Product of Tyler Manring",
                        fontSize = 12.sp,
                        color = subtleColor,
                        modifier = Modifier.padding(top = DesignTokens.Spacing.sm)
                    )
                }

                } // end else (General tab)

                } // end scrollable content

            }
                }
            }
    }
}

// ---------------------------------------------------------------------------
// Editor toggles section — shown inside the "Editor" tab of SettingsDialog
// ---------------------------------------------------------------------------

@Composable
private fun EditorTogglesSection(
    useWholeSongContext: Boolean,
    onWholeSongContextChange: (Boolean) -> Unit,
    isStressPreviewEnabled: Boolean,
    onStressPreviewChange: (Boolean) -> Unit,
    isHighlightEnabled: Boolean,
    onHighlightChange: (Boolean) -> Unit,
    isSyllableColoringEnabled: Boolean,
    onSyllableColoringChange: (Boolean) -> Unit,
    isRhymeHighlightEnabled: Boolean,
    onRhymeHighlightChange: (Boolean) -> Unit,
    isBeatGridEnabled: Boolean,
    onBeatGridChange: (Boolean) -> Unit,
    onHelp: (FeatureHelp) -> Unit,
    colorScheme: androidx.compose.material3.ColorScheme
) {
    val switchColors = SwitchDefaults.colors(
        checkedThumbColor = colorScheme.onPrimary,
        checkedTrackColor = colorScheme.primary,
        uncheckedThumbColor = colorScheme.onSurfaceVariant,
        uncheckedTrackColor = colorScheme.surfaceContainerHighest
    )

    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.md)) {
        Text(
            "Lyrics",
            fontSize = DesignTokens.Typography.caption,
            fontWeight = FontWeight.SemiBold,
            color = colorScheme.onSurface,
            modifier = Modifier.semantics { heading() }
        )
        EditorToggleRow(
            label = "Syllable Guide",
            help = FeatureHelp.UNDERLINE_SYLLABLES,
            checked = isSyllableColoringEnabled,
            onCheckedChange = onSyllableColoringChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        EditorToggleRow(
            label = "Rhyme Families",
            help = FeatureHelp.RHYME_FAMILIES,
            checked = isRhymeHighlightEnabled,
            onCheckedChange = onRhymeHighlightChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        TextButton(onClick = { onHelp(FeatureHelp.SYLLABLE_RHYME_GUIDE) }) {
            Text("Syllable & Rhyme Guide")
        }

        Spacer(Modifier.height(DesignTokens.Spacing.sm))
        Text(
            "Assistant",
            fontSize = DesignTokens.Typography.caption,
            fontWeight = FontWeight.SemiBold,
            color = colorScheme.onSurface,
            modifier = Modifier.semantics { heading() }
        )
        EditorToggleRow(
            label = "Whole Song Context",
            help = FeatureHelp.WHOLE_SONG_CONTEXT,
            checked = useWholeSongContext,
            onCheckedChange = onWholeSongContextChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        EditorToggleRow(
            label = "Stress + IPA",
            help = FeatureHelp.STRESS_IPA,
            checked = isStressPreviewEnabled,
            onCheckedChange = onStressPreviewChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        EditorToggleRow(
            label = "Highlight Suggestion Rhymes",
            help = FeatureHelp.HIGHLIGHT_RHYMES,
            checked = isHighlightEnabled,
            onCheckedChange = onHighlightChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        EditorToggleRow(
            label = "Beat Grid",
            help = FeatureHelp.BEAT_GRID,
            checked = isBeatGridEnabled,
            onCheckedChange = onBeatGridChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
    }
}

@Composable
private fun EditorToggleRow(
    label: String,
    help: FeatureHelp,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    onHelp: (FeatureHelp) -> Unit,
    switchColors: androidx.compose.material3.SwitchColors,
    colorScheme: androidx.compose.material3.ColorScheme
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(
            modifier = Modifier.weight(1f)
                .heightIn(min = DesignTokens.Touch.minTarget)
                .toggleable(value = checked, role = Role.Switch, onValueChange = onCheckedChange),
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(label, modifier = Modifier.weight(1f), fontSize = 13.sp, color = colorScheme.onSurfaceVariant)
            Switch(
                checked = checked,
                onCheckedChange = null,
                modifier = Modifier.clearAndSetSemantics { },
                colors = switchColors
            )
        }
        HelpButton(
            onClick = { onHelp(help) },
            tint = colorScheme.onSurfaceVariant,
            contentDescription = "$label help"
        )
    }
}
