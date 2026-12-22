package com.rhymeai.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.util.SyllableCounter
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.rhymeMatchColor

internal fun suggestionTierLabel(tier: Int): String? = when (tier) {
    3 -> "Slant"
    2 -> "Perfect"
    1 -> "Near"
    else -> null
}

internal fun suggestionRhymeBadgeLabel(rhymeTier: Int, isHook: Boolean): String? =
    if (isHook) "Hook" else suggestionTierLabel(rhymeTier)

internal fun suggestionRhymeBadgeDescription(rhymeTier: Int, isHook: Boolean): String? {
    val tierLabel = suggestionTierLabel(rhymeTier)
    return when {
        isHook && tierLabel != null -> "Hook, $tierLabel rhyme"
        isHook -> "Hook rhyme"
        tierLabel != null -> "$tierLabel rhyme"
        else -> null
    }
}

internal fun suggestionSyllableLabel(count: Int) = "$count syl"

internal fun suggestionSyllableDescription(count: Int) =
    if (count == 1) "1 syllable" else "$count syllables"

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SuggestionCard(
    suggestion: String,
    highlightRhyme: Boolean,
    showProsody: Boolean,
    onUse: () -> Unit,
    modifier: Modifier = Modifier,
    /** 2 = perfect/multi, 1 = near, 0 = unverified. Drives the tier pill badge. */
    rhymeTier: Int = 0,
    /** True when this line repeats a first-chorus end-word; badge reads "Hook". */
    isHook: Boolean = false,
    onKeep: (() -> Unit)? = null,
    isKept: Boolean = false
) {
    val colorScheme = MaterialTheme.colorScheme
    val stacked = LocalDensity.current.fontScale >= 1.5f
    val syllableCount = SyllableCounter.countText(suggestion)
    val tierLabel = suggestionTierLabel(rhymeTier)

    OutlinedCard(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = DesignTokens.Touch.minTarget),
        shape = RoundedCornerShape(DesignTokens.Radius.lg),
        colors = CardDefaults.outlinedCardColors(
            containerColor = colorScheme.surfaceContainer,
            contentColor = colorScheme.onSurface
        ),
        border = BorderStroke(1.dp, colorScheme.outlineVariant)
    ) {
        FlowRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(DesignTokens.Rhythm.standard)
                .semantics(mergeDescendants = true) {},
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
        ) {
            Column(
                modifier = if (stacked) Modifier.fillMaxWidth() else Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
            ) {
                val annotated = if (highlightRhyme) {
                    rhymeMatchAnnotated(suggestion, rhymeMatchColor(LocalAppAppearance.current.isDark))
                } else {
                    AnnotatedString(suggestion)
                }
                Text(text = annotated, fontFamily = FontFamily.Serif, fontSize = 14.sp, lineHeight = 20.sp)
                if (showProsody) ProsodyPreview(text = suggestion)
            }
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight),
                verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
            ) {
                suggestionRhymeBadgeLabel(rhymeTier, isHook)?.let { badgeLabel ->
                    Surface(
                        shape = RoundedCornerShape(DesignTokens.Radius.xs),
                        color = colorScheme.surfaceContainerHigh,
                        contentColor = colorScheme.onSurfaceVariant
                    ) {
                        Text(
                            text = badgeLabel,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier
                                .padding(horizontal = DesignTokens.Rhythm.tight, vertical = DesignTokens.Spacing.xs)
                                .clearAndSetSemantics {
                                    text = AnnotatedString(suggestionRhymeBadgeDescription(rhymeTier, isHook) ?: badgeLabel)
                                }
                        )
                    }
                }
                Surface(
                    shape = RoundedCornerShape(DesignTokens.Radius.xs),
                    color = colorScheme.surfaceContainerHigh,
                    contentColor = colorScheme.onSurfaceVariant
                ) {
                    Text(
                        text = suggestionSyllableLabel(syllableCount),
                        fontFamily = FontFamily.Monospace,
                        fontSize = 12.sp,
                        modifier = Modifier.padding(horizontal = DesignTokens.Rhythm.tight, vertical = DesignTokens.Spacing.xs)
                            .clearAndSetSemantics { text = AnnotatedString(suggestionSyllableDescription(syllableCount)) }
                    )
                }
            }
        }
        FlowRow(
            modifier = Modifier.fillMaxWidth().padding(start = DesignTokens.Rhythm.related, end = DesignTokens.Rhythm.related, bottom = DesignTokens.Rhythm.tight),
            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
        ) {
            Button(
                onClick = onUse,
                modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget),
                colors = ButtonDefaults.buttonColors(
                    containerColor = colorScheme.tertiary,
                    contentColor = colorScheme.onTertiary
                )
            ) {
                Text("Use line")
            }
            onKeep?.let { keep ->
                TextButton(onClick = keep, enabled = !isKept, modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget)) {
                    Text(if (isKept) "Kept" else "Keep for later")
                }
            }
        }
    }
}
