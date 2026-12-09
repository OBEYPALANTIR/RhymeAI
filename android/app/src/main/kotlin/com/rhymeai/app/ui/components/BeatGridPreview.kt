package com.rhymeai.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.statusErrorColor
import com.rhymeai.app.ui.theme.statusSuccessColor
import com.rhymeai.app.ui.theme.statusWarningColor
import com.rhymeai.app.util.BeatGrid

/**
 * Renders the beat-grid preview strip for every lyric line.
 *
 * Shows the lyric, beat segments, fit and timing for each line. Large text
 * gives the lyric its own line and keeps the bar and metrics underneath.
 */
@Composable
fun BeatGridPreview(
    lyrics: String,
    bpm: Int,
    modifier: Modifier = Modifier
) {
    val grid = remember(lyrics) {
        BeatGrid.compute(lyrics = lyrics, bpm = 60)
    }

    if (grid.lines.isEmpty()) return

    val stacked = LocalDensity.current.fontScale >= 1.5f
    val previewHeight = if (stacked) {
        (grid.lines.size.coerceAtMost(4) * 96).dp
    } else {
        (grid.lines.size.coerceAtMost(8) * 42).dp
    }
    LazyColumn(
        modifier = modifier
            .fillMaxWidth()
            .height(previewHeight),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        itemsIndexed(
            items = grid.lines,
            key = { index, line -> "$index-${line.text}" }
        ) { _, line ->
            BeatGridLineRow(line = line, bpm = bpm, stacked = stacked)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun BeatGridLineRow(line: BeatGrid.LineResult, bpm: Int, stacked: Boolean) {
    val colorScheme = MaterialTheme.colorScheme
    val isDark = LocalAppAppearance.current.isDark

    val barColor: Color = when (line.fit) {
        BeatGrid.Fit.FITS -> statusSuccessColor(isDark)
        BeatGrid.Fit.TIGHT -> statusWarningColor(isDark)
        BeatGrid.Fit.OVERFLOW -> statusErrorColor(isDark)
    }
    val fitLabel = line.fit.displayLabel()
    val secondsPerLine = line.beats * 60.0 / bpm.coerceIn(40, 220)
    val beatsLabel = "%.1f".format(line.beats)
    val secondsLabel = "%.1f".format(secondsPerLine)

    FlowRow(
        modifier = Modifier
            .fillMaxWidth()
            .clearAndSetSemantics {
                contentDescription = "${line.text}, ${line.syllableCount} syllables, $beatsLabel beats, $fitLabel, $secondsLabel seconds"
            },
        horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm),
        verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs),
        itemVerticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = line.text,
            fontSize = 12.sp,
            maxLines = if (stacked) Int.MAX_VALUE else 1,
            overflow = TextOverflow.Ellipsis,
            color = colorScheme.onSurface,
            modifier = if (stacked) Modifier.fillMaxWidth() else Modifier.weight(1f)
        )

        // Bar visualization: one filled segment per whole beat.
        BeatSegments(
            beats = line.beats,
            beatsPerBar = 4,    // spec default; grid always uses 4 for the visual
            color = barColor
        )

        Column(modifier = if (stacked) Modifier else Modifier.widthIn(min = 108.dp)) {
            Text(
                text = "$fitLabel · ${secondsLabel}s",
                fontSize = 12.sp,
                color = barColor
            )
            Text(
                text = "${line.syllableCount} syl · $beatsLabel beats",
                fontSize = 11.sp,
                color = barColor
            )
        }
    }
}

private fun BeatGrid.Fit.displayLabel(): String = when (this) {
    BeatGrid.Fit.FITS -> "Fits"
    BeatGrid.Fit.TIGHT -> "Tight"
    BeatGrid.Fit.OVERFLOW -> "Overflow"
}

/**
 * Renders small filled rectangles representing beats, grouped into bars.
 * Overflow beats past one bar are still drawn but in a muted shade to
 * keep the row width bounded.
 */
@Composable
private fun BeatSegments(
    beats: Double,
    beatsPerBar: Int,
    color: Color,
    modifier: Modifier = Modifier
) {
    val totalSegments = BeatGrid.visualSegmentCount(beats, beatsPerBar)
    val filledSegments = beats.toInt().coerceAtMost(totalSegments)

    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        repeat(totalSegments) { i ->
            val filled = i < filledSegments
            Box(
                modifier = Modifier
                    .size(width = 8.dp, height = 12.dp)
                    .background(
                        color = if (filled) color else color.copy(alpha = 0.15f),
                        shape = RoundedCornerShape(2.dp)
                    )
            )
            // Small gap between bars.
            if (i < totalSegments - 1 && (i + 1) % beatsPerBar == 0) {
                Box(Modifier.width(3.dp))
            }
        }
    }
}
