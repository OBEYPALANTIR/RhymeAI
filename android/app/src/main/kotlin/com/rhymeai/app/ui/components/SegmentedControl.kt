package com.rhymeai.app.ui.components

import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.snap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.ui.unit.lerp
import kotlin.math.abs

private val VisibleTrackHeight = 42.dp

/**
 * Single-choice segmented control with centered labels (no leading checkmark)
 * and a selection pill that slides toward the tapped segment instead of
 * swapping colors in place. Shared by every segmented picker in the app.
 */
@Composable
fun SlidingSegmentedControl(
    labels: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    fontSize: TextUnit = DesignTokens.Typography.caption
) {
    if (labels.isEmpty()) return
    val colorScheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(DesignTokens.Radius.pill)
    val animationsEnabled = LocalAnimationsEnabled.current
    val density = LocalDensity.current
    if (density.fontScale >= 1.5f && labels.size >= 3) {
        val stackedShape = RoundedCornerShape(DesignTokens.Radius.lg)
        Column(
            modifier.fillMaxWidth()
                .clip(stackedShape)
                .background(colorScheme.surfaceContainerLow)
                .border(1.dp, colorScheme.outline, stackedShape)
                .selectableGroup()
        ) {
            labels.forEachIndexed { index, label ->
                val selected = index == selectedIndex
                Box(
                    modifier = Modifier.fillMaxWidth()
                        .heightIn(min = DesignTokens.Touch.minTarget)
                        .then(if (selected) Modifier.background(colorScheme.primary) else Modifier)
                        .selectable(selected = selected, role = Role.RadioButton, onClick = { onSelect(index) })
                        .padding(horizontal = DesignTokens.Spacing.md, vertical = DesignTokens.Spacing.sm),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = fontSize,
                        textAlign = TextAlign.Center,
                        color = if (selected) colorScheme.onPrimary else colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        return
    }
    var trackWidthPx by remember { mutableIntStateOf(0) }
    val segmentWidth = if (trackWidthPx > 0) {
        with(density) { (trackWidthPx.toFloat() / labels.size).toDp() }
    } else {
        0.dp
    }
    // Animate only for user-driven selection changes. On (re)mount — e.g. a tab
    // switch recomposing the page — the highlight must appear already in place
    // instead of flying in from the first segment.
    var hasSettled by remember { mutableStateOf(false) }
    val initialIndex = remember { selectedIndex }
    if (!hasSettled && (selectedIndex != initialIndex)) hasSettled = true
    val targetOffset = segmentWidth * selectedIndex
    // State reference (no `by`): the offset and morph are read in the layout and
    // layer lambdas below, so each spring frame skips recomposition.
    val pillOffset = animateDpAsState(
        targetValue = targetOffset,
        animationSpec = if (animationsEnabled && hasSettled) DesignTokens.Motion.standardSpring(Dp.VisibilityThreshold) else snap(),
        label = "segmentedPillOffset"
    )

    // The highlight is a cell fill, not a floating pill: at rest it takes the
    // exact shape of its segment box — flat against the interior dividers, and
    // curved only on an outer edge when it occupies the first or last segment
    // (following the track's rounded ends). While traveling it rounds up, then
    // settles flat into the destination box.
    val trackRadius = DesignTokens.Radius.pill
    val travelRadius = 12.dp
    val restStart = if (selectedIndex == 0) trackRadius else 0.dp
    val restEnd = if (selectedIndex == labels.lastIndex) trackRadius else 0.dp

    Box(
        modifier = modifier
            .height(DesignTokens.Touch.minTarget)
            .onSizeChanged { trackWidthPx = it.width }
    ) {
        Box(
            modifier = Modifier
                .align(Alignment.Center)
                .fillMaxWidth()
                .height(VisibleTrackHeight)
                .clip(shape)
                .background(colorScheme.surfaceContainerLow)
                .border(1.dp, colorScheme.outline, shape)
        ) {
            if (segmentWidth > 0.dp) {
                Box(
                    Modifier
                        .offset { IntOffset(pillOffset.value.roundToPx(), 0) }
                        .width(segmentWidth)
                        .fillMaxHeight()
                        .graphicsLayer {
                            val travel = targetOffset - pillOffset.value
                            val morph = (abs(travel.value) / segmentWidth.value).coerceIn(0f, 1f)
                            val startRadius = lerp(restStart, travelRadius, morph)
                            val endRadius = lerp(restEnd, travelRadius, morph)
                            this.shape = RoundedCornerShape(
                                topStart = startRadius,
                                bottomStart = startRadius,
                                topEnd = endRadius,
                                bottomEnd = endRadius
                            )
                            clip = true
                        }
                        .background(colorScheme.primary)
                )
                for (i in 1 until labels.size) {
                    Box(
                        Modifier
                            .offset(x = segmentWidth * i - 0.5.dp)
                            .width(1.dp)
                            .fillMaxHeight()
                            .background(colorScheme.outline)
                    )
                }
            }
        }
        // Labels draw twice: onSurfaceVariant outside the pill's live bounds and an onPrimary
        // copy inside them, so the colour hand-off follows the pill edge mid-glyph. The clip
        // reads the offset at draw time, so a spring frame only redraws. Both are draw-only
        // layers; the segments themselves sit unclipped on top, so focus and press show on
        // the selected segment too.
        for (onPill in listOf(false, true)) {
            Row(
                Modifier
                    .fillMaxSize()
                    .clearAndSetSemantics {}
                    .drawWithContent {
                        val offsetPx = pillOffset.value.roundToPx().toFloat()
                        val widthPx = segmentWidth.roundToPx().toFloat()
                        // offset {} mirrors in RTL; the clip rect is physical.
                        val pillLeft = if (layoutDirection == LayoutDirection.Rtl) size.width - offsetPx - widthPx else offsetPx
                        clipRect(
                            left = pillLeft,
                            right = pillLeft + widthPx,
                            clipOp = if (onPill) ClipOp.Intersect else ClipOp.Difference
                        ) {
                            this@drawWithContent.drawContent()
                        }
                    }
            ) {
                labels.forEach { label ->
                    Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                        Text(
                            text = label,
                            fontSize = fontSize,
                            color = if (onPill) colorScheme.onPrimary else colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
        Row(Modifier.fillMaxSize().selectableGroup()) {
            labels.forEachIndexed { index, label ->
                val selected = index == selectedIndex
                // The ripple takes the content colour, so the selected segment's focus and press read on the ink pill.
                CompositionLocalProvider(LocalContentColor provides if (selected) colorScheme.onPrimary else colorScheme.onSurface) {
                    Box(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(shape)
                            .selectable(selected = selected, role = Role.RadioButton, onClick = { onSelect(index) })
                            .semantics { text = AnnotatedString(label) }
                    )
                }
            }
        }
    }
}
