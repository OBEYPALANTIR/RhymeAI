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
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import androidx.compose.ui.draw.clip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material.icons.filled.Palette
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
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
import androidx.compose.ui.semantics.semantics
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.Modifier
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
import com.rhymeai.app.data.model.EditorFontSize
import com.rhymeai.app.data.model.OneLinerInstantAction
import com.rhymeai.app.data.model.SavedLocalModel
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.LocalAppearancePlaceholder
import com.rhymeai.app.ui.theme.subtleColorFor
import java.io.File
import kotlinx.coroutines.delay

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

/**
 * The model a provider or model choice applies at once in AI Settings. Provider and model apply
 * as they change (iOS SettingsView); only API keys wait for Save Key.
 */
internal fun immediateAIModel(provider: AIProvider, currentModel: AIModel, picked: AIModel? = null): AIModel = when {
    provider == AIProvider.LOCAL -> AIModel.LOCAL_MODEL
    picked != null && picked.provider == provider -> picked
    currentModel.provider == provider -> currentModel
    else -> AIModel.modelsForProvider(provider).firstOrNull() ?: currentModel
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
    onDeleteCustomLocalModel: (String) -> Unit = {},
    customModelDeletingId: String? = null,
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
    oneLinerInstantAction: OneLinerInstantAction = OneLinerInstantAction.KEYBOARD,
    onOneLinerInstantActionChange: (OneLinerInstantAction) -> Unit = {},
    editorFontSizeSp: Float = EditorFontSize.DEFAULT_SP,
    onEditorFontSizeChange: (Float) -> Unit = {},
    /** Opened from "Set up model": start directly on the AI page. */
    openAiSetup: Boolean = false,
    /** Opened from the tutorial by a returning writer: start directly on the Backup page. */
    openBackup: Boolean = false,
    onShowTutorial: () -> Unit = {},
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

    var currentPage by remember { mutableStateOf(initialSettingsPage(openAiSetup, openBackup)) }
    // Back from a page Settings opened on closes Settings, until the hub has been seen.
    var openedDirectlyTo by remember { mutableStateOf(currentPage) }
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
    var aboutExpanded by remember { mutableStateOf(false) }
    var modelExpanded by remember { mutableStateOf(false) }

    val selectedLocalModelName = savedLocalModels.firstOrNull { it.id == selectedLocalModelId }?.displayName
    val loadedLocalModelName = localModelPath
        ?.takeIf { localModelLoaded }
        ?.substringAfterLast('/')

    var backupNow by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        // Relative backup times stay current on the hub and the Backup page.
        while (true) {
            delay(30_000)
            backupNow = System.currentTimeMillis()
        }
    }
    val backupLine = backupStatusLine(backup.status, backupNow)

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

    var customModelToDelete by remember { mutableStateOf<SavedLocalModel?>(null) }
    customModelToDelete?.let { model ->
        AlertDialog(
            onDismissRequest = { customModelToDelete = null },
            title = { Text("Delete ${model.displayName}?") },
            text = { Text("Removes this imported model file from this device.") },
            confirmButton = {
                TextButton(
                    onClick = {
                        customModelToDelete = null
                        onClearLocalModelImportError() // an older import error must not hide a delete failure
                        onDeleteCustomLocalModel(model.id)
                    },
                    modifier = Modifier.testTag("confirmDeleteCustomModel")
                ) {
                    Text("Delete", color = colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { customModelToDelete = null }) { Text("Cancel") }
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
    fun goToHub() {
        if (applyingAISettings || isClosing) return
        openedDirectlyTo = SettingsPage.HUB
        showKey = false
        modelExpanded = false
        currentPage = SettingsPage.HUB
    }
    /** Applies a provider or model choice now; typed keys stay in the draft for Save Key. */
    fun applySelectionNow(provider: AIProvider, model: AIModel) {
        if (applyingAISettings || isClosing) return
        applyAIError = null
        coroutineScope.launch {
            onApplyAISettings(provider, model, emptyMap()).onFailure {
                applyAIError = "That AI choice could not be applied. Try again."
            }
        }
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

    // System Back returns a writer directly to the editor after "Set up model".
    // The header arrow also lets them reach the other Settings pages.
    BackHandler {
        if (currentPage == SettingsPage.HUB || currentPage == openedDirectlyTo) {
            requestClose()
        } else {
            goToHub()
        }
    }

    if (confirmClose) {
        AlertDialog(
            onDismissRequest = { confirmClose = false },
            title = { Text("Unsaved API key") },
            text = { Text("Save your API key before closing Settings?") },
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
                    }) { Text("Save Key") }
                }
            }
        )
    }

    val aiSettingsStatus = applyAIError ?: when {
        applyingAISettings -> "Applying AI settings…"
        pendingAISettings -> "Unsaved API key"
        else -> null
    }

    SettingsPageLayout(
        page = currentPage,
        visibility = pageTransition,
        // A failed apply from the close prompt must also be visible on other pages.
        status = aiSettingsStatus.takeIf {
            currentPage == SettingsPage.AI_MODELS || applyAIError != null || applyingAISettings
        },
        statusIsError = applyAIError != null,
        navigationEnabled = !applyingAISettings && !isClosing,
        onBack = ::goToHub,
        onClose = ::requestClose
    ) { page ->
        when (page) {
            SettingsPage.HUB -> SettingsHub(
                appearance = currentAppearance,
                onAppearanceChange = onAppearanceChange,
                aiSubtitle = aiSettingsSubtitle(
                    provider = selectedProvider,
                    model = selectedModel,
                    localModelName = selectedLocalModelName ?: loadedLocalModelName,
                    pending = pendingAISettings
                ),
                pendingAISettings = pendingAISettings,
                editorSubtitle = editorSettingsSubtitle(
                    dominantHand,
                    isSyllableColoringEnabled,
                    isRhymeHighlightEnabled,
                    useWholeSongContext,
                    isStressPreviewEnabled,
                    isHighlightEnabled,
                    isBeatGridEnabled
                ),
                backupSubtitle = backupLine,
                aboutExpanded = aboutExpanded,
                onToggleAbout = { aboutExpanded = !aboutExpanded },
                onShowTutorial = { if (!applyingAISettings && !isClosing) onShowTutorial() },
                onNavigate = { if (!applyingAISettings && !isClosing) currentPage = it }
            )
            SettingsPage.EDITOR -> {
                EditorTogglesSection(
                    dominantHand = dominantHand,
                    onDominantHandChange = onDominantHandChange,
                    oneLinerInstantAction = oneLinerInstantAction,
                    onOneLinerInstantActionChange = onOneLinerInstantActionChange,
                    editorFontSizeSp = editorFontSizeSp,
                    onEditorFontSizeChange = onEditorFontSizeChange,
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
            }
            SettingsPage.AI_MODELS -> {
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
                        if (provider != currentProvider) applySelectionNow(provider, immediateAIModel(provider, currentModel))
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
                                        val savedRowEnabled = !localModelLoading && !copyingFile && gemmaDownloadingModel == null &&
                                            gemmaDeletingModel == null && customModelDeletingId == null
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            verticalAlignment = Alignment.CenterVertically
                                        ) {
                                            OutlinedButton(
                                                onClick = { onSelectSavedLocalModel(model.id) },
                                                enabled = savedRowEnabled,
                                                modifier = Modifier.weight(1f),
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
                                            if (model.isCustom) {
                                                // Imported files are only removable here; catalog downloads delete from their own rows.
                                                IconButton(
                                                    onClick = { customModelToDelete = model },
                                                    enabled = savedRowEnabled && !localModelGenerating,
                                                    modifier = Modifier
                                                        .padding(start = 4.dp)
                                                        .size(DesignTokens.Touch.minTarget)
                                                        .testTag("deleteCustomModel.${model.id}"),
                                                    colors = IconButtonDefaults.iconButtonColors(contentColor = colorScheme.error)
                                                ) {
                                                    Icon(Icons.Default.Delete, contentDescription = "Delete ${model.displayName}")
                                                }
                                            }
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
                                                selectedLocalModelName ?: localModelPath.orEmpty().substringAfterLast('/'),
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
                                        gemmaDownloadingModel == null && gemmaDeletingModel == null && customModelDeletingId == null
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
                                    enabled = !localModelLoading && !copyingFile && gemmaDownloadingModel == null && gemmaDeletingModel == null &&
                                        customModelDeletingId == null,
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
                                                if (model != currentModel) {
                                                    applySelectionNow(selectedProvider, immediateAIModel(selectedProvider, currentModel, model))
                                                }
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
                // Provider and model apply as they change; only typed or removed API keys wait here.
                if (pendingAISettings || saved || applyingAISettings) Button(
                    onClick = { applyAISettings() },
                    enabled = !applyingAISettings && pendingAISettings,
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
                    Text(if (saved && !pendingAISettings) "Key saved" else "Save Key", fontWeight = FontWeight.Medium)
                }
                if (pendingAISettings) {
                    TextButton(
                        onClick = {
                            draft = AISettingsDraft()
                            applyAIError = null
                            showKey = false
                        },
                        enabled = !applyingAISettings,
                        modifier = Modifier.align(Alignment.CenterHorizontally).testTag("discardAISettings")
                    ) {
                        Text("Discard")
                    }
                }
            }
            SettingsPage.BACKUP -> BackupSection(
                state = backup,
                actions = backupActions,
                statusLine = backupLine,
                subtleColor = subtleColor,
                textFieldColors = textFieldColors
            )
        }
    }
}

@Composable
private fun EditorTogglesSection(
    dominantHand: DominantHand,
    onDominantHandChange: (DominantHand) -> Unit,
    oneLinerInstantAction: OneLinerInstantAction,
    onOneLinerInstantActionChange: (OneLinerInstantAction) -> Unit,
    editorFontSizeSp: Float,
    onEditorFontSizeChange: (Float) -> Unit,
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

    val dividerColor = if (LocalHighTextContrastEnabled.current) {
        outlineStrongColorFor(LocalAppAppearance.current)
    } else {
        colorScheme.outline
    }

    // Sections share one rhythm: heading, then items spaced `lg`, divided by a hairline at `xl`.
    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xl)) {
        EditorSection("Dominant hand", colorScheme) {
            Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
                // Physical sides: Left reads on the left in right-to-left locales too.
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    SlidingSegmentedControl(
                        labels = DominantHand.entries.map { it.displayName },
                        selectedIndex = DominantHand.entries.indexOf(dominantHand),
                        onSelect = { onDominantHandChange(DominantHand.entries[it]) },
                        modifier = Modifier.fillMaxWidth().testTag("dominantHandSelector"),
                        fontSize = 15.sp
                    )
                }
                DominantHandExampleBox(dominantHand = dominantHand)
            }
        }
        HorizontalDivider(thickness = 0.5.dp, color = dividerColor)
        EditorSection("Text Size", colorScheme) {
            Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
                TextSizeControls(sizeSp = editorFontSizeSp, onChange = onEditorFontSizeChange)
                TextSizeExampleBox(sizeSp = editorFontSizeSp)
            }
        }
        HorizontalDivider(thickness = 0.5.dp, color = dividerColor)
        EditorSection("One Liners", colorScheme) {
            Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
                SlidingSegmentedControl(
                    labels = OneLinerInstantAction.entries.map { it.displayName },
                    selectedIndex = OneLinerInstantAction.entries.indexOf(oneLinerInstantAction),
                    onSelect = { onOneLinerInstantActionChange(OneLinerInstantAction.entries[it]) },
                    modifier = Modifier.fillMaxWidth()
                        .testTag("oneLinerInstantActionPicker")
                        .semantics { contentDescription = "One Liners instant action" },
                    fontSize = 15.sp
                )
                OneLinerInstantActionExampleBox(action = oneLinerInstantAction)
            }
        }
        HorizontalDivider(thickness = 0.5.dp, color = dividerColor)
        EditorSection("Lyrics", colorScheme) {
            EditorSettingWithExample(
                label = "Syllable Guide",
                help = FeatureHelp.UNDERLINE_SYLLABLES,
                checked = isSyllableColoringEnabled,
                onCheckedChange = onSyllableColoringChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                SyllableGuideExampleBox(
                    isSyllableColoringEnabled = isSyllableColoringEnabled,
                    isRhymeHighlightEnabled = isRhymeHighlightEnabled
                )
            }
            EditorSettingWithExample(
                label = "Rhyme Families",
                help = FeatureHelp.RHYME_FAMILIES,
                checked = isRhymeHighlightEnabled,
                onCheckedChange = onRhymeHighlightChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                RhymeFamiliesExampleBox(isRhymeHighlightEnabled = isRhymeHighlightEnabled)
            }
            // The colour key, reachable without hunting for the right "?" beside a toggle.
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = DesignTokens.Touch.minTarget)
                    .clip(RoundedCornerShape(DesignTokens.Radius.sm))
                    .clickable(role = Role.Button) { onHelp(FeatureHelp.SYLLABLE_RHYME_GUIDE) }
                    .testTag("syllableRhymeGuideButton"),
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    Icons.Default.Palette,
                    contentDescription = null,
                    tint = colorScheme.primary,
                    modifier = Modifier.size(20.dp)
                )
                Text(
                    "Syllable & Rhyme Guide",
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.Medium,
                    color = colorScheme.onSurface
                )
            }
        }
        HorizontalDivider(thickness = 0.5.dp, color = dividerColor)
        EditorSection("Assistant", colorScheme) {
            EditorSettingWithExample(
                label = "Whole Song Context",
                help = FeatureHelp.WHOLE_SONG_CONTEXT,
                checked = useWholeSongContext,
                onCheckedChange = onWholeSongContextChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                WholeSongContextExampleBox(useWholeSongContext = useWholeSongContext)
            }
            EditorSettingWithExample(
                label = "Stress + IPA",
                help = FeatureHelp.STRESS_IPA,
                checked = isStressPreviewEnabled,
                onCheckedChange = onStressPreviewChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                StressIpaExampleBox(isStressPreviewEnabled = isStressPreviewEnabled)
            }
            EditorSettingWithExample(
                label = "Highlight Suggestion Rhymes",
                help = FeatureHelp.HIGHLIGHT_RHYMES,
                checked = isHighlightEnabled,
                onCheckedChange = onHighlightChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                HighlightRhymesExampleBox(isHighlightEnabled = isHighlightEnabled)
            }
            EditorSettingWithExample(
                label = "Beat Grid",
                help = FeatureHelp.BEAT_GRID,
                checked = isBeatGridEnabled,
                onCheckedChange = onBeatGridChange,
                onHelp = onHelp,
                switchColors = switchColors,
                colorScheme = colorScheme
            ) {
                BeatGridExampleBox(isBeatGridEnabled = isBeatGridEnabled)
            }
        }
    }
}

