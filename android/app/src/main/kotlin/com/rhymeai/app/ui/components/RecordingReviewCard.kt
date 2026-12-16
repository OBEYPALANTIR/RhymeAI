package com.rhymeai.app.ui.components

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.key.*
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import com.rhymeai.app.service.RecordingReviewSnapshot
import com.rhymeai.app.service.ReviewNotice
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.service.VoiceMemoService.Companion.formatDuration
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private const val TrashPath = "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"
private const val CheckPath = "M20 6 9 17l-5-5"
private const val RenamePath = "M4 20h4L19 9l-4-4L4 16v4Zm9.5-13.5 4 4"
private const val PlayPath = "M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5A1 1 0 0 0 7 4.5Z"

@Composable
private fun Glyph(pathData: String, tint: Color, size: Int = 18) {
    val path = remember(pathData) { PathParser().parsePathString(pathData).toPath() }
    Canvas(Modifier.size(size.dp)) {
        scale(this.size.width / 24, pivot = Offset.Zero) {
            drawPath(path, tint, style = if (pathData == PlayPath) Fill else
                Stroke(if (pathData == CheckPath) 2.2f else 2f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

@Composable
internal fun BoxScope.RecordingReviewCard(service: VoiceMemoService, left: Boolean) {
    val review = service.review
    val take = review.take
    val notice = review.notice
    val motion = LocalAnimationsEnabled.current
    val dark = LocalAppAppearance.current.isDark
    val scheme = MaterialTheme.colorScheme
    val ink = if (dark) VoiceCream else scheme.onSurface
    val raised = if (dark) Color(0xff2b2b28) else scheme.surfaceContainerHigh
    val danger = if (dark) Color(0xffff8a80) else scheme.error
    val busy = review.busy
    val error = review.error
    val visible = remember { MutableTransitionState(false) }
    visible.targetState = take != null
    // Retain the content through the exit transition, with actions disabled.
    var last by remember { mutableStateOf(take) }
    SideEffect { last = take ?: last.takeUnless { visible.isIdle } }
    val shown = take ?: last
    if (shown != null && (take != null || !visible.isIdle)) {
        val memo = shown.memo
        var name by rememberSaveable(memo.file.path) { mutableStateOf(shown.name) }
        fun finish(delete: Boolean) {
            if (take != null) service.finishReview(name, delete)
        }
        fun dismiss() {
            if (busy) return
            if (error != null) review.dismissAfterFailure() else finish(false)
        }
        Dialog(onDismissRequest = ::dismiss, properties = DialogProperties(
            usePlatformDefaultWidth = false, decorFitsSystemWindows = false
        )) {
            EdgeToEdgeDialogEffect()
            val window = (LocalView.current.parent as? DialogWindowProvider)?.window
            SideEffect { window?.setDimAmount(0f) }
            val transition = rememberTransition(visible, label = "recording review")
            val dim by transition.animateFloat({
                tween(if (!motion) 0 else if (targetState) 260 else 160)
            }, label = "scrim") { if (it) .5f else 0f }
            val travel by transition.animateFloat({
                if (!motion) snap() else if (targetState) tween(420, easing = VoiceSettle)
                else tween(160, easing = FastOutLinearInEasing)
            }, label = "grow") { if (it) 1f else 0f }
            val opacity by transition.animateFloat({
                if (!motion) snap() else if (targetState) tween(200) else tween(160, easing = FastOutLinearInEasing)
            }, label = "card") { if (it) 1f else 0f }
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                Box(Modifier.matchParentSize().background(Color(0xff0a0a09).copy(alpha = dim))
                    .clickable(interactionSource = null, indication = null, enabled = !busy,
                        onClickLabel = if (error == null) "Save recording" else "Close review",
                        onClick = ::dismiss))
                val shape = RoundedCornerShape(28.dp)
                val gradient = if (dark) listOf(Color(0xff262625), Color(0xff1c1c1b))
                    else listOf(scheme.surfaceContainerHigh, scheme.surface)
                val compact = WindowInsets.ime.getBottom(LocalDensity.current) > 0
                Column(Modifier.safeDrawingPadding().padding(horizontal = 12.dp)
                    .padding(bottom = if (compact) 8.dp else 86.dp).widthIn(max = 584.dp).fillMaxWidth()
                    .graphicsLayer {
                        alpha = opacity
                        transformOrigin = TransformOrigin(if (left) .2f else .8f, 1f)
                        scaleX = .86f + .14f * travel
                        scaleY = scaleX
                        translationY = 24.dp.toPx() * (1 - travel)
                    }
                    .shadow(18.dp, shape).background(Brush.verticalGradient(gradient))
                    .border(1.dp, ink.copy(alpha = .05f), shape)
                    .semantics { paneTitle = "Review recording" }
                    .pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false) } }
                    .verticalScroll(rememberScrollState()).padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    ReviewHeader(shown, name, { name = it }, service, ink, raised)
                    ReviewWaveform(shown, service, ink)
                    error?.let {
                        Text(it, color = danger)
                        // Stop has already published the file. A failed metadata write must
                        // never trap the writer in this modal.
                        TextButton(onClick = review::dismissAfterFailure) { Text("Close review") }
                    }
                    val playing = service.playingFile == memo.file
                    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
                        itemVerticalAlignment = Alignment.CenterVertically) {
                        OutlinedButton(enabled = !busy && take != null, onClick = { finish(true) },
                            border = BorderStroke(1.dp, if (dark) Color(0xff3a3a37) else scheme.outline),
                            modifier = Modifier.heightIn(min = 44.dp),
                            contentPadding = PaddingValues(start = 12.dp, end = 16.dp)) {
                            Glyph(TrashPath, danger, 16)
                            Spacer(Modifier.width(7.dp))
                            Text("Delete", color = danger, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        }
                        FilledIconButton(enabled = !busy && take != null, onClick = {
                            if (playing) service.pausePlayback() else service.play(memo)
                        }, modifier = Modifier.size(56.dp).semantics {
                            contentDescription = if (playing) "Pause playback" else "Play recording"
                        }, colors = IconButtonDefaults.filledIconButtonColors(containerColor = ink)) {
                            val tint = if (dark) Color(0xff141413) else scheme.surface
                            Crossfade(playing, animationSpec = tween(if (motion) 120 else 0)) { pause ->
                                if (pause) Canvas(Modifier.size(20.dp)) {
                                    scale(size.width / 24, pivot = Offset.Zero) {
                                        for (x in listOf(6f, 13.8f)) drawRoundRect(tint, Offset(x, 4.5f),
                                            Size(4.2f, 15f), CornerRadius(1.2f))
                                    }
                                } else Glyph(PlayPath, tint, 22)
                            }
                        }
                        Button(enabled = !busy && take != null, onClick = { finish(false) },
                            colors = ButtonDefaults.buttonColors(containerColor = ink, contentColor = scheme.surface),
                            modifier = Modifier.heightIn(min = 44.dp),
                            contentPadding = PaddingValues(horizontal = 24.dp)) {
                            Text("Save", fontSize = 15.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
        }
    }

    val toastOffset = with(LocalDensity.current) { if (motion) 8.dp.roundToPx() else 0 }
    AnimatedContent(notice, modifier = Modifier.align(Alignment.BottomCenter)
        .padding(horizontal = 24.dp).padding(bottom = keyboardAwareBottomPadding(88.dp)),
        transitionSpec = {
            (fadeIn(tween(if (motion) 160 else 0)) + slideInVertically(tween(260, easing = VoiceSettle)) {
                toastOffset
            }) togetherWith fadeOut(tween(if (motion) 160 else 0)) using null
        }, label = "recording confirmation") { message: ReviewNotice? ->
        if (message != null) Row(Modifier.widthIn(max = 560.dp).fillMaxWidth()
            .shadow(8.dp, CircleShape).background(raised).padding(horizontal = 18.dp)
            .heightIn(min = 48.dp).semantics { liveRegion = LiveRegionMode.Polite },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (message.trash != null) Glyph(TrashPath, danger) else Glyph(CheckPath, scheme.tertiary)
            Text(error ?: message.message, Modifier.weight(1f), color = ink, fontSize = 14.sp,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (message.trash != null) TextButton(enabled = !busy && notice === message, onClick = {
                service.undoReviewDelete(message)
            }) { Text("Undo", color = ink, fontWeight = FontWeight.Bold) }
        }
    }
}

@Composable
private fun ReviewHeader(
    take: RecordingReviewSnapshot, name: String, rename: (String) -> Unit,
    service: VoiceMemoService, ink: Color, raised: Color
) {
    val secondary = if (LocalAppAppearance.current.isDark) Color(0xffc4beb3) else MaterialTheme.colorScheme.onSurfaceVariant
    var editing by remember { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    val time = remember(take) {
        DateTimeFormatter.ofPattern("h:mm a", Locale.US).withZone(ZoneId.systemDefault())
            .format(Instant.ofEpochMilli(take.memo.recordedAt))
    }
    Row {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (editing) {
                var focused by remember { mutableStateOf(false) }
                LaunchedEffect(Unit) { focus.requestFocus() }
                BasicTextField(name, rename, Modifier.fillMaxWidth().focusRequester(focus)
                    .onFocusChanged {
                        if (focused && !it.isFocused) editing = false
                        focused = it.isFocused
                    }
                    .semantics { contentDescription = "Recording name" }
                    .onPreviewKeyEvent {
                        if (it.key == Key.Escape) { editing = false; true } else false
                    }.border(1.dp, MaterialTheme.colorScheme.outline, RoundedCornerShape(10.dp))
                    .padding(horizontal = 10.dp, vertical = 5.dp),
                    singleLine = true, textStyle = TextStyle(color = ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
                    cursorBrush = SolidColor(ink), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { editing = false }))
            } else Text(name.ifBlank { take.name }, fontSize = 17.sp, lineHeight = 30.sp,
                color = ink, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("Recorded $time · in ${take.song}", color = secondary, fontSize = 13.sp, lineHeight = 18.sp)
        }
        IconButton(onClick = {
            if (service.playingFile == take.memo.file) service.pausePlayback()
            editing = !editing
        }, modifier = Modifier.semantics { contentDescription = if (editing) "Done renaming" else "Rename recording" }) {
            Glyph(if (editing) CheckPath else RenamePath, secondary, if (editing) 18 else 17)
        }
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (label in listOf("${formatDuration(take.memo.durationMs)} long", "Peak ${take.peakDb} dB")) {
            Text(label, Modifier.background(raised, CircleShape).padding(horizontal = 10.dp),
                fontSize = 12.sp, lineHeight = 24.sp, color = secondary)
        }
    }
}

@Composable
private fun ReviewWaveform(take: RecordingReviewSnapshot, service: VoiceMemoService, ink: Color) {
    val duration = take.memo.durationMs.coerceAtLeast(1)
    val position = if (service.playingFile == take.memo.file || service.pausedFile == take.memo.file)
        service.playbackPositionMs.coerceIn(0, duration) else 0L
    val dark = LocalAppAppearance.current.isDark
    val unplayed = if (dark) Color(0xff48483f) else MaterialTheme.colorScheme.outlineVariant
    val played = if (dark) VoiceCoral else MaterialTheme.colorScheme.error
    val elapsed = formatDuration(position)
    val total = formatDuration(duration)
    val fraction = position.toFloat() / duration
    fun scrub(value: Float) = service.seek(take.memo, (value.coerceIn(0f, 1f) * duration).toLong())
    Column {
        Canvas(Modifier.fillMaxWidth().height(48.dp).semantics {
            contentDescription = "Playback position"
            stateDescription = "$elapsed of $total"
            progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
            setProgress { scrub(it); true }
        }.pointerInput(take) {
            awaitEachGesture {
                val down = awaitFirstDown()
                down.consume()
                scrub(down.position.x / size.width)
                do {
                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                    change.consume()
                    scrub(change.position.x / size.width)
                } while (change.pressed)
            }
        }.padding(vertical = 4.dp)) {
            val unit = size.width / 330
            fun bars(color: Color) {
                take.bars.forEachIndexed { i, value ->
                    val h = maxOf(3f, value * 36) * density
                    drawRect(color, Offset((2 + i * 326f / take.bars.size) * unit, center.y - h / 2), Size(3.6f * unit, h))
                }
            }
            bars(unplayed)
            val x = fraction * size.width
            clipRect(right = x) { bars(played) }
            drawRoundRect(ink, Offset(x.coerceAtMost(size.width - 2.dp.toPx()), 0f),
                Size(2.dp.toPx(), size.height), CornerRadius(1.dp.toPx()))
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(elapsed, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 12.sp)
            Text(total, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 12.sp)
        }
    }
}
