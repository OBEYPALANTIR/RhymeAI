package com.rhymeai.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.rhymeMatchColor
import com.rhymeai.app.ui.theme.subtleColorFor
import com.rhymeai.app.util.BeatGrid

internal const val EDITOR_SYLLABLE_EXAMPLE = "Ordinary quiet melody in rain"
internal const val EDITOR_RHYME_EXAMPLE = "Light in the rain\nNight and refrain"
internal const val EDITOR_ASSISTANT_CONTEXT_LINE = "[Verse 1] Melody in light and rain · [Chorus] …"
internal const val EDITOR_ASSISTANT_EXAMPLE = "Beneath the rain"
internal const val EDITOR_BEAT_GRID_EXAMPLE_BPM = 90

internal data class EditorExampleState(
    val badge: String,
    val caption: String,
    val accessibilityDescription: String
)

private fun toggleExampleState(
    title: String,
    enabled: Boolean,
    onCaption: String,
    offCaption: String
): EditorExampleState {
    val badge = if (enabled) "On" else "Off"
    val caption = if (enabled) onCaption else offCaption
    return EditorExampleState(
        badge = badge,
        caption = caption,
        accessibilityDescription = "$title example: $badge. $caption"
    )
}

internal fun dominantHandExampleState(hand: DominantHand): EditorExampleState {
    val badge = hand.displayName
    val caption = when (hand) {
        DominantHand.LEFT -> "UnBlock, mic, and counts sit on the left."
        DominantHand.RIGHT -> "UnBlock, mic, and counts sit on the right."
    }
    return EditorExampleState(
        badge = badge,
        caption = caption,
        accessibilityDescription = "Dominant hand example: $badge. $caption"
    )
}

internal fun syllableGuideExampleState(
    enabled: Boolean,
    rhymesEnabled: Boolean
): EditorExampleState = toggleExampleState(
    title = "Syllable Guide",
    enabled = enabled,
    onCaption = if (rhymesEnabled) {
        "Colored syllable underlines beneath words."
    } else {
        "Words colored by syllable count (1–4+)."
    },
    offCaption = "Plain lyrics with no syllable marks."
)

internal fun rhymeFamiliesExampleState(enabled: Boolean): EditorExampleState = toggleExampleState(
    title = "Rhyme Families",
    enabled = enabled,
    onCaption = "Matching rhyme sounds share a color.",
    offCaption = "Plain lyrics without rhyme family colors."
)

internal fun wholeSongContextExampleState(enabled: Boolean): EditorExampleState = toggleExampleState(
    title = "Whole Song Context",
    enabled = enabled,
    onCaption = "Sends full lyric context to the assistant.",
    offCaption = "Sends current stanza and theme only."
)

internal fun stressIpaExampleState(enabled: Boolean): EditorExampleState = toggleExampleState(
    title = "Stress + IPA",
    enabled = enabled,
    onCaption = "Shows stress pattern and IPA below each suggestion.",
    offCaption = "Shows suggestion lines without prosody breakdown."
)

internal fun highlightRhymesExampleState(enabled: Boolean): EditorExampleState = toggleExampleState(
    title = "Highlight Suggestion Rhymes",
    enabled = enabled,
    onCaption = "Highlights the rhyming end word in each suggestion.",
    offCaption = "Plain serif suggestions without end-word highlight."
)

internal fun beatGridExampleState(enabled: Boolean): EditorExampleState = toggleExampleState(
    title = "Beat Grid",
    enabled = enabled,
    onCaption = "Shows beat count, bar fit, and duration at $EDITOR_BEAT_GRID_EXAMPLE_BPM BPM.",
    offCaption = "Plain suggestions without beat timing bars."
)

@Composable
private fun exampleBorderColor(): androidx.compose.ui.graphics.Color {
    val appearance = LocalAppAppearance.current
    return if (LocalHighTextContrastEnabled.current) {
        outlineStrongColorFor(appearance)
    } else {
        MaterialTheme.colorScheme.outline
    }
}

