package com.rhymeai.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.rhymeai.app.R
import com.rhymeai.app.service.VoiceMemoService
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.floatingChromeShadow

/**
 * The song memo's recording pill outside the editor (start screen, One Liners): which song it
 * records into, the elapsed time and Stop, in the editor recording pill's style (high container,
 * 1dp outline, floating chrome shadow, recording colour for the dot and the stop glyph).
 * [elapsedMs] is read here only, so the screen around it does not recompose every second.
 */
@Composable
fun VoiceMemoRecordingBar(
    songTitle: String,
    elapsedMs: () -> Long,
    onStop: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(DesignTokens.Radius.pill)
    Row(
        modifier = modifier
            .testTag("voiceMemoRecordingBar")
            .widthIn(max = DesignTokens.Drawer.expandedWidth)
            .heightIn(min = DesignTokens.Touch.minTarget)
            .floatingChromeShadow(shape)
            .background(colorScheme.surfaceContainerHigh, shape)
            .border(1.dp, colorScheme.outlineVariant, shape)
            .padding(start = DesignTokens.Spacing.lg),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(8.dp).background(colorScheme.error, CircleShape))
        Spacer(Modifier.width(DesignTokens.Spacing.sm))
        Text(
            text = stringResource(R.string.voice_memo_recording_in, songTitle),
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.Medium,
            color = colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false)
        )
        Spacer(Modifier.width(DesignTokens.Spacing.sm))
        Text(
            text = VoiceMemoService.formatDuration(elapsedMs()),
            style = MaterialTheme.typography.labelLarge,
            color = colorScheme.onSurfaceVariant
        )
        IconButton(onClick = onStop, modifier = Modifier.testTag("voiceMemoRecordingBarStop")) {
            Icon(
                Icons.Default.Stop,
                contentDescription = stringResource(R.string.voice_memo_stop_recording_in, songTitle),
                tint = colorScheme.error
            )
        }
    }
}
