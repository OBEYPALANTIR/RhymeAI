package com.rhymeai.app.ui.screens

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.FormatQuote
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Card
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.rhymeai.app.R
import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.ui.components.bottomSafeActionPadding
import com.rhymeai.app.ui.components.chromeEdge
import com.rhymeai.app.ui.motion.rememberPressScale
import com.rhymeai.app.ui.navigation.OneLinerAction
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.SurfaceLevel
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.raisedSurface

@Composable
fun WelcomeScreen(
    onNewSong: () -> Unit,
    onLoadSong: () -> Unit,
    onTemplates: () -> Unit,
    recentSongTitle: String? = null,
    onContinue: () -> Unit = {},
    onOneLiners: (OneLinerAction) -> Unit = {},
    /** Whether a song memo is recording; the last card then scrolls clear of [recordingBar]. */
    recording: Boolean = false,
    /** The pill sits on this hand's side, like the editor's floating chrome. */
    hand: DominantHand = DominantHand.RIGHT,
    /** The song memo's recording pill with Stop; it animates itself in and out. */
    recordingBar: @Composable () -> Unit = {}
) {
    val colorScheme = MaterialTheme.colorScheme

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .appWritingSurface()
            .statusBarsPadding()
            .bottomSafeActionPadding(extra = DesignTokens.Spacing.xl)
    ) {
        val isCompact = maxHeight < 600.dp
        val iconSize = if (isCompact) 56.dp else 80.dp
        val verticalSpacing = if (isCompact) DesignTokens.Rhythm.standard else DesignTokens.Rhythm.section
        val viewportHeight = maxHeight

        Box(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .widthIn(max = DesignTokens.Drawer.expandedWidth)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .heightIn(min = viewportHeight)
                .padding(horizontal = DesignTokens.Rhythm.standard, vertical = DesignTokens.Rhythm.related)
                // The recording pill floats at the bottom; the last card scrolls clear of it.
                .padding(bottom = if (recording) DesignTokens.Touch.minTarget + DesignTokens.Rhythm.standard else 0.dp),
            // Bias only the surplus space. A taller stack still starts at the top and scrolls.
            contentAlignment = BiasAlignment(0f, 2f * DesignTokens.Phi.complement - 1f)
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                // App icon
                Surface(
                    modifier = Modifier
                        .size(iconSize),
                    shape = RoundedCornerShape(iconSize * 0.22f),
                    color = colorScheme.primaryContainer,
                    tonalElevation = 4.dp,
                    shadowElevation = 6.dp,
                    border = BorderStroke(1.dp, colorScheme.primary.copy(alpha = 0.24f))
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(iconSize * 0.14f),
                        contentAlignment = Alignment.Center
                    ) {
                        Image(
                            painter = painterResource(R.mipmap.ic_launcher_foreground),
                            contentDescription = null,
                            modifier = Modifier.fillMaxSize(),
                            colorFilter = ColorFilter.tint(colorScheme.onPrimaryContainer)
                        )
                    }
                }

                Spacer(Modifier.height(verticalSpacing))

                // Title
                Text(
                    text = "Writers Block",
                    style = MaterialTheme.typography.headlineMedium,
                    color = colorScheme.primary,
                    textAlign = TextAlign.Center,
                )

                Spacer(Modifier.height(DesignTokens.Rhythm.related))

                Text(
                    "A space for your next song.",
                    color = colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(horizontal = DesignTokens.Spacing.sm)
                )

                Spacer(Modifier.height(verticalSpacing))

                // Cards
                Column(
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    if (recentSongTitle != null) {
                        WelcomeCard(Icons.Default.MusicNote, "Continue $recentSongTitle", "Return to your writing", onContinue, level = SurfaceLevel.Floating)
                    }
                    WelcomeCard(
                        icon = Icons.Default.Add,
                        title = "New Song",
                        subtitle = "Start with a blank canvas",
                        onClick = onNewSong
                    )
                    WelcomeCard(
                        icon = Icons.Default.FolderOpen,
                        title = "Load Song",
                        subtitle = "Continue where you left off",
                        onClick = onLoadSong
                    )
                    WelcomeCard(
                        icon = Icons.Default.GridView,
                        title = "Song Templates",
                        subtitle = "Start with a structured layout",
                        onClick = onTemplates
                    )
                    WelcomeCard(
                        icon = Icons.Default.FormatQuote,
                        title = "One Liners",
                        subtitle = "Catch a line before it goes",
                        onClick = { onOneLiners(OneLinerAction.OPEN) },
                        level = SurfaceLevel.Floating
                    ) {
                        WelcomeCardAction(Icons.Default.Mic, "Record", "Record a one liner") { onOneLiners(OneLinerAction.RECORD) }
                        WelcomeCardAction(Icons.Default.Keyboard, "Type", "Type a one liner") { onOneLiners(OneLinerAction.TYPE) }
                    }
                }
            }
        }
        Box(
            Modifier
                .align(chromeEdge(hand))
                .padding(horizontal = DesignTokens.Spacing.xl)
        ) {
            recordingBar()
        }
    }
}

@Composable
private fun WelcomeCard(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
    level: SurfaceLevel = SurfaceLevel.Raised,
    actions: (@Composable () -> Unit)? = null
) {
    val colorScheme = MaterialTheme.colorScheme
    val shape = RoundedCornerShape(DesignTokens.Radius.xxl)
    val interactionSource = remember { MutableInteractionSource() }
    val pressScale by rememberPressScale(interactionSource)

    Card(
        onClick = onClick,
        interactionSource = interactionSource,
        modifier = Modifier
            .fillMaxWidth()
            .graphicsLayer {
                scaleX = pressScale
                scaleY = pressScale
            }
            .raisedSurface(level, shape),
        shape = shape,
        colors = CardDefaults.cardColors(
            containerColor = Color.Transparent,
            contentColor = colorScheme.onSurface
        )
    ) {
        Column {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = DesignTokens.Rhythm.standard, vertical = DesignTokens.Rhythm.related),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    icon,
                    contentDescription = null,
                    tint = colorScheme.primary,
                    modifier = Modifier.size(28.dp)
                )
                Spacer(Modifier.width(DesignTokens.Rhythm.related))
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .testTag("welcomeCardText"),
                    verticalArrangement = Arrangement.spacedBy(DesignTokens.Spacing.xs)
                ) {
                    Text(
                        title,
                        fontWeight = FontWeight.Medium,
                        style = MaterialTheme.typography.titleMedium,
                        color = colorScheme.onSurface
                    )
                    Text(
                        subtitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = colorScheme.onSurfaceVariant
                    )
                }
            }
            if (actions != null) {
                // Lines up under the title, past the icon.
                FlowRow(
                    modifier = Modifier.padding(
                        start = DesignTokens.Rhythm.standard + 28.dp + DesignTokens.Rhythm.related,
                        end = DesignTokens.Rhythm.standard,
                        bottom = DesignTokens.Rhythm.tight
                    ),
                    horizontalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.tight)
                ) { actions() }
            }
        }
    }
}

@Composable
private fun WelcomeCardAction(icon: ImageVector, label: String, description: String, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = description }) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(DesignTokens.Spacing.sm))
        Text(label)
    }
}
