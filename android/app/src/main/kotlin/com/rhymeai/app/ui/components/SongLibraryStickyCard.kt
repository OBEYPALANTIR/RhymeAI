package com.rhymeai.app.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.data.model.NoteSwatch
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.util.SectionMap
import com.rhymeai.app.util.SyllableCounter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

/** Song Library sticky-note palette and gesture constants (design 04). */
internal object StickyNote {
    val Ink = Color(0xFF1A1917)
    val InkSecondary = Color(0xAD1A1917) // 68%: 4.5:1 or better on every note colour
    val TrashIdle = Color(0xFF2B2B28)
    val TrashIdleIcon = Color(0xFFFF8A80)
    val TrashHot = Color(0xFFFF6B5E)
    val TrashHotIcon = Color(0xFF1A0F0E)
    val Shape = RoundedCornerShape(topStart = 8.dp, topEnd = 8.dp, bottomStart = 8.dp, bottomEnd = 20.dp)
    val MinCardHeight: Dp = 152.dp
    val GridGap: Dp = 12.dp

    const val HoldMillis = 450L
    const val LiftScale = 1.05f
    const val LiftRotationDeg = -1.5f
    const val PressScale = 0.97f
    const val SelectedScale = 0.96f
    const val SiblingDimAlpha = 0.6f
    const val TrashSizeDp = 72f
    const val TrashHoverDp = 74f
    const val TrashNearDp = 240f
    const val TrashHoverScale = 1.18f
    const val LidOpenDeg = -28f
    const val TossStaggerMillis = 60
    const val TossMillis = 320
    /** A toss's flight curve: slow out of the hand, quick into the bin. */
    val TossEasing = CubicBezierEasing(0.5f, 0f, 0.9f, 0.4f)
    /** The design's settle curve, a short overshoot, for the bin rising and the lid. */
    val SettleEasing = CubicBezierEasing(0.2f, 0.9f, 0.3f, 1.05f)

    fun color(project: SongProject): Color = Color(NoteSwatch.forSong(project.id, project.noteColor).argb)
}

/** Where a lifted note is and how it looks while dragged toward the bin. */
internal data class StickyDragPose(
    val near: Float,
    val hovering: Boolean,
    val scale: Float,
    val rotationDeg: Float,
    val crumple: Float
)

internal object StickyDrag {
    /**
     * [dxDp] is the drag so far; [distanceDp] the dragged note's centre to the bin's centre. Closer
     * than 240 dp the note shrinks and straightens; past a quarter of the way it starts to crumple
     * and spin; within 74 dp the bin is hot.
     */
    fun pose(dxDp: Float, distanceDp: Float): StickyDragPose {
        val near = ((StickyNote.TrashNearDp - distanceDp) / StickyNote.TrashNearDp).coerceIn(0f, 1f)
        val tilt = (dxDp * 0.04f).coerceIn(-6f, 6f) * (1f - near)
        val crumple = ((near - 0.25f) / 0.55f).coerceIn(0f, 1f)
        return StickyDragPose(
            near = near,
            hovering = distanceDp < StickyNote.TrashHoverDp,
            scale = StickyNote.LiftScale - 0.45f * near,
            rotationDeg = tilt + crumple * 140f,
            crumple = crumple
        )
    }

    fun distanceDp(dx: Float, dy: Float): Float = hypot(dx, dy)
}

/** A deterministic 0..1 value per song and index, so each note crumples the same way every time. */
internal fun stickyNoise(id: String, k: Int): Float {
    val seed = (NoteSwatch.forSong(id, null).ordinal + 1) * 7 + (id.fold(0) { acc, c -> (acc * 31 + c.code) and 0xffff } % 997)
    val v = sin(seed * 12.9898 + k * 78.233) * 43758.5453
    return (v - floor(v)).toFloat()
}

private val rectPoints = listOf(
    0f to 0f, 0.25f to 0f, 0.5f to 0f, 0.75f to 0f, 1f to 0f, 1f to 0.25f, 1f to 0.5f, 1f to 0.75f,
    1f to 1f, 0.75f to 1f, 0.5f to 1f, 0.25f to 1f, 0f to 1f, 0f to 0.75f, 0f to 0.5f, 0f to 0.25f
)

/**
 * The note's outline at [amount] of a crumple: its sixteen edge points pulled toward a jittered
 * ball at the centre, wobbling on the way. Zero is the plain sticky-note shape.
 */
