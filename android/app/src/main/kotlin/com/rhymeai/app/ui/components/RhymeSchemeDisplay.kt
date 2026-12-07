package com.rhymeai.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.RhymeContext
import com.rhymeai.app.util.SectionMap

internal data class RhymeSchemeRow(
    val line: String,
    val letter: String?,
    val isCurrent: Boolean
)

internal fun rhymeSchemeRows(context: RhymeContext, scheme: String): List<RhymeSchemeRow> {
    val letters = scheme.toList()
    val currentIndex = context.currentLineIndex
    if (letters.isEmpty() || currentIndex !in context.stanzaLines.indices) return emptyList()
    var lyricIndex = 0
    val allRows = context.stanzaLines.mapIndexed { rowIndex, line ->
        val isCurrent = rowIndex == currentIndex
        val letter = when {
            // A section header starts a new stanza, so the scheme restarts under it.
            SectionMap.headerTitle(line) != null -> null.also { lyricIndex = 0 }
            line.isBlank() -> context.currentLetter.takeIf { isCurrent }
            else -> letters[lyricIndex++ % letters.size].toString()
        }
        RhymeSchemeRow(line, letter, isCurrent)
    }

    val headerIndex = (currentIndex downTo 0).firstOrNull { SectionMap.headerTitle(allRows[it].line) != null } ?: -1
    if (headerIndex == currentIndex) return listOf(allRows[currentIndex])
    val sectionEnd = (currentIndex + 1 until allRows.size).firstOrNull { SectionMap.headerTitle(allRows[it].line) != null }
        ?: allRows.size
    val slots = (headerIndex + 1 until sectionEnd).filter { allRows[it].letter != null }
    val currentSlot = slots.indexOf(currentIndex)
    if (currentSlot < 0) return emptyList()

    // A letter used only once per cycle can put the Target Line just outside the window.
    val anchorSlot = (currentSlot - 1 downTo 0).firstOrNull { allRows[slots[it]].letter == allRows[currentIndex].letter }
    val start = minOf(maxOf(0, currentSlot - letters.lastIndex), anchorSlot ?: currentSlot)
    val trailingBudget = maxOf(0, letters.size - (currentSlot - start + 1))
    val end = minOf(slots.lastIndex, currentSlot + trailingBudget)
    return buildList {
        if (start == 0 && headerIndex >= 0) add(allRows[headerIndex])
        for (slot in start..end) add(allRows[slots[slot]])
    }
}

@Composable
fun RhymeSchemeDisplay(
    rhymeContext: RhymeContext,
    activeScheme: String,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val rows = rhymeSchemeRows(rhymeContext, activeScheme)
    if (rows.isEmpty()) return
    val density = LocalDensity.current
    val wrapsLines = density.fontScale >= 1.3f
    // Scales with fontScale so a bold monospace letter is not clipped at large text sizes.
    val letterColumnWidth = maxOf(16.dp, with(density) { 16.sp.toDp() })

    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(12.dp),
        color = colorScheme.surfaceContainer,
        contentColor = colorScheme.onSurface,
        border = BorderStroke(1.dp, colorScheme.outlineVariant)
    ) {
        Column(modifier = Modifier.padding(12.dp)) {
            rows.forEach { row ->
                val isCurrent = row.isCurrent
                val alpha = if (isCurrent) 1f else 0.65f

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 1.dp)
                ) {
                    if (row.letter != null) {
                        Text(
                            text = row.letter,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            fontSize = 12.sp,
                            color = if (isCurrent) colorScheme.primary else colorScheme.onSurfaceVariant,
                            modifier = Modifier.width(letterColumnWidth)
                        )
                    } else {
                        Spacer(Modifier.width(letterColumnWidth))
                    }
                    Spacer(Modifier.width(12.dp))
                    if (row.line.isNotBlank()) {
                        Text(
                            text = row.line,
                            fontSize = 12.sp,
                            fontFamily = FontFamily.Monospace,
                            color = colorScheme.onSurface.copy(alpha = alpha),
                            maxLines = if (wrapsLines) Int.MAX_VALUE else 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    } else if (isCurrent) {
                        Text(
                            text = "Next line goes here",
                            fontSize = 12.sp,
                            fontFamily = FontFamily.Monospace,
                            fontStyle = FontStyle.Italic,
                            color = colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }
    }
}
