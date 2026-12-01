package com.rhymeai.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.snap
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.rhymeai.app.R
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.TabularDigits
import com.rhymeai.app.ui.theme.floatingChromeShadow
import com.rhymeai.app.ui.theme.recordingAccentColor

/**
 * The song memo's recording pill outside the editor (start screen, One Liners): which song it
 * records into, the elapsed time and Stop, in the editor recording pill's style (high container,
 * 1dp outline, floating chrome shadow, recording accent for the dot and the stop glyph).
 * Stop sits on the writer's [hand] side whatever the text direction, like the editor chrome.
 * The pill animates in while [songTitle] is set and out when it clears; [modifier] (its
 * margins) applies to the pill, so a hidden bar takes no room.
 * [elapsedMs] is read here only, so the screen around it does not recompose every second.
 */
@Composable
fun VoiceMemoRecordingBar(
    songTitle: String?,
    hand: DominantHand,
    elapsedMs: () -> Long,
    onStop: () -> Unit,
    modifier: Modifier = Modifier
) {
    // The last title stays on screen while the pill animates out.
    var lastTitle by remember { mutableStateOf(songTitle) }
    SideEffect { if (songTitle != null) lastTitle = songTitle }
    val shownTitle = songTitle ?: lastTitle
    val animationsEnabled = LocalAnimationsEnabled.current
    AnimatedVisibility(
        visible = songTitle != null,
        enter = if (animationsEnabled) {
            fadeIn(DesignTokens.Motion.expressiveSpring()) +
                expandVertically(DesignTokens.Motion.expressiveSpring(IntSize.VisibilityThreshold), expandFrom = Alignment.Bottom)
        } else {
            fadeIn(snap()) + expandVertically(snap(), expandFrom = Alignment.Bottom)
        },
        exit = if (animationsEnabled) {
            fadeOut(DesignTokens.Motion.standardSpring()) +
                shrinkVertically(DesignTokens.Motion.standardSpring(IntSize.VisibilityThreshold), shrinkTowards = Alignment.Bottom)
        } else {
            fadeOut(snap()) + shrinkVertically(snap(), shrinkTowards = Alignment.Bottom)
        }
    ) {
        shownTitle?.let { title -> RecordingBarPill(title, hand, elapsedMs, onStop, modifier) }
    }
}

@Composable
private fun RecordingBarPill(
    songTitle: String,
    hand: DominantHand,
    elapsedMs: () -> Long,
    onStop: () -> Unit,
    modifier: Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val accent = recordingAccentColor(LocalAppAppearance.current.isDark)
    val shape = RoundedCornerShape(DesignTokens.Radius.pill)
    val stopLeft = hand == DominantHand.LEFT
    val recordingLabel = stringResource(R.string.voice_memo_recording_in, songTitle)

    // Dot, title and time are one node; the ticking time stays out of it so the polite
    // live region announces the song, not every second.
    val status: @Composable RowScope.() -> Unit = {
        Row(
            modifier = Modifier
                .weight(1f, fill = false)
                // The visible label is the node's text; the polite live region
                // announces it, and the ticking time is left out below.
                .semantics(mergeDescendants = true) {
                    liveRegion = LiveRegionMode.Polite
                },
            horizontalArrangement = Arrangement.Absolute.spacedBy(DesignTokens.Spacing.sm),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(Modifier.size(8.dp).background(accent, CircleShape))
            Text(
                text = recordingLabel,
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.Medium,
                color = colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            Text(
                text = VoiceMemoService.formatDuration(elapsedMs()),
                style = MaterialTheme.typography.labelLarge.merge(TabularDigits),
                color = colorScheme.onSurfaceVariant,
                modifier = Modifier.clearAndSetSemantics { }
            )
        }
    }
    val stop: @Composable () -> Unit = {
        IconButton(onClick = onStop, modifier = Modifier.testTag("voiceMemoRecordingBarStop")) {
            Icon(
                Icons.Default.Stop,
                contentDescription = stringResource(R.string.voice_memo_stop_recording_in, songTitle),
                tint = accent
            )
        }
    }

    // Absolute order and padding: Stop stays on the writer's hand side in RTL too.
    Row(
        modifier = modifier
            .testTag("voiceMemoRecordingBar")
            .widthIn(max = DesignTokens.Drawer.expandedWidth)
            .heightIn(min = DesignTokens.Touch.minTarget)
            .floatingChromeShadow(shape)
            .background(colorScheme.surfaceContainerHigh, shape)
            .border(1.dp, colorScheme.outlineVariant, shape)
            .absolutePadding(
                left = if (stopLeft) 0.dp else DesignTokens.Spacing.lg,
                right = if (stopLeft) DesignTokens.Spacing.lg else 0.dp
            ),
        horizontalArrangement = Arrangement.Absolute.spacedBy(DesignTokens.Spacing.sm),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (stopLeft) { stop(); status() } else { status(); stop() }
    }
}
