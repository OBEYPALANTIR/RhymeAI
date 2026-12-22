package com.rhymeai.app.ui.components

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.motion.VoiceBeamOverlay
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.recordingAccentColor
import kotlin.math.abs

internal val VoiceSettle = CubicBezierEasing(.2f, .9f, .3f, 1.05f)
internal val VoiceCoral = Color(0xffff6b5e)
internal val VoiceCream = Color(0xfff6f2e8)
internal fun timerDelay(index: Int) = 160 + abs(index - 2) * 40
internal fun letterDelay(index: Int, recording: Boolean) = index * 15 + if (recording) 0 else 100

@Composable
private fun phase(on: Boolean, ms: Int, delay: Int = 0, easing: Easing = FastOutSlowInEasing): State<Float> =
    animateFloatAsState(
        if (on) 1f else 0f,
        if (LocalAnimationsEnabled.current) tween(ms, delay, easing) else snap(),
        label = "recording morph"
    )

@Composable
internal fun UnBlockRecordMorph(recording: Boolean, active: Boolean, service: VoiceMemoService) {
    val dark = LocalAppAppearance.current.isDark
    val ink = if (dark) VoiceCream else MaterialTheme.colorScheme.onSurface
    val swap by phase(recording, 160)
    val pen by phase(recording, if (recording) 200 else 260, if (recording) 0 else 80,
        if (recording) FastOutSlowInEasing else VoiceSettle)
    val penFade by phase(recording, if (recording) 90 else 160, if (recording) 0 else 80,
        if (recording) FastOutLinearInEasing else FastOutSlowInEasing)
    val line by phase(recording, if (recording) 140 else 220, if (recording) 0 else 220,
        if (recording) FastOutLinearInEasing else FastOutSlowInEasing)
    val lineFade by phase(recording, if (recording) 40 else 0, if (recording) 120 else 220, LinearEasing)
    val pencil = remember { PathParser().parsePathString(
        "m14.1 5.1 4.8 4.8L8.8 20H4v-4.8L14.1 5.1Zm1.4-1.4 1.8-1.8 4.8 4.8-1.8 1.8-4.8-4.8Z"
    ).toPath() }
    val scribble = remember { PathMeasure().apply {
        setPath(PathParser().parsePathString("M1 4c8-2 14 1 22-.5S38 1 46 3s11-1 15-1").toPath(), false)
    } }
    val edge = if (dark) Color(0xff2b2b28) else MaterialTheme.colorScheme.outlineVariant
    Box(Modifier.fillMaxSize().border(1.dp, edge, CircleShape), contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = swap }
            .background(Brush.verticalGradient(listOf(Color(0xff272727), Color(0xff1f1f1f))))) {
            VoiceBeamOverlay(active, { service.currentAmplitude().toDouble() }, true, 24.dp,
                reducedMotion = !LocalAnimationsEnabled.current, modifier = Modifier.fillMaxSize())
        }
        Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(15.dp).graphicsLayer {
                translationX = 40.dp.toPx() * pen
                scaleX = 1 - .7f * pen
                scaleY = scaleX
                alpha = 1 - penFade
            }) { scale(size.width / 24, pivot = Offset.Zero) { drawPath(pencil, ink) } }
            Spacer(Modifier.width(8.dp))
            Box(contentAlignment = Alignment.BottomCenter) {
                Row {
                    "UnBlock".forEachIndexed { i, c ->
                        val delay = letterDelay(i, recording)
                        val travel by phase(recording, if (recording) 160 else 260, delay,
                            if (recording) FastOutLinearInEasing else VoiceSettle)
                        val fade by phase(recording, if (recording) 140 else 160, delay,
                            if (recording) FastOutLinearInEasing else FastOutSlowInEasing)
                        Text(c.toString(), Modifier.graphicsLayer {
                            translationY = -7.dp.toPx() * travel
                            alpha = 1 - fade
                        }, color = ink, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
                    }
                }
                Canvas(Modifier.offset(y = 6.dp).size(62.dp, 6.dp)) {
                    val path = Path()
                    scribble.getSegment(0f, scribble.length * (1 - line), path, true)
                    scale(density, pivot = Offset.Zero) {
                        drawPath(path, ink, alpha = 1 - lineFade, style = Stroke(1.2f, cap = StrokeCap.Round))
                    }
                }
            }
        }
        val elapsed = service.recordingElapsedMs
        var last by remember { mutableLongStateOf(elapsed) }
        SideEffect { if (recording) last = elapsed }
        val time = VoiceMemoService.formatDuration(if (recording) elapsed else last)
        Row(Modifier.then(if (recording) Modifier.testTag("recordingTimer") else Modifier)
            .clearAndSetSemantics { if (recording) text = AnnotatedString(time) }) {
            time.padStart(5, '0').forEachIndexed { i, c ->
                val delay = if (recording) timerDelay(i) else 0
                val travel by phase(recording, if (recording) 260 else 160, delay,
                    if (recording) VoiceSettle else FastOutLinearInEasing)
                val fade by phase(recording, if (recording) 160 else 120, delay,
                    if (recording) FastOutSlowInEasing else FastOutLinearInEasing)
                Text(c.toString(), Modifier.graphicsLayer {
                    translationY = 8.dp.toPx() * (1 - travel)
                    alpha = fade
                }, color = Color(0xffc9c4bb), style = TextStyle(fontSize = 15.sp,
                    fontWeight = FontWeight.Medium, letterSpacing = .3.sp, fontFeatureSettings = "tnum"))
            }
        }
    }
}

@Composable
internal fun MicPauseMorph(recording: Boolean, busyElsewhere: Boolean) {
    val split by phase(recording, 260, if (recording) 80 else 0, VoiceSettle)
    val square by phase(recording, 260, if (recording) 80 else 0)
    val trim by phase(recording, 160, if (recording) 0 else 180,
        if (recording) FastOutLinearInEasing else FastOutSlowInEasing)
    val fade by phase(recording, if (recording) 120 else 160, if (recording) 40 else 180,
        if (recording) FastOutLinearInEasing else FastOutSlowInEasing)
    val color by phase(recording, 260)
    val border by phase(recording, 160)
    val dark = LocalAppAppearance.current.isDark
    val idle = if (dark) Color(0xff2b2b28) else Color.Transparent
    val fill = if (dark && recording) Color(0xff1a1a19) else idle
    val glyph = if (dark) VoiceCream else MaterialTheme.colorScheme.onSurface
    val accent = if (dark) VoiceCoral else recordingAccentColor(false)
    Box(Modifier.fillMaxSize().background(fill)
        .border(1.5.dp, lerp(idle, accent, border), CircleShape), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(20.dp).testTag(if (recording) "micPauseGlyph" else "micGlyph")) {
            val ink = if (busyElsewhere) accent else lerp(glyph, accent, color)
            scale(size.width / 24, pivot = Offset.Zero) {
                val stand = ink.copy(alpha = 1 - fade)
                drawArc(stand, 180f, -180f * (1 - trim), false, Offset(5.5f, 4.5f),
                    Size(13f, 13f), style = Stroke(2f, cap = StrokeCap.Round))
                drawLine(stand, Offset(12f, 17.5f), Offset(12f, 21f - 3.5f * trim), 2f, StrokeCap.Round)
                for (dx in listOf(-3f, 5f)) {
                    drawRoundRect(ink, Offset(9 + dx * split, 2.5f + 2.5f * split),
                        Size(6 - 2 * split, 11.5f + 2.5f * split), CornerRadius(3 - 1.8f * square))
                }
            }
        }
    }
}