@Composable
private fun ExampleStatePill(
    label: String,
    active: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(DesignTokens.Radius.pill),
        color = if (active) colorScheme.primary else colorScheme.surfaceContainerHigh,
        contentColor = if (active) colorScheme.onPrimary else colorScheme.onSurfaceVariant
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (active) {
                Icon(
                    imageVector = Icons.Default.Check,
                    contentDescription = null,
                    modifier = Modifier.size(12.dp)
                )
            }
            Text(
                text = label,
                fontSize = 11.sp,
                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SettingsOnOffExampleBox(
    state: EditorExampleState,
    enabled: Boolean,
    testTag: String,
    modifier: Modifier = Modifier,
    onStatusNote: String? = null,
    onContent: @Composable () -> Unit,
    offContent: @Composable () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val subtleColor = subtleColorFor(appearance)
    val borderColor = exampleBorderColor()
    val dividerColor = if (LocalHighTextContrastEnabled.current) {
        outlineStrongColorFor(appearance)
    } else {
        colorScheme.outlineVariant
    }

    // One combined description avoids UI test and screen-reader ambiguity with control labels above.
    Surface(
        modifier = modifier
            .fillMaxWidth()
            .testTag(testTag)
            .clearAndSetSemantics { contentDescription = state.accessibilityDescription },
        shape = RoundedCornerShape(DesignTokens.Radius.lg),
        color = colorScheme.surfaceContainerLow,
        border = BorderStroke(1.dp, borderColor)
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
            ) {
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs),
                    itemVerticalAlignment = Alignment.CenterVertically
                ) {
                    ExampleStatePill(label = "On", active = enabled)
                    if (onStatusNote != null) {
                        Text(
                            text = onStatusNote,
                            fontSize = 11.sp,
                            color = subtleColor
                        )
                    }
                }
                onContent()
            }

            HorizontalDivider(thickness = 1.dp, color = dividerColor)

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
            ) {
                ExampleStatePill(label = "Off", active = !enabled)
                offContent()
            }
        }
    }
}

@Composable
private fun LyricsSampleText(
    text: String,
    rhymeEnabled: Boolean,
    syllablesEnabled: Boolean,
    motionKey: String,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val isDark = LocalAppAppearance.current.isDark
    val animationsEnabled = LocalAnimationsEnabled.current
    val density = LocalDensity.current
    val analyzed = rememberAnalysisText(
        text = text,
        enabled = rhymeEnabled,
        syllablesEnabled = syllablesEnabled
    )
    val underlineActive = rhymeEnabled && syllablesEnabled
    val underlineAnalysis = remember(text, underlineActive) {
        analyzeSyllableUnderlines(text, enabled = underlineActive)
    }
    val underlineSpans = remember(underlineAnalysis, isDark) {
        colorSyllableUnderlines(underlineAnalysis, isDark)
    }
    val underlineMotion = rememberSyllableUnderlineMotion(motionKey)
    val underlineGap = with(density) { DesignTokens.Editor.syllableUnderlineGap.toPx() }
    val underlineWidth = with(density) { DesignTokens.Editor.syllableUnderlineWidth.toPx() }
    var textLayout by remember { mutableStateOf<TextLayoutResult?>(null) }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(bottom = if (underlineActive) 3.dp else 0.dp)
    ) {
        Text(
            text = analyzed,
            fontSize = 14.sp,
            lineHeight = 22.sp,
            color = colorScheme.onSurface,
            onTextLayout = { textLayout = it }
        )
        Box(
            Modifier
                .matchParentSize()
                .graphicsLayer()
                .syllableUnderlines(
                    text = text,
                    spans = underlineSpans,
                    motion = underlineMotion,
                    animate = animationsEnabled,
                    textLayoutResult = { textLayout },
                    underlineGap = underlineGap,
                    strokeWidth = underlineWidth
                )
        )
    }
}

