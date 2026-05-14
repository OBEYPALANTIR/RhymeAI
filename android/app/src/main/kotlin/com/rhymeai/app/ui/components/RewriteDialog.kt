package com.rhymeai.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.ui.theme.DesignTokens

@Composable
fun RewriteDialog(
    action: RewriteAction,
    original: String,
    preview: String?,
    loading: Boolean,
    error: String?,
    onApply: () -> Unit,
    onDismiss: () -> Unit
) {
    val colorScheme = MaterialTheme.colorScheme

    Dialog(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(colorScheme.surfaceContainerLow, RoundedCornerShape(DesignTokens.Radius.xxl))
                .border(1.dp, colorScheme.outlineVariant, RoundedCornerShape(DesignTokens.Radius.xxl))
                .padding(DesignTokens.Spacing.lg)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
                ) {
                    Icon(
                        Icons.Default.AutoAwesome,
                        contentDescription = null,
                        tint = colorScheme.primary,
                        modifier = Modifier.size(DesignTokens.Spacing.lg)
                    )
                    Text(
                        text = action.label,
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Medium,
                        color = colorScheme.onSurface
                    )
                }
                IconButton(onClick = onDismiss) {
                    Icon(
                        Icons.Default.Close,
                        contentDescription = "Close",
                        tint = colorScheme.onSurfaceVariant
                    )
                }
            }

            Spacer(Modifier.height(DesignTokens.Spacing.md))

            Text(
                "Original",
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = colorScheme.onSurfaceVariant
            )
            Spacer(Modifier.height(DesignTokens.Spacing.xs))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(colorScheme.surfaceContainer, RoundedCornerShape(DesignTokens.Radius.sm))
                    .padding(DesignTokens.Spacing.md)
            ) {
                Text(
                    original,
                    fontSize = 14.sp,
                    color = colorScheme.onSurface.copy(alpha = 0.8f),
                    lineHeight = 20.sp
                )
            }

            Spacer(Modifier.height(DesignTokens.Spacing.base))

            Text(
                "Rewrite",
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = colorScheme.primary
            )
            Spacer(Modifier.height(DesignTokens.Spacing.xs))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 80.dp)
                    .background(colorScheme.primary.copy(alpha = 0.08f), RoundedCornerShape(DesignTokens.Radius.sm))
                    .border(1.dp, colorScheme.primary.copy(alpha = 0.3f), RoundedCornerShape(DesignTokens.Radius.sm))
                    .padding(DesignTokens.Spacing.md),
                contentAlignment = Alignment.CenterStart
            ) {
                when {
                    loading -> {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
                        ) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(DesignTokens.Spacing.base),
                                color = colorScheme.primary,
                                strokeWidth = DesignTokens.Spacing.xxs
                            )
                            Text(
                                "Thinking...",
                                fontSize = 13.sp,
                                color = colorScheme.onSurfaceVariant
                            )
                        }
                    }
                    error != null -> {
                        Text(
                            error,
                            fontSize = 13.sp,
                            color = colorScheme.error
                        )
                    }
                    preview != null -> {
                        Column(modifier = Modifier
                            .verticalScroll(rememberScrollState())
                            .heightIn(max = 240.dp)
                        ) {
                            Text(
                                preview,
                                fontSize = 14.sp,
                                color = colorScheme.onSurface,
                                lineHeight = 20.sp
                            )
                        }
                    }
                }
            }

            Spacer(Modifier.height(DesignTokens.Spacing.lg))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.sm)
            ) {
                OutlinedButton(
                    onClick = onDismiss,
                    modifier = Modifier
                        .weight(1f)
                        .height(DesignTokens.Touch.minTarget),
                    shape = RoundedCornerShape(DesignTokens.Radius.lg)
                ) {
                    Text("Cancel", fontWeight = FontWeight.Medium)
                }
                Button(
                    onClick = onApply,
                    enabled = preview != null && !loading,
                    modifier = Modifier
                        .weight(1f)
                        .height(DesignTokens.Touch.minTarget),
                    shape = RoundedCornerShape(DesignTokens.Radius.lg),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = colorScheme.primary,
                        contentColor = colorScheme.onPrimary,
                        disabledContainerColor = colorScheme.surfaceContainer,
                        disabledContentColor = colorScheme.onSurfaceVariant.copy(alpha = 0.5f)
                    )
                ) {
                    Text("Apply", fontWeight = FontWeight.Medium)
                }
            }
        }
    }
}
