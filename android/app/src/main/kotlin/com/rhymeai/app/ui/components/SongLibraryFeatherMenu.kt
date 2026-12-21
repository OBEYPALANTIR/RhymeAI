package com.rhymeai.app.ui.components

import android.os.Build
import android.view.HapticFeedbackConstants
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalReducedTransparencyEnabled
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Geometry and timing of the Song Library's feather fan-out (design 01/02): each action sits on an
 * arm anchored at the feather's centre, swung to its angle and pushed out [RadiusDp]; 0° is straight
 * up and the arms sweep toward the screen's middle (left for a right hand, right when mirrored).
 */
internal object FeatherFan {
    const val ButtonSizeDp = 64f
    const val ActionSizeDp = 48f
    const val RadiusDp = 128f
    val AnglesDeg = floatArrayOf(0f, 30f, 60f, 90f)

    const val PressScale = 0.98f
    const val StartScale = 0.4f
    const val OpenFirstDelayMillis = 60
    const val OpenStaggerMillis = 40
    const val LabelFirstDelayMillis = 320
    const val LabelStaggerMillis = 40
    const val LabelFadeMillis = 160
    const val LabelCloseMillis = 100
    const val CloseMillis = 160
    const val CloseStaggerMillis = 20
    const val ReducedFadeMillis = 260
    const val ScrimAlpha = 0.5f
    const val BlurDp = 12f

    /** The settle spring (response 0.42 s, damping 0.80): stiffness (2π / response)². */
    const val SpringDamping = 0.80f
    val SpringStiffness: Float = ((2.0 * PI / 0.42) * (2.0 * PI / 0.42)).toFloat()

    /** An action's centre in dp from the feather's centre (y down) at [progress] of its swing. */
    fun actionOffsetDp(angleDeg: Float, progress: Float = 1f, mirrored: Boolean = false): Pair<Float, Float> {
        val radians = angleDeg * progress * PI / 180.0
        val radius = RadiusDp * progress
        val side = if (mirrored) 1.0 else -1.0
        return (side * sin(radians) * radius).toFloat() to (-cos(radians) * radius).toFloat()
    }

    /** Opening swings the actions out in order, 40 ms apart. */
    fun openDelayMillis(index: Int): Int = OpenFirstDelayMillis + OpenStaggerMillis * index

    /** Closing is last in, first out, 20 ms apart. */
    fun closeDelayMillis(index: Int, count: Int): Int = CloseStaggerMillis * (count - 1 - index)

    fun labelDelayMillis(index: Int): Int = LabelFirstDelayMillis + LabelStaggerMillis * index

    /** Gap between neighbouring circles: the chord between arms 30° apart less one diameter. */
    fun neighbourGapDp(): Float = (2.0 * RadiusDp * sin(15.0 * PI / 180.0)).toFloat() - ActionSizeDp
}

internal data class FeatherAction(val label: String, val icon: ImageVector, val onClick: () -> Unit)

/** Holds whether the fan is open and how far its backdrop is in, so the library behind can blur with it. */
@Stable
internal class FeatherFanState {
    var expanded by mutableStateOf(false)
    internal var backdrop by mutableFloatStateOf(0f)
}

@Composable
internal fun rememberFeatherFanState(): FeatherFanState = remember { FeatherFanState() }

/**
 * Blurs the library under an open fan (12 dp at full backdrop) where the platform blurs content
 * (API 31+); elsewhere, under Reduce Motion or reduced transparency, the dim alone separates the layers.
 */
@Composable
internal fun Modifier.featherBackdropBlur(state: FeatherFanState): Modifier {
    val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
        LocalAnimationsEnabled.current && !LocalReducedTransparencyEnabled.current
    val amount = state.backdrop
    return if (blurs && amount > 0f) this.blur((FeatherFan.BlurDp * amount).dp) else this
}

/**
 * The feather button and its fan of actions, laid over the whole library: a 50% dim scrim that closes
 * the fan, the circles, and the 72 dp feather at the bottom corner of the writer's hand.
 */
