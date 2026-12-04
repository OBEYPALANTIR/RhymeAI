package com.rhymeai.app.ui.components

import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.ui.unit.IntSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.heightIn
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Notes
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.IconButton
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ExposedDropdownMenu
import androidx.compose.material3.ExposedDropdownMenuAnchorType
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.MainViewModel
import com.rhymeai.app.R
import com.rhymeai.app.RhymeContext
import com.rhymeai.app.SuggestedLine
import com.rhymeai.app.data.model.RhymeComplexity
import com.rhymeai.app.data.model.RhymeScheme
import com.rhymeai.app.data.model.RhymeType
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.placeholderColorFor
import com.rhymeai.app.ui.theme.rhymeMatchColor
import com.rhymeai.app.ui.theme.subtleColorFor
import com.rhymeai.app.util.BeatGrid
import com.rhymeai.app.util.SyllableCounter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AssistantPanel(
    viewModel: MainViewModel,
    rhymeContext: RhymeContext,
    modifier: Modifier = Modifier,
    onSuggestionInserted: () -> Unit = {},
    onModelSetup: () -> Unit = viewModel::openModelSetup,
    topBar: (@Composable () -> Unit)? = null
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val placeholderColor = placeholderColorFor(appearance)
    val subtleColor = subtleColorFor(appearance)
    val outlineStrongColor = outlineStrongColorFor(appearance)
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
    var activeHelp by remember { mutableStateOf<FeatureHelp?>(null) }
    var contextExpanded by remember { mutableStateOf(false) }
    var rhymeOptionsExpanded by remember { mutableStateOf(false) }
    val animationsEnabled = com.rhymeai.app.ui.theme.LocalAnimationsEnabled.current

    activeHelp?.let { help ->
        FeatureHelpDialog(
            help = help,
            onDismiss = { activeHelp = null }
        )
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        val scrollBody: @Composable (androidx.compose.ui.unit.Dp) -> Unit = { topPadding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(top = topPadding),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Column(
                    // widthIn first: after fillMaxWidth the exact width would override the cap.
                    modifier = Modifier
                        .widthIn(max = DesignTokens.Drawer.expandedWidth)
                        .fillMaxWidth()
                ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = DesignTokens.Rhythm.section, vertical = DesignTokens.Rhythm.standard)
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { contextExpanded = !contextExpanded }
                    .heightIn(min = DesignTokens.Touch.minTarget),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Default.Edit, null, tint = colorScheme.primary, modifier = Modifier.size(20.dp))
                Spacer(Modifier.width(DesignTokens.Rhythm.tight))
                Text(
                    text = "Context & Theme",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Medium,
                    color = colorScheme.onSurface
                )
                // Weighted, so Help and the chevron are measured first and never squeezed out.
                Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                    Text(
                        if (viewModel.theme.isBlank()) "Optional" else viewModel.theme,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        fontSize = 12.sp,
                        color = colorScheme.onSurfaceVariant,
                        modifier = Modifier.widthIn(max = 140.dp)
                    )
                }
                // Help sits at the trailing edge beside the chevron, so the row's body only toggles.
                HelpButton(
                    onClick = { activeHelp = FeatureHelp.CONTEXT_THEME },
                    tint = colorScheme.onSurfaceVariant,
                    contentDescription = "Context & Theme help"
                )
                Icon(
                    Icons.Default.KeyboardArrowDown,
                    contentDescription = if (contextExpanded) "Collapse context and theme" else "Expand context and theme",
                    tint = colorScheme.onSurfaceVariant,
                    modifier = Modifier.rotate(if (contextExpanded) 180f else 0f)
                )
            }

            AnimatedVisibility(
                visible = contextExpanded,
                enter = if (animationsEnabled) expandVertically(tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing), expandFrom = Alignment.Top) else EnterTransition.None,
                exit = if (animationsEnabled) shrinkVertically(tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing), shrinkTowards = Alignment.Top) else ExitTransition.None
            ) {
                OutlinedTextField(
                    value = viewModel.theme,
                    onValueChange = { viewModel.onThemeChanged(it) },
                    // The song that is leaving for another one takes no input.
                    readOnly = viewModel.openingSong || viewModel.editorHeld,
                    placeholder = { Text("What is this song about?", fontSize = DesignTokens.Typography.caption) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = DesignTokens.Rhythm.related)
                        .heightIn(min = 84.dp),
                    colors = textFieldColors,
                    shape = RoundedCornerShape(DesignTokens.Radius.lg),
                    textStyle = androidx.compose.ui.text.TextStyle(fontSize = DesignTokens.Typography.caption)
                )
            }
        }

        // Divider
        Box(Modifier.fillMaxWidth().height(1.dp).background(colorScheme.outlineVariant))

        // Main controls
        Column(
            modifier = Modifier
                .fillMaxWidth()
                // The trailing space is the breathing room above the primary button.
                .padding(start = DesignTokens.Rhythm.section, top = DesignTokens.Rhythm.standard, end = DesignTokens.Rhythm.section, bottom = DesignTokens.Rhythm.primary),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.section)
        ) {
            // Target Line
            Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
                    ) {
                        Icon(Icons.AutoMirrored.Filled.Notes, null, tint = colorScheme.onSurfaceVariant, modifier = Modifier.size(16.dp))
                        FeatureHelpLabel(
                            text = "Target Line",
                            help = FeatureHelp.TARGET_LINE,
                            onHelp = { activeHelp = it },
                            color = colorScheme.onSurfaceVariant
                        )
                    }
                    if (rhymeContext.targetLine != null) {
                        Box(
                            modifier = Modifier
                                .background(colorScheme.surfaceContainerHigh, RoundedCornerShape(DesignTokens.Radius.xs))
                                .padding(horizontal = DesignTokens.Rhythm.tight, vertical = DesignTokens.Spacing.xs)
                        ) {
                            Text(
                                "${SyllableCounter.countText(rhymeContext.targetLine)} syllables",
                                fontFamily = FontFamily.Monospace,
                                fontSize = 12.sp,
                                color = colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(colorScheme.surfaceContainer, RoundedCornerShape(DesignTokens.Radius.sm))
                        .border(1.dp, colorScheme.outlineVariant, RoundedCornerShape(DesignTokens.Radius.sm))
                        .padding(DesignTokens.Rhythm.related)
                ) {
                    if (rhymeContext.targetLine != null) {
                        Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)) {
                            val quotedLine = "\"${rhymeContext.targetLine}\""
                            Text(
                                if (viewModel.isHighlightEnabled) {
                                    // The closing quote falls outside the last word, so it keeps onSurface.
                                    rhymeMatchAnnotated(quotedLine, rhymeMatchColor(appearance.isDark))
                                } else {
                                    AnnotatedString(quotedLine)
                                },
                                fontFamily = FontFamily.Serif,
                                fontStyle = FontStyle.Italic,
                                color = colorScheme.onSurface,
                                fontSize = 14.sp
                            )
                            if (viewModel.isStressPreviewEnabled) {
                                ProsodyPreview(text = rhymeContext.targetLine)
                            }
                        }
                    } else {
                        Text(
                            "New rhyme sound: no earlier line to match",
                            fontStyle = FontStyle.Italic,
                            color = colorScheme.onSurfaceVariant,
                            fontSize = DesignTokens.Typography.caption
                        )
                    }
                }
            }

            // Rhyme options — scheme, density, and complexity live behind one
            // disclosure so the panel leads with the writing flow; the header
            // summary keeps the current tuning visible while collapsed.
            Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { rhymeOptionsExpanded = !rhymeOptionsExpanded }
                        .heightIn(min = DesignTokens.Touch.minTarget),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "Rhyme Options",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        color = colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        "${viewModel.rhymeScheme.label} \u00b7 ${viewModel.rhymeType.shortLabel()} \u00b7 ${viewModel.rhymeComplexity.label}",
                        fontSize = 12.sp,
                        color = colorScheme.primary,
                        fontWeight = FontWeight.Medium
                    )
                    val chevronRotation by animateFloatAsState(
                        targetValue = if (rhymeOptionsExpanded) 180f else 0f,
                        animationSpec = if (animationsEnabled) {
                            tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing)
                        } else {
                            snap()
                        },
                        label = "rhymeOptionsChevron"
                    )
                    Icon(
                        Icons.Default.KeyboardArrowDown,
                        contentDescription = if (rhymeOptionsExpanded) "Collapse rhyme options" else "Expand rhyme options",
                        tint = colorScheme.onSurfaceVariant,
                        modifier = Modifier.graphicsLayer { rotationZ = chevronRotation }
                    )
                }

                AnimatedVisibility(
                    visible = rhymeOptionsExpanded,
                    enter = if (animationsEnabled) {
                        expandVertically(animationSpec = DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold), expandFrom = Alignment.Top)
                    } else {
                        EnterTransition.None
                    },
                    exit = if (animationsEnabled) {
                        shrinkVertically(animationSpec = tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing), shrinkTowards = Alignment.Top)
                    } else {
                        ExitTransition.None
                    }
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.standard)) {
                    // Rhyme Scheme
                    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            FeatureHelpLabel(
                                text = "Rhyme Scheme",
                                help = FeatureHelp.RHYME_SCHEME,
                                onHelp = { activeHelp = it },
                                color = colorScheme.onSurfaceVariant
                            )

                            var expanded by remember { mutableStateOf(false) }
                            ExposedDropdownMenuBox(
                                expanded = expanded,
                                onExpandedChange = { expanded = !expanded }
                            ) {
                                OutlinedTextField(
                                    value = viewModel.rhymeScheme.label,
                                    onValueChange = {},
                                    readOnly = true,
                                    modifier = Modifier
                                        .menuAnchor(ExposedDropdownMenuAnchorType.PrimaryNotEditable)
                                        .widthIn(min = 130.dp),
                                    textStyle = androidx.compose.ui.text.TextStyle(fontSize = DesignTokens.Typography.caption, color = colorScheme.onSurface),
                                    trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = expanded) },
                                    colors = textFieldColors,
                                    shape = RoundedCornerShape(DesignTokens.Radius.sm),
                                    singleLine = true
                                )
                                ExposedDropdownMenu(
                                    expanded = expanded,
                                    onDismissRequest = { expanded = false },
                                    containerColor = colorScheme.surfaceContainerHigh
                                ) {
                                    RhymeScheme.entries.forEach { scheme ->
                                        DropdownMenuItem(
                                            text = { Text(scheme.label, color = colorScheme.onSurface, fontSize = DesignTokens.Typography.caption) },
                                            onClick = {
                                                viewModel.rhymeScheme = scheme
                                                expanded = false
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        if (viewModel.rhymeScheme == RhymeScheme.CUSTOM) {
                            OutlinedTextField(
                                value = viewModel.customRhymeScheme,
                                onValueChange = { viewModel.customRhymeScheme = it.uppercase().filter { c -> c.isLetter() } },
                                placeholder = { Text("e.g. AABBCC", fontSize = DesignTokens.Typography.caption) },
                                modifier = Modifier.fillMaxWidth().height(DesignTokens.Touch.minTarget),
                                colors = textFieldColors,
                                shape = RoundedCornerShape(DesignTokens.Radius.sm),
                                singleLine = true,
                                textStyle = androidx.compose.ui.text.TextStyle(fontSize = DesignTokens.Typography.caption)
                            )
                        }
                    }

                    // Rhyme Type
                    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
                        FeatureHelpLabel(
                            text = "Rhyme Density",
                            help = FeatureHelp.RHYME_DENSITY,
                            onHelp = { activeHelp = it },
                            color = colorScheme.onSurfaceVariant
                        )

                        SlidingSegmentedControl(
                            labels = RhymeType.entries.map { it.shortLabel() },
                            selectedIndex = RhymeType.entries.indexOf(viewModel.rhymeType),
                            onSelect = { viewModel.rhymeType = RhymeType.entries[it] },
                            modifier = Modifier.fillMaxWidth(),
                            fontSize = 12.sp
                        )
                    }

                    // Rhyme Complexity Slider
                    Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            FeatureHelpLabel(
                                text = "Complexity",
                                help = FeatureHelp.COMPLEXITY,
                                onHelp = { activeHelp = it },
                                color = colorScheme.onSurfaceVariant
                            )
                            Text(
                                viewModel.rhymeComplexity.label,
                                fontSize = DesignTokens.Typography.caption,
                                fontWeight = FontWeight.Medium,
                                color = colorScheme.primary
                            )
                        }

                        Slider(
                            value = viewModel.rhymeComplexity.level.toFloat(),
                            onValueChange = { value ->
                                viewModel.rhymeComplexity = RhymeComplexity.entries.first { it.level == value.toInt() }
                            },
                            valueRange = 0f..2f,
                            steps = 1,
                            colors = SliderDefaults.colors(
                                thumbColor = colorScheme.primary,
                                activeTrackColor = colorScheme.primary,
                                inactiveTrackColor = colorScheme.outlineVariant
                            ),
                            modifier = Modifier.fillMaxWidth()
                        )

                        Text(
                            viewModel.rhymeComplexity.description,
                            fontSize = 12.sp,
                            color = subtleColor,
                            modifier = Modifier.padding(top = DesignTokens.Spacing.xs)
                        )
                    }

                    }
                }

                // Visual stanza display stays visible: it is feedback on the
                // lyrics, not a tuning control.
                if (viewModel.lyrics.isNotEmpty()) {
                    RhymeSchemeDisplay(
                        rhymeContext = rhymeContext,
                        activeScheme = viewModel.activeRhymeScheme
                    )
                }
            }

            if (viewModel.selectedProvider == com.rhymeai.app.service.AIProvider.LOCAL) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("Local AI · ${viewModel.localReadinessLabel}", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
                    if (viewModel.localReady) {
                        TextButton(onClick = onModelSetup) { Text("Manage model") }
                    }
                }
                if (viewModel.localModelError != null) {
                    Text("Your model could not load. Open model setup to retry or choose another.", style = MaterialTheme.typography.bodySmall, color = colorScheme.error)
                }
            }

            // Error message
            viewModel.errorMessage?.let {
                Text(it, color = colorScheme.error, fontSize = 12.sp)
            }

            // Suggestions. One slot opens as a ghost card when a request
            // starts; each arriving line takes the ghost's slot in place and
            // the next ghost opens below it, and the ghost still waiting when
            // writing stops collapses.
            val isWriting = viewModel.isLoading
            val slotCount = SuggestionPlaceholderMotion.slotCount(viewModel.suggestions.size, isWriting)
            // AnimatedVisibility keeps the section composed through its exit,
            // so a request that ends with no lines still collapses on the
            // dismiss tier instead of vanishing with its slots.
            AnimatedVisibility(
                visible = slotCount > 0,
                enter = if (animationsEnabled) {
                    fadeIn(tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing)) +
                        expandVertically(DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold), expandFrom = Alignment.Top)
                } else {
                    EnterTransition.None
                },
                exit = if (animationsEnabled) {
                    fadeOut(tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing)) +
                        shrinkVertically(tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing), shrinkTowards = Alignment.Top)
                } else {
                    ExitTransition.None
                }
            ) {
                // Children carry their own top spacing so a collapsing slot
                // takes its gap with it.
                Column {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
                    ) {
                        Text(stringResource(R.string.assistant_suggestions_header), fontSize = DesignTokens.Typography.caption, fontWeight = FontWeight.Medium, color = colorScheme.onSurfaceVariant)
                        if (isWriting) {
                            val writingLabel = stringResource(R.string.assistant_suggestions_writing_a11y)
                            Text(
                                stringResource(R.string.assistant_suggestions_writing),
                                fontSize = 12.sp,
                                color = subtleColor,
                                modifier = Modifier
                                    .testTag("suggestionsWriting")
                                    .semantics {
                                        liveRegion = LiveRegionMode.Polite
                                        contentDescription = writingLabel
                                    }
                            )
                        }
                    }
                    Text(
                        stringResource(R.string.assistant_suggestions_caveat),
                        fontSize = 12.sp,
                        color = colorScheme.onSurfaceVariant,
                        fontStyle = FontStyle.Italic,
                        modifier = Modifier.padding(top = DesignTokens.Rhythm.related)
                    )
                    // Slots there when the section is composed (the request
                    // opening it, or the sheet reopened or rotated) appear
                    // with it; slots opened later animate on their own.
                    val slotsAtStart = remember { slotCount }
                    // Every slot opened while the section is up stays composed,
                    // so one emptied by the next request or left empty when
                    // writing stops collapses instead of vanishing.
                    val slotsOpened = remember { mutableIntStateOf(slotCount) }
                    val slotsComposed = maxOf(slotsOpened.intValue, slotCount)
                    SideEffect { slotsOpened.intValue = slotsComposed }
                    for (slot in 0 until slotsComposed) {
                        key(slot) {
                            SuggestionSlot(
                                line = viewModel.suggestions.getOrNull(slot),
                                pending = isWriting && slot == viewModel.suggestions.size,
                                appearsWithSection = slot < slotsAtStart,
                                modifier = Modifier.padding(top = DesignTokens.Rhythm.standard),
                                ghost = {
                                    SuggestionPlaceholderCard(
                                        slot = slot,
                                        showProsody = viewModel.isStressPreviewEnabled
                                    )
                                }
                            ) { suggestedLine ->
                                SuggestionCard(
                                    suggestion = suggestedLine.text,
                                    rhymeTier = suggestedLine.rhymeTier,
                                    isHook = suggestedLine.isHook,
                                    highlightRhyme = viewModel.isHighlightEnabled,
                                    showProsody = viewModel.isStressPreviewEnabled,
                                    onKeep = { viewModel.keepAlternate(suggestedLine.text) },
                                    isKept = viewModel.songWorkspace.alternates.any { it.text == suggestedLine.text.trim() },
                                    onUse = {
                                        if (viewModel.insertSuggestion(suggestedLine.text)) onSuggestionInserted()
                                    }
                                )
                            }
                        }
                    }
                }
            }

            // Tempo control + per-line grid — shown only when Beat Grid is enabled (toggled in Settings).
            if (viewModel.isBeatGridEnabled) {
                // Tap-tempo state: keep the last 4 tap timestamps in memory.
                var tapTimestamps by remember { mutableStateOf(emptyList<Long>()) }

                // BPM stepper row with tap-tempo button.
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "BPM",
                        fontSize = DesignTokens.Typography.caption,
                        fontWeight = androidx.compose.ui.text.font.FontWeight.Medium,
                        color = colorScheme.onSurfaceVariant
                    )

                    Row(
                        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        // Tap-tempo button
                        IconButton(
                            onClick = {
                                val now = System.currentTimeMillis()
                                val updated = (tapTimestamps + now).takeLast(5)
                                tapTimestamps = updated
                                BeatGrid.tapTempoBpm(updated)?.let { viewModel.beatGridBpm = it }
                            },
                            modifier = Modifier.semantics { contentDescription = "Tap tempo" }
                        ) {
                            Icon(
                                Icons.Default.MusicNote,
                                contentDescription = null,
                                tint = colorScheme.primary,
                                modifier = Modifier.size(18.dp)
                            )
                        }

                        // Stepper: decrement
                        TextButton(
                            onClick = { viewModel.beatGridBpm = (viewModel.beatGridBpm - 1).coerceAtLeast(40) },
                            modifier = Modifier.semantics { contentDescription = "Decrease BPM" }
                        ) { Text("−", fontSize = 16.sp) }

                        Text(
                            "${viewModel.beatGridBpm}",
                            fontSize = 15.sp,
                            fontWeight = androidx.compose.ui.text.font.FontWeight.Bold,
                            color = colorScheme.onSurface,
                            modifier = Modifier.width(42.dp),
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center
                        )

                        // Stepper: increment
                        TextButton(
                            onClick = { viewModel.beatGridBpm = (viewModel.beatGridBpm + 1).coerceAtMost(220) },
                            modifier = Modifier.semantics { contentDescription = "Increase BPM" }
                        ) { Text("+", fontSize = 16.sp) }
                    }
                }

                // BPM slider 40–220
                Slider(
                    value = viewModel.beatGridBpm.toFloat(),
                    onValueChange = { viewModel.beatGridBpm = it.toInt() },
                    valueRange = 40f..220f,
                    colors = SliderDefaults.colors(
                        thumbColor = colorScheme.primary,
                        activeTrackColor = colorScheme.primary,
                        inactiveTrackColor = colorScheme.outlineVariant
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics { contentDescription = "BPM, ${viewModel.beatGridBpm}" }
                )

                // Per-line beat strip
                if (viewModel.lyrics.isNotEmpty()) {
                    BeatGridPreview(
                        lyrics = viewModel.lyrics,
                        bpm = viewModel.beatGridBpm
                    )
                }
            }
        }
                }
            }
        }

        if (topBar != null) {
            FrostedTopBarContainer(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                topBar = topBar,
                content = scrollBody
            )
        } else {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
            ) {
                scrollBody(0.dp)
            }
        }

        // The ink burst: the spinner bursts once when a request ends by itself
        // with at least one line. Stop, cancels and errors never move the count.
        val burstElapsed = remember { Animatable(InkBurstMotion.DURATION_MILLIS.toFloat()) }
        // The spinner's centre in the button's own space, so a sheet drag mid-burst carries the dots with it.
        val burstOrigin = remember { mutableStateOf(Offset.Unspecified) }
        val buttonCoordinates = remember { mutableStateOf<LayoutCoordinates?>(null) }
        // Runs that finished before the panel opened do not burst.
        var runsSeen by remember { mutableIntStateOf(viewModel.suggestionRunsCompleted) }
        LaunchedEffect(viewModel.isLoading) {
            // A new request clears a burst still in flight.
            if (viewModel.isLoading) burstElapsed.snapTo(InkBurstMotion.DURATION_MILLIS.toFloat())
        }
        LaunchedEffect(viewModel.suggestionRunsCompleted) {
            if (viewModel.suggestionRunsCompleted == runsSeen) return@LaunchedEffect
            runsSeen = viewModel.suggestionRunsCompleted
            if (!animationsEnabled) return@LaunchedEffect
            burstElapsed.snapTo(0f)
            burstElapsed.animateTo(
                InkBurstMotion.DURATION_MILLIS.toFloat(),
                tween(InkBurstMotion.DURATION_MILLIS, easing = LinearEasing)
            )
        }
        val burstInk = colorScheme.onSurface

        val setupModel = !viewModel.isLoading &&
            viewModel.selectedProvider == com.rhymeai.app.service.AIProvider.LOCAL &&
            !viewModel.localSuggestionsReady
        Button(
            onClick = {
                when {
                    setupModel -> onModelSetup()
                    viewModel.isLoading -> viewModel.cancelSuggestions()
                    else -> viewModel.getSuggestions()
                }
            },
            enabled = setupModel || viewModel.isLoading || viewModel.lyrics.isNotEmpty(),
            modifier = Modifier
                .widthIn(max = DesignTokens.Drawer.expandedWidth)
                .fillMaxWidth()
                .bottomSafeActionPadding(extra = DesignTokens.Spacing.lg)
                .padding(horizontal = DesignTokens.Rhythm.section, vertical = DesignTokens.Rhythm.tight)
                .height(DesignTokens.Touch.minTarget)
                .onGloballyPositioned { buttonCoordinates.value = it }
                // Above the button and unclipped, so the dots fly past it onto the panel.
                .drawWithContent {
                    drawContent()
                    val centre = burstOrigin.value
                    if (!centre.isSpecified) return@drawWithContent
                    val reach = InkBurstMotion.REACH_DP.dp.toPx()
                    InkBurstMotion.dots(burstElapsed.value).forEach { dot ->
                        drawCircle(
                            color = burstInk,
                            radius = dot.radiusDp.dp.toPx(),
                            center = centre + Offset(dot.x * reach, dot.y * reach),
                            alpha = dot.alpha
                        )
                    }
                }
                .testTag("assistantPrimaryAction"),
            shape = RoundedCornerShape(DesignTokens.Radius.lg),
            colors = ButtonDefaults.buttonColors(
                containerColor = colorScheme.primary,
                contentColor = colorScheme.onPrimary,
                disabledContainerColor = colorScheme.surfaceVariant,
                disabledContentColor = colorScheme.onSurfaceVariant.copy(alpha = 0.5f)
            )
        ) {
            // The label cross-fades in place on the state tier whenever the
            // button's action changes; with animations off the swap is instant.
            AnimatedContent(
                targetState = when {
                    setupModel -> PrimaryAction.SET_UP_MODEL
                    viewModel.isLoading -> PrimaryAction.STOP
                    else -> PrimaryAction.SUGGEST
                },
                transitionSpec = {
                    if (animationsEnabled) {
                        (fadeIn(tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing)) togetherWith
                            fadeOut(tween(DesignTokens.Motion.standardMillis, easing = DesignTokens.Motion.standardEasing)))
                            .using(SizeTransform(clip = false) { _, _ -> DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold) })
                    } else {
                        (EnterTransition.None togetherWith ExitTransition.None)
                            .using(SizeTransform(clip = false) { _, _ -> snap() })
                    }
                },
                contentAlignment = Alignment.Center,
                label = "assistantPrimaryAction"
            ) { action ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    when (action) {
                        PrimaryAction.STOP -> {
                            CircularProgressIndicator(
                                modifier = Modifier
                                    .size(DesignTokens.Indicator.spinnerMd)
                                    .onGloballyPositioned { spinner ->
                                        buttonCoordinates.value?.takeIf { it.isAttached }?.let { button ->
                                            burstOrigin.value = button.localPositionOf(
                                                spinner,
                                                Offset(spinner.size.width / 2f, spinner.size.height / 2f)
                                            )
                                        }
                                    },
                                color = colorScheme.onPrimary,
                                strokeWidth = 2.dp
                            )
                            Spacer(Modifier.width(DesignTokens.Rhythm.tight))
                        }
                        PrimaryAction.SUGGEST -> {
                            Icon(Icons.Default.AutoAwesome, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(DesignTokens.Rhythm.tight))
                        }
                        PrimaryAction.SET_UP_MODEL -> Unit
                    }
                    Text(
                        stringResource(
                            when (action) {
                                PrimaryAction.SET_UP_MODEL -> R.string.assistant_set_up_model
                                PrimaryAction.STOP -> R.string.assistant_stop
                                PrimaryAction.SUGGEST -> R.string.assistant_suggest_next_line
                            }
                        ),
                        fontWeight = FontWeight.Medium
                    )
                }
            }
        }
    }
}

/** What the Assistant's primary button does right now; its label cross-fades between them. */
private enum class PrimaryAction { SET_UP_MODEL, STOP, SUGGEST }

private fun RhymeType.shortLabel(): String = when (this) {
    RhymeType.PERFECT -> "Perfect"
    RhymeType.NEAR -> "Near"
    RhymeType.SLANT -> "Slant"
}
