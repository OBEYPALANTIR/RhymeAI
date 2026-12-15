package com.rhymeai.app.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FiberManualRecord
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled

/**
 * A voice memo keeps recording when the writer leaves its editor for the start screen, the
 * songs drawer, templates or Settings; this bar keeps it in reach there with Open Song and
 * Stop (Apple `VoiceMemoRecordingBar`). The editor shows the take in its own controls.
 */
@Composable
fun VoiceMemoRecordingBar(
    visible: Boolean,
    songTitle: String,
    elapsedMs: Long,
    onOpenSong: () -> Unit,
    onStop: () -> Unit,
    modifier: Modifier = Modifier
) {
    val animationsEnabled = LocalAnimationsEnabled.current
    AnimatedVisibility(
        visible = visible,
        modifier = modifier,
        enter = if (animationsEnabled) {
            fadeIn(tween(DesignTokens.Motion.standardMillis)) + slideInVertically(tween(DesignTokens.Motion.standardMillis)) { it / 2 }
        } else fadeIn(tween(0)),
        exit = if (animationsEnabled) {
            fadeOut(tween(DesignTokens.Motion.dismissMillis)) + slideOutVertically(tween(DesignTokens.Motion.dismissMillis)) { it / 2 }
        } else fadeOut(tween(0))
    ) {
        val colorScheme = MaterialTheme.colorScheme
        Surface(
            modifier = Modifier
                .navigationBarsPadding()
                .padding(horizontal = DesignTokens.Spacing.md, vertical = DesignTokens.Spacing.sm)
                .widthIn(max = 584.dp)
                .fillMaxWidth()
                .testTag("memoRecordingBar"),
            shape = RoundedCornerShape(DesignTokens.Radius.lg),
            color = colorScheme.surfaceContainerHigh,
            contentColor = colorScheme.onSurface,
            tonalElevation = 3.dp,
            shadowElevation = 6.dp
        ) {
            Row(
                modifier = Modifier.padding(start = DesignTokens.Spacing.md, end = DesignTokens.Spacing.xs),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
            ) {
                Icon(Icons.Default.FiberManualRecord, contentDescription = null, tint = colorScheme.error)
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .semantics { liveRegion = LiveRegionMode.Polite }
                ) {
                    Text(
                        "Recording · ${VoiceMemoService.formatDuration(elapsedMs)}",
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        songTitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                TextButton(
                    onClick = onOpenSong,
                    modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget).testTag("memoRecordingBarOpenSong")
                ) { Text("Open Song") }
                TextButton(
                    onClick = onStop,
                    modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget).testTag("memoRecordingBarStop")
                ) { Text("Stop", color = colorScheme.error) }
            }
        }
    }
}