@Composable
internal fun BoxScope.FeatherFanMenu(
    state: FeatherFanState,
    actions: List<FeatherAction>,
    mirrored: Boolean,
    visible: Boolean,
    margin: Dp,
    modifier: Modifier = Modifier
) {
    val animationsEnabled = LocalAnimationsEnabled.current
    val view = LocalView.current
    val colorScheme = MaterialTheme.colorScheme
    val corner = if (mirrored) AbsoluteAlignment.BottomLeft else AbsoluteAlignment.BottomRight
    val expanded = state.expanded && visible
    val count = actions.size.coerceAtMost(FeatherFan.AnglesDeg.size)

    BackHandler(enabled = expanded) { state.expanded = false }

    val scrim = remember { Animatable(0f) }
    val travel = remember { List(FeatherFan.AnglesDeg.size) { Animatable(0f) } }
    val alpha = remember { List(FeatherFan.AnglesDeg.size) { Animatable(0f) } }
    val labels = remember { List(FeatherFan.AnglesDeg.size) { Animatable(0f) } }
    val firstAction = remember { FocusRequester() }

    LaunchedEffect(expanded, animationsEnabled, count) {
        val target = if (expanded) 1f else 0f
        launch {
            scrim.animateTo(
                target,
                tween(if (!animationsEnabled || expanded) FeatherFan.ReducedFadeMillis else FeatherFan.CloseMillis, easing = DesignTokens.Motion.standardEasing)
            )
        }
        for (index in 0 until count) {
            if (!animationsEnabled) {
                // Reduce Motion: the circles fade in place; nothing travels.
                travel[index].snapTo(1f)
                launch { alpha[index].animateTo(target, tween(FeatherFan.ReducedFadeMillis, easing = DesignTokens.Motion.standardEasing)) }
                launch { labels[index].animateTo(target, tween(FeatherFan.ReducedFadeMillis, easing = DesignTokens.Motion.standardEasing)) }
            } else if (expanded) {
                launch {
                    delay(FeatherFan.openDelayMillis(index).toLong())
                    launch { alpha[index].animateTo(1f, tween(FeatherFan.LabelFadeMillis, easing = DesignTokens.Motion.standardEasing)) }
                    travel[index].animateTo(1f, spring(FeatherFan.SpringDamping, FeatherFan.SpringStiffness, 0.001f))
                }
                launch {
                    delay(FeatherFan.labelDelayMillis(index).toLong())
                    labels[index].animateTo(1f, tween(FeatherFan.LabelFadeMillis, easing = DesignTokens.Motion.standardEasing))
                }
            } else {
                launch { labels[index].animateTo(0f, tween(FeatherFan.LabelCloseMillis, easing = DesignTokens.Motion.exitEasing)) }
                launch {
                    delay(FeatherFan.closeDelayMillis(index, count).toLong())
                    launch { alpha[index].animateTo(0f, tween(FeatherFan.CloseMillis, easing = DesignTokens.Motion.exitEasing)) }
                    travel[index].animateTo(0f, tween(FeatherFan.CloseMillis, easing = DesignTokens.Motion.exitEasing))
                }
            }
        }
        if (expanded && count > 0) runCatching { firstAction.requestFocus() }
    }
    state.backdrop = scrim.value

    if (scrim.value > 0f) {
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { this.alpha = scrim.value }
                .background(colorScheme.scrim.copy(alpha = FeatherFan.ScrimAlpha))
                .clickable(interactionSource = null, indication = null, onClickLabel = "Close new menu") { state.expanded = false }
                .clearAndSetSemantics { }
        )
    }

    val density = LocalDensity.current
    val buttonInset = margin
    val actionInset = margin + ((FeatherFan.ButtonSizeDp - FeatherFan.ActionSizeDp) / 2f).dp
    for (index in 0 until count) {
        val shown = alpha[index].value > 0f
        if (!shown && !expanded) continue
        val action = actions[index]
        val angle = FeatherFan.AnglesDeg[index]
        val labelAbove = angle == 0f
        Box(
            Modifier
                .align(corner)
                .padding(start = actionInset, end = actionInset, bottom = actionInset)
                .graphicsLayer {
                    val (dx, dy) = FeatherFan.actionOffsetDp(angle, travel[index].value, mirrored)
                    translationX = with(density) { dx.dp.toPx() }
                    translationY = with(density) { dy.dp.toPx() }
                    val scale = FeatherFan.StartScale + (1f - FeatherFan.StartScale) * travel[index].value
                    scaleX = scale
                    scaleY = scale
                    this.alpha = alpha[index].value
                }
        ) {
            Layout(
                content = {
                    Surface(
                        onClick = {
                            state.expanded = false
                            action.onClick()
                        },
                        enabled = expanded,
                        shape = CircleShape,
                        color = colorScheme.onSurface,
                        contentColor = colorScheme.surface,
                        shadowElevation = 6.dp,
                        modifier = Modifier
                            .size(FeatherFan.ActionSizeDp.dp)
                            .then(if (index == 0) Modifier.focusRequester(firstAction) else Modifier)
                            .semantics { contentDescription = action.label }
                    ) {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(action.icon, contentDescription = null, modifier = Modifier.size(if (index == 0) 26.dp else 24.dp))
                        }
                    }
                    Text(
                        action.label,
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = colorScheme.onSurface,
                        maxLines = 1,
                        modifier = Modifier
                            .graphicsLayer { this.alpha = labels[index].value }
                            .background(colorScheme.surface, RoundedCornerShape(8.dp))
                            .padding(horizontal = 8.dp, vertical = 4.dp)
                            .clearAndSetSemantics { }
                    )
                }
            ) { measurables, constraints ->
                val loose = constraints.copy(minWidth = 0, minHeight = 0)
                val circle = measurables[0].measure(loose)
                val label = measurables[1].measure(loose.copy(maxWidth = Int.MAX_VALUE.coerceAtMost(4096)))
                val gap = 8.dp.roundToPx()
                layout(circle.width, circle.height) {
                    circle.place(0, 0)
                    when {
                        labelAbove -> label.place((circle.width - label.width) / 2, -label.height - gap)
                        mirrored -> label.place(circle.width + gap + 2.dp.roundToPx(), (circle.height - label.height) / 2)
                        else -> label.place(-label.width - gap - 2.dp.roundToPx(), (circle.height - label.height) / 2)
                    }
                }
            }
        }
    }

    FeatherButton(
        expanded = expanded,
        visible = visible,
        onToggle = { state.expanded = !state.expanded },
        onPressDown = { view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY) },
        modifier = modifier
            .align(corner)
            .padding(start = buttonInset, end = buttonInset, bottom = buttonInset)
    )
}