internal fun crumpleShape(id: String, amount: Float): Shape {
    if (amount <= 0f) return StickyNote.Shape
    return GenericShape { size, _ ->
        val w = size.width
        val h = size.height
        val ball = 0.25f * min(w, h) / 0.9f
        rectPoints.forEachIndexed { k, (fx, fy) ->
            val px = fx * w
            val py = fy * h
            val angle = atan2(py - h / 2f, px - w / 2f) + (stickyNoise(id, k) - 0.5f) * 0.35f
            val r = ball * (0.8f + 0.4f * stickyNoise(id, k + 31))
            val bx = w / 2f + cos(angle) * r
            val by = h / 2f + sin(angle) * r
            val wobble = sin(PI.toFloat() * min(1f, amount * 1.4f)) * (10f / 168f) * w * (stickyNoise(id, k + 57) - 0.5f)
            val x = px + (bx - px) * amount + wobble
            val y = py + (by - py) * amount - wobble
            if (k == 0) moveTo(x, y) else lineTo(x, y)
        }
        close()
    }
}

/** Three bands of paper facets (dark folds, light ridges) at angles drawn from the song id. */
private fun Modifier.paperCreases(id: String, amount: Float): Modifier = drawWithContent {
    drawContent()
    if (amount <= 0f) return@drawWithContent
    val a = floor(stickyNoise(id, 3) * 180f)
    val angles = floatArrayOf(a, a + 70f + floor(stickyNoise(id, 4) * 40f), a + 140f)
    val bands = arrayOf(
        floatArrayOf(0f, .18f, -.22f, .18f, .34f, .18f, .34f, .52f, -.12f, .52f, .63f, .22f, .63f, 1f, -.2f),
        floatArrayOf(0f, .28f, .16f, .28f, .47f, -.18f, .47f, .71f, .1f, .71f, 1f, -.16f),
        floatArrayOf(0f, .4f, -.12f, .4f, .58f, .14f, .58f, 1f, -.1f)
    )
    val span = hypot(size.width, size.height)
    val origin = Offset((size.width - span) / 2f, (size.height - span) / 2f)
    angles.forEachIndexed { layer, angle ->
        rotate(angle - 90f) {
            val stops = bands[layer]
            for (i in stops.indices step 3) {
                val shade = stops[i + 2]
                drawRect(
                    color = if (shade < 0f) Color.Black.copy(alpha = -shade * amount) else Color.White.copy(alpha = shade * amount),
                    topLeft = Offset(origin.x + stops[i] * span, origin.y),
                    size = Size((stops[i + 1] - stops[i]) * span, span)
                )
            }
        }
    }
}

/** One song as a pastel sticky note: pin, title, first line, tags, date and word count. */
@Composable
internal fun StickyNoteCard(
    project: SongProject,
    selecting: Boolean,
    selected: Boolean,
    crumple: Float,
    modifier: Modifier = Modifier,
    elevation: Dp = 6.dp
) {
    val animationsEnabled = LocalAnimationsEnabled.current
    val dateText = remember(project.updatedAt) { SimpleDateFormat("MMM d, yyyy", Locale.getDefault()).format(Date(project.updatedAt)) }
    val words = remember(project.lyrics) { SyllableCounter.lyricWordCount(project.lyrics) }
    val firstLine = remember(project.lyrics) {
        SectionMap.lyricContent(project.lyrics).lineSequence().firstOrNull { it.isNotBlank() }?.trim().orEmpty()
    }
    val ringShown by animateFloatAsState(
        if (selecting) 1f else 0f,
        tween(if (animationsEnabled) DesignTokens.Motion.standardMillis else 0, easing = DesignTokens.Motion.standardEasing),
        label = "noteRing"
    )
    val fill = StickyNote.color(project)
    Box(
        modifier = modifier
            .fillMaxWidth()
            .graphicsLayer {
                shape = crumpleShape(project.id, crumple)
                clip = true
                shadowElevation = elevation.toPx()
            }
            .background(fill)
            .paperCreases(project.id, crumple * 0.92f)
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .heightIn(min = StickyNote.MinCardHeight)
                .padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 14.dp)
                .graphicsLayer { alpha = 1f - crumple * 0.92f }
        ) {
            Text(
                project.title.ifEmpty { "Untitled Song" },
                color = StickyNote.Ink, fontSize = 18.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(end = if (selecting) 20.dp else 8.dp)
            )
            if (firstLine.isNotEmpty()) {
                Text(
                    firstLine, color = StickyNote.Ink.copy(alpha = 0.72f), fontSize = 13.sp, lineHeight = 18.sp,
                    maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp)
                )
            }
            if (project.tags.isNotEmpty()) {
                Text(
                    project.tags.joinToString("  ") { "#$it" }, color = StickyNote.InkSecondary, fontSize = 11.sp, lineHeight = 15.sp,
                    fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp)
                )
            }
            Spacer(Modifier.weight(1f))
            Text(dateText, color = StickyNote.InkSecondary, fontSize = 11.5.sp, lineHeight = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(if (words == 1) "1 word" else "$words words", color = StickyNote.InkSecondary, fontSize = 11.5.sp, lineHeight = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        // The selection badge replaces the pin in the top corner.
        if (ringShown < 1f) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 10.dp, end = 14.dp)
                    .size(9.dp)
                    .graphicsLayer { alpha = 1f - ringShown }
                    .background(StickyNote.Ink, CircleShape)
            )
        }
        if (ringShown > 0f) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 9.dp, end = 10.dp)
                    .size(22.dp)
                    .graphicsLayer {
                        alpha = ringShown
                        val s = 0.6f + 0.4f * ringShown
                        scaleX = s
                        scaleY = s
                    }
                    .background(if (selected) StickyNote.Ink else Color.White.copy(alpha = 0.35f), CircleShape)
                    .border(2.dp, if (selected) StickyNote.Ink else StickyNote.Ink.copy(alpha = 0.55f), CircleShape)
                    .clearAndSetSemantics { },
                contentAlignment = Alignment.Center
            ) {
                if (selected) Icon(Icons.Default.Check, contentDescription = null, tint = Color(0xFFF6F2E8), modifier = Modifier.size(14.dp))
            }
        }
    }
}