@Composable
internal fun DominantHandExampleBox(
    dominantHand: DominantHand,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val state = remember(dominantHand) { dominantHandExampleState(dominantHand) }
    val clusterArrangement = if (dominantHand == DominantHand.LEFT) Arrangement.Start else Arrangement.End
    val barShape = RoundedCornerShape(DesignTokens.Radius.xs)

    Surface(
        modifier = modifier
            .fillMaxWidth()
            .testTag("editorDominantHandExample")
            .clearAndSetSemantics { contentDescription = state.accessibilityDescription },
        shape = RoundedCornerShape(DesignTokens.Radius.lg),
        color = colorScheme.surfaceContainerLow,
        border = BorderStroke(1.dp, exampleBorderColor())
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Example",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = subtleColor
                )
                ExampleStatePill(label = state.badge, active = true)
            }

            // Keep physical left/right preview order even under RTL locales; single outer border only.
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(colorScheme.background, RoundedCornerShape(DesignTokens.Radius.sm))
                        .padding(10.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = clusterArrangement
                    ) {
                        Text(
                            text = "14w · 21s",
                            fontSize = 11.sp,
                            color = subtleColor
                        )
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        Box(
                            Modifier
                                .fillMaxWidth(0.72f)
                                .height(6.dp)
                                .background(colorScheme.surfaceContainerHighest, barShape)
                        )
                        Box(
                            Modifier
                                .fillMaxWidth(0.52f)
                                .height(6.dp)
                                .background(colorScheme.surfaceContainerHigh, barShape)
                        )
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = clusterArrangement,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            if (dominantHand == DominantHand.LEFT) {
                                MiniMicBadge()
                                MiniUnBlockPill()
                            } else {
                                MiniUnBlockPill()
                                MiniMicBadge()
                            }
                        }
                    }
                }
            }

            Text(
                text = state.caption,
                fontSize = 12.sp,
                lineHeight = 16.sp,
                color = subtleColor
            )
        }
    }
}

@Composable
private fun MiniUnBlockPill() {
    val colorScheme = MaterialTheme.colorScheme
    Row(
        modifier = Modifier
            .background(colorScheme.primary, RoundedCornerShape(DesignTokens.Radius.pill))
            .padding(horizontal = 10.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = Icons.Default.Edit,
            contentDescription = null,
            tint = colorScheme.onPrimary,
            modifier = Modifier.size(11.dp)
        )
        Text(
            text = "UnBlock",
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            color = colorScheme.onPrimary
        )
    }
}

@Composable
private fun MiniMicBadge() {
    val colorScheme = MaterialTheme.colorScheme
    Box(
        modifier = Modifier
            .size(26.dp)
            .background(colorScheme.surfaceContainerHighest, CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = Icons.Default.Mic,
            contentDescription = null,
            tint = colorScheme.onSurface,
            modifier = Modifier.size(13.dp)
        )
    }
}

@Composable
internal fun SyllableGuideExampleBox(
    isSyllableColoringEnabled: Boolean,
    isRhymeHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val state = remember(isSyllableColoringEnabled, isRhymeHighlightEnabled) {
        syllableGuideExampleState(
            enabled = isSyllableColoringEnabled,
            rhymesEnabled = isRhymeHighlightEnabled
        )
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = isSyllableColoringEnabled,
        testTag = "editorSyllableGuideExample",
        modifier = modifier,
        onStatusNote = if (isRhymeHighlightEnabled) "Underlined with Rhyme Families" else null,
        onContent = {
            LyricsSampleText(
                text = EDITOR_SYLLABLE_EXAMPLE,
                rhymeEnabled = isRhymeHighlightEnabled,
                syllablesEnabled = true,
                motionKey = "settingsSyllableGuideExample"
            )
        },
        offContent = {
            Text(
                text = EDITOR_SYLLABLE_EXAMPLE,
                fontSize = 14.sp,
                lineHeight = 22.sp,
                color = colorScheme.onSurface
            )
        }
    )
}

