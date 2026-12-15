package com.rhymeai.app.ui.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandIn
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.model.EditorFontSize
import com.rhymeai.app.data.model.OneLinerInstantAction
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.LocalHighTextContrastEnabled
import com.rhymeai.app.ui.theme.outlineStrongColorFor
import com.rhymeai.app.ui.theme.rhymeMatchColor
import com.rhymeai.app.ui.theme.subtleColorFor
import com.rhymeai.app.util.BeatGrid
import kotlin.math.roundToInt

internal const val EDITOR_SYLLABLE_EXAMPLE = "Ordinary quiet melody in rain"
internal const val EDITOR_RHYME_EXAMPLE = "Light in the rain\nNight and refrain"
internal const val EDITOR_ASSISTANT_CONTEXT_HEADING = "Assistant sees"
internal const val EDITOR_ASSISTANT_CONTEXT_LINE = "[Verse 1] Melody in light and rain · [Chorus] …"
internal const val EDITOR_ASSISTANT_STANZA_LINE = "[Current stanza] Beneath the rain"
internal const val EDITOR_ASSISTANT_EXAMPLE = "Beneath the rain"
internal const val EDITOR_BEAT_GRID_EXAMPLE_BPM = 90

// One type scale for every example box: sample lines read at `body-lg`, everything around them at the 13sp caption.
private val ExampleSampleSize = 16.sp
private val ExampleSampleLineHeight = 24.sp
private val ExampleSupportSize = DesignTokens.Typography.caption
private val ExampleSupportLineHeight = 18.sp
private val ExampleBoxPadding = 14.dp
private val ExampleStagePadding = 12.dp
private val ExampleBoxSpacing = 10.dp

internal data class EditorExampleState(
    val stateLabel: String,
    val caption: String,
    val accessibilityDescription: String
)

private fun toggleExampleState(
    title: String,
    enabled: Boolean,
    onCaption: String,
    offCaption: String
): EditorExampleState {
    val stateLabel = if (enabled) "On" else "Off"
    val caption = if (enabled) onCaption else offCaption
    return EditorExampleState(
        stateLabel = stateLabel,
        caption = caption,
        accessibilityDescription = "$title example: $stateLabel. $caption"
    )
}

internal fun dominantHandExampleState(hand: DominantHand): EditorExampleState {
    val stateLabel = hand.displayName
    val caption = when (hand) {
        DominantHand.LEFT -> "UnBlock, mic, and counts sit on the left."
        DominantHand.RIGHT -> "UnBlock, mic, and counts sit on the right."
    }
    return EditorExampleState(
        stateLabel = stateLabel,
        caption = caption,
        accessibilityDescription = "Dominant hand example: $stateLabel. $caption"
    )
}

/** "16 sp" for a whole size, "17.5 sp" otherwise. */
internal fun editorFontSizeLabel(sizeSp: Float): String {
    val size = EditorFontSize.clamped(sizeSp)
    return if (size % 1f == 0f) "${size.toInt()} sp" else "$size sp"
}

internal fun textSizeExampleState(sizeSp: Float): EditorExampleState {
    val stateLabel = editorFontSizeLabel(sizeSp)
    val caption = if (EditorFontSize.isDefault(sizeSp)) {
        "Lyrics show at the actual size, $stateLabel."
    } else {
        "Lyrics show at $stateLabel. Actual Size returns to ${editorFontSizeLabel(EditorFontSize.DEFAULT_SP)}."
    }
    return EditorExampleState(
        stateLabel = stateLabel,
        caption = caption,
        accessibilityDescription = "Text size example: $stateLabel. $caption"
    )
}