/**
 * The bin a lifted note is dragged to: rises from below while a note is up, glows hot with its lid
 * tipped open while a note hovers within reach, and gulps when one lands ([gulps] counts landings).
 */
@Composable
internal fun TrashDropTarget(shown: Boolean, hovering: Boolean, gulps: Int, modifier: Modifier = Modifier) {
    val animationsEnabled = LocalAnimationsEnabled.current
    fun ms(value: Int) = if (animationsEnabled) value else 0
    val rise by animateFloatAsState(if (shown) 1f else 0f, tween(ms(260), easing = StickyNote.SettleEasing), label = "trashRise")
    val hot by animateFloatAsState(if (hovering) 1f else 0f, tween(ms(200), easing = StickyNote.SettleEasing), label = "trashHot")
    val fill by animateColorAsState(if (hovering) StickyNote.TrashHot else StickyNote.TrashIdle, tween(ms(160)), label = "trashFill")
    val ink by animateColorAsState(if (hovering) StickyNote.TrashHotIcon else StickyNote.TrashIdleIcon, tween(ms(160)), label = "trashInk")
    val gulp = remember { Animatable(1f) }
    LaunchedEffect(gulps) {
        if (gulps > 0 && animationsEnabled) {
            gulp.snapTo(StickyNote.TrashHoverScale)
            gulp.animateTo(1f, keyframes { durationMillis = 300; 0.92f at 135 using StickyNote.SettleEasing })
        }
    }
    val opacity by animateFloatAsState(if (shown) 1f else 0f, tween(ms(200), easing = DesignTokens.Motion.standardEasing), label = "trashOpacity")
    if (opacity <= 0f && !shown) return
    Box(
        modifier
            .size(StickyNote.TrashSizeDp.dp)
            .graphicsLayer {
                translationY = (1f - rise) * 130.dp.toPx()
                val s = (0.8f + 0.2f * rise) * (1f + (StickyNote.TrashHoverScale - 1f) * hot) * gulp.value
                scaleX = s
                scaleY = s
                alpha = opacity
                shadowElevation = 8.dp.toPx()
                shape = CircleShape
                clip = true
            }
            .background(fill)
            .border(1.dp, Color.White.copy(alpha = 0.08f), CircleShape)
            .clearAndSetSemantics { },
        contentAlignment = Alignment.Center
    ) {
        Icon(FeatherIcons.TrashBody, contentDescription = null, tint = ink, modifier = Modifier.size(30.dp))
        Icon(
            FeatherIcons.TrashLid, contentDescription = null, tint = ink,
            modifier = Modifier
                .size(30.dp)
                .graphicsLayer {
                    transformOrigin = TransformOrigin(5f / 24f, 8f / 24f)
                    rotationZ = StickyNote.LidOpenDeg * hot
                    translationX = -1.dp.toPx() * hot
                    translationY = -1.dp.toPx() * hot
                }
        )
    }
}