@Composable
internal fun RhymeFamiliesExampleBox(
    isRhymeHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val state = remember(isRhymeHighlightEnabled) {
        rhymeFamiliesExampleState(enabled = isRhymeHighlightEnabled)
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = isRhymeHighlightEnabled,
        testTag = "editorRhymeFamiliesExample",
        modifier = modifier,
        onContent = {
            LyricsSampleText(
                text = EDITOR_RHYME_EXAMPLE,
                rhymeEnabled = true,
                syllablesEnabled = false,
                motionKey = "settingsRhymeFamiliesExample"
            )
        },
        offContent = {
            Text(
                text = EDITOR_RHYME_EXAMPLE,
                fontSize = 14.sp,
                lineHeight = 22.sp,
                color = colorScheme.onSurface
            )
        }
    )
}

@Composable
internal fun WholeSongContextExampleBox(
    useWholeSongContext: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val state = remember(useWholeSongContext) {
        wholeSongContextExampleState(enabled = useWholeSongContext)
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = useWholeSongContext,
        testTag = "editorWholeSongContextExample",
        modifier = modifier,
        onContent = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = "Sends full song",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = colorScheme.onSurface
                )
                Text(
                    text = EDITOR_ASSISTANT_CONTEXT_LINE,
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    color = subtleColor
                )
            }
        },
        offContent = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = "Current stanza & theme only",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = colorScheme.onSurface
                )
                Text(
                    text = "Earlier verses stay local.",
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    color = subtleColor
                )
            }
        }
    )
}

@Composable
internal fun StressIpaExampleBox(
    isStressPreviewEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val state = remember(isStressPreviewEnabled) {
        stressIpaExampleState(enabled = isStressPreviewEnabled)
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = isStressPreviewEnabled,
        testTag = "editorStressIpaExample",
        modifier = modifier,
        onContent = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    text = EDITOR_ASSISTANT_EXAMPLE,
                    fontFamily = FontFamily.Serif,
                    fontSize = 14.sp,
                    lineHeight = 20.sp,
                    color = colorScheme.onSurface
                )
                ProsodyPreview(text = EDITOR_ASSISTANT_EXAMPLE)
            }
        },
        offContent = {
            Text(
                text = EDITOR_ASSISTANT_EXAMPLE,
                fontFamily = FontFamily.Serif,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = colorScheme.onSurface
            )
        }
    )
}

@Composable
internal fun HighlightRhymesExampleBox(
    isHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val appearance = LocalAppAppearance.current
    val state = remember(isHighlightEnabled) {
        highlightRhymesExampleState(enabled = isHighlightEnabled)
    }
    val highlightedLine = remember(appearance.isDark) {
        rhymeMatchAnnotated(EDITOR_ASSISTANT_EXAMPLE, rhymeMatchColor(appearance.isDark))
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = isHighlightEnabled,
        testTag = "editorHighlightRhymesExample",
        modifier = modifier,
        onContent = {
            Text(
                text = highlightedLine,
                fontFamily = FontFamily.Serif,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = colorScheme.onSurface
            )
        },
        offContent = {
            Text(
                text = EDITOR_ASSISTANT_EXAMPLE,
                fontFamily = FontFamily.Serif,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = colorScheme.onSurface
            )
        }
    )
}

@Composable
internal fun BeatGridExampleBox(
    isBeatGridEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val stacked = LocalDensity.current.fontScale >= 1.5f
    val state = remember(isBeatGridEnabled) {
        beatGridExampleState(enabled = isBeatGridEnabled)
    }
    val sampleBeatLine = remember {
        BeatGrid.compute(EDITOR_ASSISTANT_EXAMPLE, bpm = EDITOR_BEAT_GRID_EXAMPLE_BPM).lines.first()
    }

    SettingsOnOffExampleBox(
        state = state,
        enabled = isBeatGridEnabled,
        testTag = "editorBeatGridExample",
        modifier = modifier,
        onContent = {
            BeatGridLineRow(
                line = sampleBeatLine,
                bpm = EDITOR_BEAT_GRID_EXAMPLE_BPM,
                stacked = stacked
            )
        },
        offContent = {
            Text(
                text = EDITOR_ASSISTANT_EXAMPLE,
                fontFamily = FontFamily.Serif,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = colorScheme.onSurface
            )
        }
    )
}