@Composable
private fun FeatherButton(
    expanded: Boolean,
    visible: Boolean,
    onToggle: () -> Unit,
    onPressDown: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val animationsEnabled = LocalAnimationsEnabled.current
    val interactions = remember { MutableInteractionSource() }
    val pressed by interactions.collectIsPressedAsState()
    LaunchedEffect(interactions) {
        interactions.interactions.collect { if (it is PressInteraction.Press) onPressDown() }
    }
    val pressScale by animateFloatAsState(
        targetValue = if (pressed && animationsEnabled) FeatherFan.PressScale else 1f,
        animationSpec = tween(DesignTokens.Motion.feedbackMillis, easing = DesignTokens.Motion.standardEasing),
        label = "featherPress"
    )
    // Select mode and a lifted note hand the corner to their own controls: the feather shrinks away.
    val shown by animateFloatAsState(
        targetValue = if (visible) 1f else 0f,
        animationSpec = tween(if (visible) DesignTokens.Motion.standardMillis else DesignTokens.Motion.dismissMillis, easing = DesignTokens.Motion.standardEasing),
        label = "featherShown"
    )
    if (shown <= 0f && !visible) return
    Surface(
        onClick = onToggle,
        enabled = visible,
        shape = CircleShape,
        color = colorScheme.onSurface,
        contentColor = colorScheme.surface,
        shadowElevation = 8.dp,
        interactionSource = interactions,
        modifier = modifier
            .size(FeatherFan.ButtonSizeDp.dp)
            .graphicsLayer {
                val scale = pressScale * (0.6f + 0.4f * shown)
                scaleX = scale
                scaleY = scale
                alpha = shown
            }
            .semantics {
                contentDescription = if (expanded) "Close new menu" else "New"
                stateDescription = if (expanded) "Expanded" else "Collapsed"
            }
    ) {
        // The feather stays still while the fan moves around it.
        Icon(FeatherIcons.Quill, contentDescription = null, modifier = Modifier.size(FeatherFan.ButtonSizeDp.dp))
    }
}

