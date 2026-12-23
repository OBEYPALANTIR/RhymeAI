package com.rhymeai.app.ui.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Backup
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.BuildConfig
import com.rhymeai.app.data.model.AppAppearance
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.subtleColorFor

internal enum class SettingsPage(val title: String) {
    HUB("Settings"),
    AI_MODELS("AI & Models"),
    EDITOR("Editor & Analysis"),
    BACKUP("Backup")
}

internal fun initialSettingsPage(openAiSetup: Boolean, openBackup: Boolean = false): SettingsPage = when {
    openAiSetup -> SettingsPage.AI_MODELS
    openBackup -> SettingsPage.BACKUP
    else -> SettingsPage.HUB
}

internal fun aiSettingsSubtitle(
    provider: AIProvider,
    model: AIModel,
    localModelName: String?,
    pending: Boolean
): String {
    val modelName = if (provider == AIProvider.LOCAL) {
        localModelName?.takeIf(String::isNotBlank) ?: "On-device model"
    } else {
        model.displayName
    }
    val pendingLabel = if (pending) " · Unsaved changes" else ""
    return "${provider.displayName} · $modelName$pendingLabel"
}

internal fun editorSettingsSubtitle(dominantHand: DominantHand, vararg toggles: Boolean): String =
    "${toggles.count { it }} active · ${dominantHand.displayName} hand"