/** Smaller / Actual Size / Bigger, the Mac's View menu text zoom; each stops at its end of the range. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TextSizeControls(sizeSp: Float, onChange: (Float) -> Unit) {
    FlowRow(
        modifier = Modifier.fillMaxWidth().testTag("editorTextSizeControls"),
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
        verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
    ) {
        val buttonModifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget)
        OutlinedButton(
            onClick = { onChange(EditorFontSize.smaller(sizeSp)) },
            enabled = EditorFontSize.canShrink(sizeSp),
            modifier = buttonModifier.testTag("editorTextSmaller"),
            shape = RoundedCornerShape(DesignTokens.Radius.lg)
        ) { Text("Smaller") }
        OutlinedButton(
            onClick = { onChange(EditorFontSize.DEFAULT_SP) },
            enabled = !EditorFontSize.isDefault(sizeSp),
            modifier = buttonModifier.testTag("editorTextActualSize"),
            shape = RoundedCornerShape(DesignTokens.Radius.lg)
        ) { Text("Actual Size") }
        OutlinedButton(
            onClick = { onChange(EditorFontSize.bigger(sizeSp)) },
            enabled = EditorFontSize.canGrow(sizeSp),
            modifier = buttonModifier.testTag("editorTextBigger"),
            shape = RoundedCornerShape(DesignTokens.Radius.lg)
        ) { Text("Bigger") }
    }
}

/** One Editor & Analysis group: a bold 22sp heading over its 16sp rows, items spaced `lg` apart. */
@Composable
private fun EditorSection(
    title: String,
    colorScheme: androidx.compose.material3.ColorScheme,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
        Text(
            title,
            fontSize = 22.sp,
            lineHeight = 28.sp,
            fontWeight = FontWeight.Bold,
            color = colorScheme.onSurface,
            modifier = Modifier.semantics { heading() }
        )
        Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.lg), content = content)
    }
}