internal fun oneLinerInstantActionExampleState(action: OneLinerInstantAction): EditorExampleState {
    val stateLabel = action.displayName
    val caption = when (action) {
        OneLinerInstantAction.KEYBOARD -> "Opens One Liners ready to type with the keyboard up."
        OneLinerInstantAction.MIC -> "Opens One Liners recording right away."
    }
    return EditorExampleState(
        stateLabel = stateLabel,
        caption = caption,
        accessibilityDescription = "One Liners example: $stateLabel. $caption"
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

/** The header note shows only while the live preview draws underlines instead of colored words. */
internal fun syllableGuideStatusNote(enabled: Boolean, rhymesEnabled: Boolean): String? =
    if (enabled && rhymesEnabled) "Underlined with Rhyme Families" else null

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


/*
 * Motion: each example answers its switch by showing what changed, on the existing tiers only.
 * Things arrive on the 260ms state tier (standard curve), leave on the 160ms dismiss tier (exit
 * curve), and sizes settle on the standard spring. With animations removed every change snaps.
 */
private fun <T> exampleEnter(
    animate: Boolean,
    millis: Int = DesignTokens.Motion.standardMillis
): FiniteAnimationSpec<T> =
    if (animate) tween(millis, easing = DesignTokens.Motion.standardEasing) else snap()

private fun <T> exampleExit(animate: Boolean): FiniteAnimationSpec<T> =
    if (animate) tween(DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.exitEasing) else snap()

private fun exampleResize(animate: Boolean): FiniteAnimationSpec<IntSize> =
    if (animate) DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold) else snap()

/** Holds the last [value] that [shows] accepted, so content leaving on a transition keeps drawing it. */
@Composable
private fun <T> rememberLastShown(value: T, shows: (T) -> Boolean): T {
    val last = remember { LastShown(value) }
    if (shows(value)) last.value = value
    return last.value
}

private class LastShown<T>(var value: T)

/** Where the mini mic and UnBlock pill sit inside their cluster, in px from the cluster's left edge. */
internal data class HandClusterOffsets(val mic: Int, val pill: Int)

/**
 * The cluster at [progress] between Left (0: mic outermost on the left) and Right (1: mic outermost
 * on the right). The cluster keeps its width throughout; the mic crosses beneath the pill.
 */
internal fun dominantHandClusterOffsets(
    micWidth: Int,
    pillWidth: Int,
    gap: Int,
    progress: Float
): HandClusterOffsets {
    val p = progress.coerceIn(0f, 1f)
    return HandClusterOffsets(
        mic = ((pillWidth + gap) * p).roundToInt(),
        pill = ((micWidth + gap) * (1f - p)).roundToInt()
    )
}

/** Left edge of a [childWidth] item glided [progress] of the way across [availableWidth]. */
internal fun dominantHandGlideOffset(availableWidth: Int, childWidth: Int, progress: Float): Int =
    ((availableWidth - childWidth).coerceAtLeast(0) * progress.coerceIn(0f, 1f)).roundToInt()

@Composable
private fun exampleBorderColor(): androidx.compose.ui.graphics.Color {
    val appearance = LocalAppAppearance.current
    return if (LocalHighTextContrastEnabled.current) {
        outlineStrongColorFor(appearance)
    } else {
        MaterialTheme.colorScheme.outline
    }
}

/**
 * Shared anatomy for every Editor & Analysis example: one bordered card with an "Example" header,
 * one preview stage showing only the current state, and a caption. The toggle above already shows
 * the on/off state, so the card carries it only in its accessibility description.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SettingsExampleBox(
    state: EditorExampleState,
    testTag: String,
    modifier: Modifier = Modifier,
    statusNote: String? = null,
    content: @Composable () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val animate = LocalAnimationsEnabled.current
    val shownNote = rememberLastShown(statusNote) { it != null }

    // One combined description avoids UI test and screen-reader ambiguity with control labels above.
    Surface(
        modifier = modifier
            .fillMaxWidth()
            .testTag(testTag)
            .clearAndSetSemantics { contentDescription = state.accessibilityDescription },
        shape = RoundedCornerShape(DesignTokens.Radius.lg),
        color = colorScheme.surfaceContainerLow,
        border = BorderStroke(1.dp, exampleBorderColor())
    ) {
        Column(
            modifier = Modifier.padding(ExampleBoxPadding),
            verticalArrangement = Arrangement.spacedBy(ExampleBoxSpacing)
        ) {
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
                verticalArrangement = Arrangement.spacedBy(2.dp),
                itemVerticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Example",
                    fontSize = ExampleSupportSize,
                    lineHeight = ExampleSupportLineHeight,
                    fontWeight = FontWeight.Medium,
                    color = subtleColor
                )
                AnimatedVisibility(
                    visible = statusNote != null,
                    enter = fadeIn(exampleEnter(animate)) +
                        expandIn(exampleEnter(animate), expandFrom = Alignment.TopStart),
                    exit = fadeOut(exampleExit(animate)) +
                        shrinkOut(exampleExit(animate), shrinkTowards = Alignment.TopStart)
                ) {
                    Text(
                        text = shownNote.orEmpty(),
                        fontSize = ExampleSupportSize,
                        lineHeight = ExampleSupportLineHeight,
                        color = subtleColor
                    )
                }
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(colorScheme.background, RoundedCornerShape(DesignTokens.Radius.sm))
                    .padding(ExampleStagePadding)
            ) {
                content()
            }

            // The caption cross-fades in place; a change in its line count settles on the spring.
            AnimatedContent(
                targetState = state.caption,
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.TopStart,
                transitionSpec = {
                    fadeIn(exampleEnter(animate)) togetherWith fadeOut(exampleExit(animate)) using
                        SizeTransform { _, _ -> exampleResize(animate) }
                },
                label = "exampleCaption"
            ) { caption ->
                Text(
                    text = caption,
                    fontSize = ExampleSupportSize,
                    lineHeight = ExampleSupportLineHeight,
                    color = subtleColor
                )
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
    val animate = LocalAnimationsEnabled.current
    val density = LocalDensity.current
    val analyzed = rememberAnalysisText(
        text = text,
        enabled = rhymeEnabled,
        syllablesEnabled = syllablesEnabled
    )
    val currentAnalyzed by rememberUpdatedState(analyzed)
    // The first colouring after the page opens lands without motion; later switch changes dissolve.
    var settled by remember { mutableStateOf(false) }
    if (!settled && (!(rhymeEnabled || syllablesEnabled) || analyzed.spanStyles.isNotEmpty())) {
        SideEffect { settled = true }
    }
    val underlineActive = rhymeEnabled && syllablesEnabled
    val underlineAnalysis = remember(text, underlineActive) {
        analyzeSyllableUnderlines(text, enabled = underlineActive)
    }
    val underlineSpans = remember(underlineAnalysis, isDark) {
        colorSyllableUnderlines(underlineAnalysis, isDark)
    }
    // Switched off, the underlines retract along the lines they drew instead of vanishing first.
    val shownUnderlines = rememberLastShown(underlineSpans) { it.isNotEmpty() }
    val underlineReveal = animateFloatAsState(
        targetValue = if (underlineActive) 1f else 0f,
        animationSpec = if (underlineActive) exampleEnter(animate) else exampleExit(animate),
        label = "exampleUnderlineReveal"
    )
    val underlineMotion = rememberSyllableUnderlineMotion(motionKey)
    val underlineGap = with(density) { DesignTokens.Editor.syllableUnderlineGap.toPx() }
    val underlineWidth = with(density) { DesignTokens.Editor.syllableUnderlineWidth.toPx() }
    var textLayout by remember { mutableStateOf<TextLayoutResult?>(null) }

    val underlineBottomReserve = DesignTokens.Editor.syllableUnderlineGap + DesignTokens.Editor.syllableUnderlineWidth
    Box(
        modifier = modifier
            .fillMaxWidth()
            .animateContentSize(exampleResize(animate))
            .padding(bottom = if (underlineActive) underlineBottomReserve else 0.dp)
    ) {
        // Plain ink and the analysis colours dissolve into each other in place, on one baseline.
        Crossfade(
            targetState = analyzed,
            animationSpec = if (settled) exampleEnter(animate) else snap(),
            label = "exampleLyricInk"
        ) { shown ->
            Text(
                text = shown,
                fontSize = ExampleSampleSize,
                lineHeight = ExampleSampleLineHeight,
                color = colorScheme.onSurface,
                // Underlines follow the layout of the text being shown, not one fading out.
                onTextLayout = { layout -> if (layout.layoutInput.text == currentAnalyzed) textLayout = layout }
            )
        }
        Box(
            Modifier
                .matchParentSize()
                .graphicsLayer()
                // Drawn left to right like a pen stroke on the state tier; retracts on the dismiss tier.
                // Underlines draw below the text line (lineBottom + underlineGap), so extend the
                // clip rect vertically and horizontally for round stroke caps.
                .drawWithContent {
                    val reveal = underlineReveal.value
                    if (reveal > 0f) {
                        clipRect(
                            left = -underlineWidth,
                            top = 0f,
                            right = (size.width + underlineWidth) * reveal,
                            bottom = size.height + underlineGap + underlineWidth
                        ) { this@drawWithContent.drawContent() }
                    }
                }
                .syllableUnderlines(
                    text = text,
                    spans = shownUnderlines,
                    motion = underlineMotion,
                    animate = animate,
                    textLayoutResult = { textLayout },
                    underlineGap = underlineGap,
                    strokeWidth = underlineWidth
                )
        )
    }
}

@Composable
internal fun TextSizeExampleBox(sizeSp: Float) {
    SettingsExampleBox(
        state = textSizeExampleState(sizeSp),
        testTag = "editorTextSizeExample"
    ) {
        // The lyric line at the editor's own size, so the writer sees the zoom before leaving Settings.
        Text(
            text = EDITOR_ASSISTANT_EXAMPLE,
            fontSize = EditorFontSize.clamped(sizeSp).sp,
            lineHeight = editorLyricLineHeightSp(sizeSp).sp,
            color = MaterialTheme.colorScheme.onSurface
        )
    }
}

/** The editor's line box grows with the text, keeping the 17/27 sp lyric rhythm. */
internal fun editorLyricLineHeightSp(sizeSp: Float): Float =
    EditorFontSize.clamped(sizeSp) * DesignTokens.Editor.lyricLineHeight.value / DesignTokens.Editor.lyricFontSize.value

@Composable
internal fun OneLinerInstantActionExampleBox(action: OneLinerInstantAction) {
    val colors = MaterialTheme.colorScheme
    val animate = LocalAnimationsEnabled.current
    SettingsExampleBox(
        state = oneLinerInstantActionExampleState(action),
        testTag = "oneLinerInstantActionExample"
    ) {
        Crossfade(targetState = action, animationSpec = exampleEnter(animate), label = "oneLinerCaptureExample") { current ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
            ) {
                when (current) {
                    OneLinerInstantAction.KEYBOARD -> {
                        Box(Modifier.width(1.dp).height(16.dp).background(colors.onSurface))
                        Text(
                            "Say it or type it",
                            modifier = Modifier.weight(1f),
                            fontSize = ExampleSampleSize,
                            lineHeight = ExampleSampleLineHeight,
                            color = colors.onSurfaceVariant
                        )
                        Icon(
                            Icons.Default.Keyboard, contentDescription = null,
                            modifier = Modifier.size(18.dp), tint = colors.onSurfaceVariant
                        )
                    }
                    OneLinerInstantAction.MIC -> {
                        Box(Modifier.size(8.dp).background(colors.error, CircleShape))
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            listOf(6, 12, 18, 10, 14, 6).forEach { height ->
                                Box(Modifier.width(3.dp).height(height.dp).background(colors.onSurfaceVariant, CircleShape))
                            }
                        }
                        Text(
                            "Listening",
                            fontSize = ExampleSampleSize,
                            lineHeight = ExampleSampleLineHeight,
                            color = colors.onSurface
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun DominantHandExampleBox(
    dominantHand: DominantHand,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val animate = LocalAnimationsEnabled.current
    val state = remember(dominantHand) { dominantHandExampleState(dominantHand) }
    // 0 is Left, 1 is Right: the counts and the UnBlock + mic cluster glide across the page together.
    val glide = animateFloatAsState(
        targetValue = if (dominantHand == DominantHand.RIGHT) 1f else 0f,
        animationSpec = if (animate) DesignTokens.Motion.standardSpring() else snap(),
        label = "dominantHandGlide"
    )
    val barShape = RoundedCornerShape(DesignTokens.Radius.xs)

    SettingsExampleBox(
        state = state,
        testTag = "editorDominantHandExample",
        modifier = modifier
    ) {
        // Keep physical left/right preview order even under RTL locales.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                HandGlide(progress = { glide.value }) {
                    Text(
                        text = "14w · 21s",
                        fontSize = ExampleSupportSize,
                        lineHeight = ExampleSupportLineHeight,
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
                HandGlide(progress = { glide.value }) {
                    HandCluster(progress = { glide.value })
                }
            }
        }
    }
}

/** Places its one child [progress] of the way across the stage, read at layout time only. */
@Composable
private fun HandGlide(progress: () -> Float, content: @Composable () -> Unit) {
    Layout(content = content, modifier = Modifier.fillMaxWidth()) { measurables, constraints ->
        val child = measurables.first().measure(constraints.copy(minWidth = 0))
        layout(constraints.maxWidth, child.height) {
            child.place(dominantHandGlideOffset(constraints.maxWidth, child.width, progress()), 0)
        }
    }
}

/** The mic and UnBlock pill; the mic always ends on the outer edge, crossing beneath the pill. */
@Composable
private fun HandCluster(progress: () -> Float) {
    Layout(content = {
        MiniMicBadge()
        MiniUnBlockPill()
    }) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val mic = measurables[0].measure(loose)
        val pill = measurables[1].measure(loose)
        val gap = DesignTokens.Spacing.sm.roundToPx()
        val height = maxOf(mic.height, pill.height)
        layout(mic.width + gap + pill.width, height) {
            val offsets = dominantHandClusterOffsets(mic.width, pill.width, gap, progress())
            // Placed first, so it is drawn beneath the pill.
            mic.place(offsets.mic, (height - mic.height) / 2)
            pill.place(offsets.pill, (height - pill.height) / 2)
        }
    }
}

@Composable
private fun MiniUnBlockPill() {
    val colorScheme = MaterialTheme.colorScheme
    Row(
        modifier = Modifier
            .background(colorScheme.primary, RoundedCornerShape(DesignTokens.Radius.pill))
            .padding(horizontal = 12.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = Icons.Default.Edit,
            contentDescription = null,
            tint = colorScheme.onPrimary,
            modifier = Modifier.size(14.dp)
        )
        Text(
            text = "UnBlock",
            fontSize = 13.sp,
            lineHeight = 18.sp,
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
            .size(30.dp)
            .background(colorScheme.surfaceContainerHighest, CircleShape),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = Icons.Default.Mic,
            contentDescription = null,
            tint = colorScheme.onSurface,
            modifier = Modifier.size(16.dp)
        )
    }
}

@Composable
private fun SerifSampleLine(text: AnnotatedString) {
    Text(
        text = text,
        fontFamily = FontFamily.Serif,
        fontSize = ExampleSampleSize,
        lineHeight = ExampleSampleLineHeight,
        color = MaterialTheme.colorScheme.onSurface
    )
}

/**
 * A secondary row that opens beneath an anchored sample line with the Settings disclosure grammar:
 * it opens from the line over the settle tier while fading in on the state tier, and closes and
 * fades on the dismiss tier.
 */
@Composable
private fun ExampleRevealBelow(visible: Boolean, content: @Composable () -> Unit) {
    val animate = LocalAnimationsEnabled.current
    AnimatedVisibility(
        visible = visible,
        enter = expandVertically(
            exampleEnter(animate, DesignTokens.Motion.settleMillis),
            expandFrom = Alignment.Top
        ) + fadeIn(exampleEnter(animate)),
        exit = shrinkVertically(exampleExit(animate), shrinkTowards = Alignment.Top) +
            fadeOut(exampleExit(animate))
    ) {
        Box(Modifier.padding(top = DesignTokens.Spacing.xs)) { content() }
    }
}

@Composable
internal fun SyllableGuideExampleBox(
    isSyllableColoringEnabled: Boolean,
    isRhymeHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val state = remember(isSyllableColoringEnabled, isRhymeHighlightEnabled) {
        syllableGuideExampleState(
            enabled = isSyllableColoringEnabled,
            rhymesEnabled = isRhymeHighlightEnabled
        )
    }

    SettingsExampleBox(
        state = state,
        testTag = "editorSyllableGuideExample",
        modifier = modifier,
        statusNote = syllableGuideStatusNote(
            enabled = isSyllableColoringEnabled,
            rhymesEnabled = isRhymeHighlightEnabled
        )
    ) {
        LyricsSampleText(
            text = EDITOR_SYLLABLE_EXAMPLE,
            rhymeEnabled = isSyllableColoringEnabled && isRhymeHighlightEnabled,
            syllablesEnabled = isSyllableColoringEnabled,
            motionKey = "settingsSyllableGuideExample"
        )
    }
}

@Composable
internal fun RhymeFamiliesExampleBox(
    isRhymeHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val state = remember(isRhymeHighlightEnabled) {
        rhymeFamiliesExampleState(enabled = isRhymeHighlightEnabled)
    }

    SettingsExampleBox(
        state = state,
        testTag = "editorRhymeFamiliesExample",
        modifier = modifier
    ) {
        LyricsSampleText(
            text = EDITOR_RHYME_EXAMPLE,
            rhymeEnabled = isRhymeHighlightEnabled,
            syllablesEnabled = false,
            motionKey = "settingsRhymeFamiliesExample"
        )
    }
}

@Composable
internal fun WholeSongContextExampleBox(
    useWholeSongContext: Boolean,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val subtleColor = subtleColorFor(LocalAppAppearance.current)
    val animate = LocalAnimationsEnabled.current
    val rise = with(LocalDensity.current) { 6.dp.roundToPx() }
    val state = remember(useWholeSongContext) {
        wholeSongContextExampleState(enabled = useWholeSongContext)
    }

    SettingsExampleBox(
        state = state,
        testTag = "editorWholeSongContextExample",
        modifier = modifier
    ) {
        // The caption states the rule; the stage shows the context snippet the assistant receives.
        Column(verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)) {
            Text(
                text = EDITOR_ASSISTANT_CONTEXT_HEADING,
                fontSize = ExampleSupportSize,
                lineHeight = ExampleSupportLineHeight,
                fontWeight = FontWeight.Medium,
                color = subtleColor
            )
            // Widening the scope lifts the whole-song line in from below; narrowing it settles the
            // stanza line in from above. The heading stays put.
            AnimatedContent(
                targetState = useWholeSongContext,
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.TopStart,
                transitionSpec = {
                    val from = if (targetState) rise else -rise
                    (fadeIn(exampleEnter(animate)) + slideInVertically(exampleEnter(animate)) { from }) togetherWith
                        fadeOut(exampleExit(animate)) using
                        SizeTransform { _, _ -> exampleResize(animate) }
                },
                label = "exampleAssistantScope"
            ) { wholeSong ->
                Text(
                    text = if (wholeSong) EDITOR_ASSISTANT_CONTEXT_LINE else EDITOR_ASSISTANT_STANZA_LINE,
                    fontSize = ExampleSampleSize,
                    lineHeight = ExampleSampleLineHeight,
                    color = colorScheme.onSurface
                )
            }
        }
    }
}

@Composable
internal fun StressIpaExampleBox(
    isStressPreviewEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val state = remember(isStressPreviewEnabled) {
        stressIpaExampleState(enabled = isStressPreviewEnabled)
    }

    SettingsExampleBox(
        state = state,
        testTag = "editorStressIpaExample",
        modifier = modifier
    ) {
        Column {
            SerifSampleLine(AnnotatedString(EDITOR_ASSISTANT_EXAMPLE))
            ExampleRevealBelow(visible = isStressPreviewEnabled) {
                ProsodyPreview(text = EDITOR_ASSISTANT_EXAMPLE)
            }
        }
    }
}

@Composable
internal fun HighlightRhymesExampleBox(
    isHighlightEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val appearance = LocalAppAppearance.current
    val animate = LocalAnimationsEnabled.current
    val ink = MaterialTheme.colorScheme.onSurface
    val state = remember(isHighlightEnabled) {
        highlightRhymesExampleState(enabled = isHighlightEnabled)
    }
    // Only the end word's colour moves; "Beneath the " never re-lays out.
    val wordColor by animateColorAsState(
        targetValue = if (isHighlightEnabled) rhymeMatchColor(appearance.isDark) else ink,
        animationSpec = if (isHighlightEnabled) exampleEnter(animate) else exampleExit(animate),
        label = "exampleRhymeMatch"
    )
    // The word keeps its weight and underline until the colour has drained back to ink.
    val marked = isHighlightEnabled || wordColor != ink
    val line = remember(marked, wordColor) {
        if (marked) rhymeMatchAnnotated(EDITOR_ASSISTANT_EXAMPLE, wordColor) else AnnotatedString(EDITOR_ASSISTANT_EXAMPLE)
    }

    SettingsExampleBox(
        state = state,
        testTag = "editorHighlightRhymesExample",
        modifier = modifier
    ) {
        SerifSampleLine(line)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun BeatGridExampleBox(
    isBeatGridEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val state = remember(isBeatGridEnabled) {
        beatGridExampleState(enabled = isBeatGridEnabled)
    }
    val sampleBeatLine = remember {
        BeatGrid.compute(EDITOR_ASSISTANT_EXAMPLE, bpm = EDITOR_BEAT_GRID_EXAMPLE_BPM).lines.first()
    }
    val fitColor = beatGridFitColor(sampleBeatLine.fit)

    SettingsExampleBox(
        state = state,
        testTag = "editorBeatGridExample",
        modifier = modifier
    ) {
        // The suggestion line stays anchored; the beat bar and fit open beneath it.
        Column {
            SerifSampleLine(AnnotatedString(EDITOR_ASSISTANT_EXAMPLE))
            ExampleRevealBelow(visible = isBeatGridEnabled) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs),
                    itemVerticalAlignment = Alignment.CenterVertically
                ) {
                    BeatSegments(beats = sampleBeatLine.beats, beatsPerBar = 4, color = fitColor)
                    BeatGridMetrics(
                        line = sampleBeatLine,
                        bpm = EDITOR_BEAT_GRID_EXAMPLE_BPM,
                        color = fitColor,
                        stacked = true
                    )
                }
            }
        }
    }
}