@Composable
internal fun SettingsPageLayout(
    page: SettingsPage,
    visibility: MutableTransitionState<Boolean>,
    status: String?,
    statusIsError: Boolean,
    navigationEnabled: Boolean,
    onBack: () -> Unit,
    onClose: () -> Unit,
    content: @Composable ColumnScope.(SettingsPage) -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val animationsEnabled = LocalAnimationsEnabled.current
    val motion = DesignTokens.Motion

    Box(Modifier.fillMaxSize()) {
        AnimatedVisibility(
            visibleState = visibility,
            enter = fadeIn(tween(if (animationsEnabled) motion.pageFadeMillis else 0, easing = motion.standardEasing)),
            exit = fadeOut(tween(if (animationsEnabled) motion.pageFadeMillis else 0, easing = motion.exitEasing))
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
                color = Color.Transparent,
                contentColor = colorScheme.onSurface
            ) {
                FrostedTopBarContainer(
                    modifier = Modifier.fillMaxSize(),
                    topBar = {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .wrapContentWidth(Alignment.CenterHorizontally)
                                .widthIn(max = DesignTokens.Drawer.expandedWidth)
                                .statusBarsPadding()
                                .padding(horizontal = DesignTokens.Rhythm.standard)
                                .padding(top = DesignTokens.Rhythm.standard, bottom = DesignTokens.Rhythm.related)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                if (page == SettingsPage.HUB) {
                                    Icon(
                                        Icons.Default.Settings,
                                        contentDescription = null,
                                        tint = colorScheme.primary,
                                        modifier = Modifier.size(DesignTokens.Rhythm.standard)
                                    )
                                    Spacer(Modifier.width(DesignTokens.Spacing.sm))
                                } else {
                                    IconButton(
                                        onClick = onBack,
                                        enabled = navigationEnabled,
                                        modifier = Modifier.size(DesignTokens.Touch.minTarget)
                                    ) {
                                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
                                    }
                                }
                                Text(
                                    page.title,
                                    fontWeight = FontWeight.Medium,
                                    fontSize = 21.sp,
                                    modifier = Modifier.weight(1f).semantics { heading() }
                                )
                                IconButton(onClick = onClose, enabled = navigationEnabled) {
                                    Icon(Icons.Default.Close, contentDescription = "Close")
                                }
                            }
                            status?.let {
                                Text(
                                    it,
                                    color = if (statusIsError) colorScheme.error else colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodySmall,
                                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }
                                )
                            }
                        }
                    }
                ) { topPadding ->
                    AnimatedContent(
                        targetState = page,
                        transitionSpec = {
                            if (animationsEnabled) {
                                ContentTransform(
                                    targetContentEnter = fadeIn(tween(motion.standardMillis, easing = motion.standardEasing)),
                                    initialContentExit = fadeOut(tween(motion.standardMillis, easing = motion.exitEasing)),
                                    sizeTransform = null
                                )
                            } else {
                                ContentTransform(EnterTransition.None, ExitTransition.None, sizeTransform = null)
                            }
                        },
                        label = "settingsPage"
                    ) { visiblePage ->
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .semantics { if (visiblePage != page) hideFromAccessibility() }
                                .verticalScroll(rememberScrollState())
                                .wrapContentWidth(Alignment.CenterHorizontally)
                                .widthIn(max = DesignTokens.Drawer.expandedWidth)
                                .padding(horizontal = DesignTokens.Rhythm.standard)
                                .padding(
                                    top = topPadding + DesignTokens.Rhythm.tight,
                                    bottom = navigationBarBottomPadding(extra = DesignTokens.Rhythm.section)
                                )
                        ) {
                            content(visiblePage)
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun SettingsHub(
    appearance: AppAppearance,
    onAppearanceChange: (AppAppearance) -> Unit,
    aiSubtitle: String,
    pendingAISettings: Boolean,
    editorSubtitle: String,
    backupSubtitle: String,
    aboutExpanded: Boolean,
    onToggleAbout: () -> Unit,
    onShowTutorial: () -> Unit,
    onNavigate: (SettingsPage) -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val borderColor = if (LocalHighTextContrastEnabled.current) {
        outlineStrongColorFor(LocalAppAppearance.current)
    } else {
        colorScheme.outline
    }

    AppearanceSelector(appearance, onAppearanceChange, Modifier.fillMaxWidth())
    Spacer(Modifier.height(DesignTokens.Rhythm.section))
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(DesignTokens.Radius.xl),
        color = colorScheme.surface,
        border = BorderStroke(1.dp, borderColor)
    ) {
        Column {
            SettingsHubRow(
                title = SettingsPage.AI_MODELS.title,
                subtitle = aiSubtitle,
                icon = Icons.Default.AutoAwesome,
                // Keep the unsaved status readable even when the model name is long.
                subtitleOverflow = if (pendingAISettings) TextOverflow.MiddleEllipsis else TextOverflow.Ellipsis,
                modifier = Modifier.testTag("settingsHubAiRow"),
                onClick = { onNavigate(SettingsPage.AI_MODELS) }
            )
            HorizontalDivider(thickness = 0.5.dp, color = borderColor)
            SettingsHubRow(
                title = SettingsPage.EDITOR.title,
                subtitle = editorSubtitle,
                icon = Icons.Default.Tune,
                modifier = Modifier.testTag("settingsHubEditorRow"),
                onClick = { onNavigate(SettingsPage.EDITOR) }
            )
            HorizontalDivider(thickness = 0.5.dp, color = borderColor)
            SettingsHubRow(
                title = SettingsPage.BACKUP.title,
                subtitle = backupSubtitle,
                icon = Icons.Default.Backup,
                modifier = Modifier.testTag("settingsHubBackupRow"),
                onClick = { onNavigate(SettingsPage.BACKUP) }
            )
            HorizontalDivider(thickness = 0.5.dp, color = borderColor)
            SettingsHubRow(
                title = "Show Tutorial",
                subtitle = "A quick look around Writers Block",
                icon = Icons.AutoMirrored.Filled.HelpOutline,
                modifier = Modifier.testTag("settingsHubTutorialRow"),
                onClick = onShowTutorial
            )
        }
    }
    Spacer(Modifier.height(DesignTokens.Rhythm.related))
    Text(
        "Settings apply right away. AI changes wait for Apply.",
        style = MaterialTheme.typography.bodySmall,
        color = subtleColor
    )

    Spacer(Modifier.height(DesignTokens.Spacing.xl))
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(
                role = Role.Button,
                onClickLabel = if (aboutExpanded) "Collapse About" else "Expand About",
                onClick = onToggleAbout
            )
            .semantics { stateDescription = if (aboutExpanded) "Expanded" else "Collapsed" }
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
        DisclosureChevron(aboutExpanded, description = null, tint = colorScheme.onSurfaceVariant)
    }
    DisclosureContent(aboutExpanded) {
        Text(
            "Writers Block ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) · Product of Tyler Manring",
            fontSize = 12.sp,
            color = subtleColor,
            modifier = Modifier.padding(top = DesignTokens.Spacing.sm)
        )
    }
}

@Composable
private fun SettingsHubRow(
    title: String,
    subtitle: String,
    icon: ImageVector,
    modifier: Modifier = Modifier,
    subtitleOverflow: TextOverflow = TextOverflow.Ellipsis,
    onClick: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val largeText = LocalDensity.current.fontScale >= 1.5f
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 56.dp)
            .padding(horizontal = DesignTokens.Spacing.md, vertical = DesignTokens.Spacing.sm),
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.md),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .background(colorScheme.surfaceContainerHigh, RoundedCornerShape(DesignTokens.Radius.sm)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Medium)
            Text(
                subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = subtleColorFor(LocalAppAppearance.current),
                maxLines = if (largeText) 3 else 1,
                overflow = if (largeText) TextOverflow.Ellipsis else subtitleOverflow
            )
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = colorScheme.onSurfaceVariant)
    }
}