/** Icons drawn from the design's SVG paths; [Icon] tints them with the content colour. */
internal object FeatherIcons {
    private fun icon(name: String, strokes: List<String>, fills: List<String> = emptyList(), strokeWidth: Float = 2f): ImageVector =
        ImageVector.Builder(name, 24.dp, 24.dp, 24f, 24f).apply {
            fills.forEach { addPath(addPathNodes(it), fill = SolidColor(Color.Black)) }
            strokes.forEach {
                addPath(
                    addPathNodes(it), fill = null, stroke = SolidColor(Color.Black), strokeLineWidth = strokeWidth,
                    strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round
                )
            }
        }.build()

    /** The feather of the 72 dp button: the design's quill in its 1444-unit box (offset 244). */
    val Quill: ImageVector = ImageVector.Builder("Quill", 72.dp, 72.dp, 1444f, 1444f)
        .addGroup(translationX = -244f, translationY = -244f)
        .addPath(addPathNodes("M1063 580 L1296 765 L1240 836 L1007 651 Z"), fill = SolidColor(Color.Black))
        .addPath(
            addPathNodes("M805 769 L992 669 L1226 855 L1173 1060 L675 1352 L920 1041 L975 1032 L968 941 L876 955 L881 1010 L635 1322 Z"),
            fill = SolidColor(Color.Black)
        )
        .clearGroup()
        .build()

    val NewSong: ImageVector = icon(
        "NewSong",
        strokes = listOf("M9 17V5l9-2v9", "M19 17v5M16.5 19.5h5", "M4 17a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0", "M13 14a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0"),
        fills = listOf("M4 17a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0", "M13 14a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0")
    )
    val ImportSong: ImageVector = icon("ImportSong", listOf("M12 3.5v11", "M7.5 10l4.5 4.5 4.5-4.5", "M4.5 14.5v3a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2v-3"))
    val Template: ImageVector = icon(
        "Template",
        listOf("M6.5 3h11a1.5 1.5 0 0 1 1.5 1.5v15a1.5 1.5 0 0 1 -1.5 1.5h-11a1.5 1.5 0 0 1 -1.5 -1.5v-15a1.5 1.5 0 0 1 1.5 -1.5z", "M8.5 7.5h7M8.5 11h7M8.5 14.5h4")
    )
    val OneLiners: ImageVector = icon(
        "OneLiners", strokes = emptyList(),
        fills = listOf("M4 18v-5.5C4 8.4 6 6 9.5 5l.6 1.6C8 7.5 7.2 9 7.1 11H10v7H4Zm10 0v-5.5c0-4.1 2-6.5 5.5-7.5l.6 1.6c-2.1.9-2.9 2.4-3 4.4H20v7h-6Z")
    )
    val TrashLid: ImageVector = icon("TrashLid", listOf("M3.5 6.5h17", "M9 6.5V4.2h6v2.3"), strokeWidth = 1.9f)
    val TrashBody: ImageVector = icon("TrashBody", listOf("M5.8 9 7 20h10l1.2-11", "M10 12v5M14 12v5"), strokeWidth = 1.9f)
    val TrashSmall: ImageVector = icon("TrashSmall", listOf("M3.5 6.5h17M9 6.5V4.2h6v2.3M5.8 9 7 20h10l1.2-11"), strokeWidth = 2.2f)
}