@Composable
private fun EditorSettingWithExample(
    label: String,
    help: FeatureHelp,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    onHelp: (FeatureHelp) -> Unit,
    switchColors: androidx.compose.material3.SwitchColors,
    colorScheme: androidx.compose.material3.ColorScheme,
    example: @Composable () -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)) {
        EditorToggleRow(
            label = label,
            help = help,
            checked = checked,
            onCheckedChange = onCheckedChange,
            onHelp = onHelp,
            switchColors = switchColors,
            colorScheme = colorScheme
        )
        example()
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
    // The (?) sits beside the title but outside the toggleable label, so tapping it opens help
    // without flipping the switch. The label carries the switch semantics for tests and TalkBack;
    // the Switch stays tappable but is hidden from accessibility to avoid a duplicate node.
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(
            modifier = Modifier.weight(1f).padding(end = DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                label,
                modifier = Modifier
                    .weight(1f, fill = false)
                    .heightIn(min = DesignTokens.Touch.minTarget)
                    .toggleable(value = checked, role = Role.Switch, onValueChange = onCheckedChange)
                    .wrapContentHeight(Alignment.CenterVertically),
                fontSize = 16.sp,
                lineHeight = 22.sp,
                fontWeight = FontWeight.Medium,
                color = colorScheme.onSurface
            )
            HelpButton(
                onClick = { onHelp(help) },
                tint = colorScheme.onSurfaceVariant,
                contentDescription = "$label help"
            )
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            modifier = Modifier.clearAndSetSemantics { },
            colors = switchColors
        )
    }
}
