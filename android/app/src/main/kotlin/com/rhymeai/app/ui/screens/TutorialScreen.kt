package com.rhymeai.app.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Backup
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.data.model.NoteSwatch
import com.rhymeai.app.data.model.TutorialPage
import com.rhymeai.app.ui.components.FeatherIcons
import com.rhymeai.app.ui.components.StickyNote
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled
import com.rhymeai.app.ui.theme.LocalAppAppearance
import com.rhymeai.app.ui.theme.appWritingSurface
import com.rhymeai.app.ui.theme.outlineStrongColorFor

/**
 * The first-run tutorial: five short pages, the same on Android, iPhone, iPad and Mac.
 * [offersRestore] is false when replayed from Settings, where the writer is no newcomer.
 */
@Composable
fun TutorialScreen(
    offersRestore: Boolean,
    onDone: () -> Unit,
    onUsedBefore: () -> Unit,
    modifier: Modifier = Modifier,
    bottomSpace: Dp = 0.dp
) {
    var page by rememberSaveable { mutableStateOf(TutorialPage.WELCOME) }
    BackHandler { page.previous?.let { page = it } ?: onDone() }

    // A hardware keyboard starts here and cannot tab out to the library beneath.
    val focus = remember { FocusRequester() }
    var hasFocus by remember { mutableStateOf(false) }
    LaunchedEffect(page) { if (!hasFocus) focus.requestFocus() }

    Surface(
        modifier = modifier
            .fillMaxSize()
            .appWritingSurface()
            // Nothing beneath takes a tap that misses a control.
            .pointerInput(Unit) { detectTapGestures {} }
            .focusRequester(focus)
            .onFocusChanged { hasFocus = it.hasFocus }
            // Back is a focus Exit; cancelling that would swallow the press.
            .focusProperties { onExit = { if (requestedFocusDirection != FocusDirection.Exit) cancelFocusChange() } }
            .focusTarget()
            .testTag("tutorial"),
        color = Color.Transparent,
        contentColor = MaterialTheme.colorScheme.onSurface
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .safeDrawingPadding()
                .padding(bottom = bottomSpace)
                .padding(horizontal = DesignTokens.Rhythm.standard, vertical = DesignTokens.Rhythm.tight),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                page.previous?.let { previous ->
                    IconButton(
                        onClick = { page = previous },
                        modifier = Modifier.size(DesignTokens.Touch.minTarget).testTag("tutorialPrevious")
                    ) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Previous page") }
                }
                Spacer(Modifier.weight(1f))
                TextButton(
                    onClick = onDone,
                    modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget).testTag("tutorialSkip")
                ) { Text("Skip") }
            }
            Crossfade(
                targetState = page,
                modifier = Modifier.weight(1f).fillMaxWidth(),
                animationSpec = if (LocalAnimationsEnabled.current) tween(DesignTokens.Motion.pageFadeMillis) else snap(),
                label = "tutorialPage"
            ) { shown ->
                TutorialPageContent(
                    shown,
                    // The page on its way out is silent; TalkBack reads the new pane's title.
                    Modifier.semantics { if (shown != page) hideFromAccessibility() else paneTitle = shown.title }
                )
            }
            TutorialFooter(
                page = page,
                offersRestore = offersRestore,
                onPrimary = { page.next?.let { page = it } ?: onDone() },
                onUsedBefore = onUsedBefore
            )
        }
    }
}

@Composable
private fun TutorialPageContent(page: TutorialPage, modifier: Modifier) {
    val largeText = LocalDensity.current.fontScale >= 1.5f
    BoxWithConstraints(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        // The words come first when they need the room: large text, landscape, or a short window.
        val showsArt = !largeText && maxHeight >= 440.dp
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.section),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            if (showsArt) Box(Modifier.height(280.dp), contentAlignment = Alignment.Center) { TutorialArt(page) }
            TutorialWords(page)
        }
    }
}

@Composable
private fun TutorialWords(page: TutorialPage) {
    Column(Modifier.widthIn(max = 440.dp), verticalArrangement = Arrangement.spacedBy(DesignTokens.Rhythm.related)) {
        Text(
            page.title,
            fontSize = 28.sp,
            lineHeight = 36.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().semantics { heading() }.testTag("tutorialTitle")
        )
        Text(
            page.body,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun TutorialFooter(page: TutorialPage, offersRestore: Boolean, onPrimary: () -> Unit, onUsedBefore: () -> Unit) {
    val colorScheme = MaterialTheme.colorScheme
    val quiet = outlineStrongColorFor(LocalAppAppearance.current)
    Column(
        Modifier.widthIn(max = 440.dp).fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(
            Modifier.clearAndSetSemantics {
                contentDescription = "Page ${page.ordinal + 1} of ${TutorialPage.entries.size}"
            },
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            TutorialPage.entries.forEach { step ->
                Box(
                    Modifier
                        .size(width = if (step == page) 20.dp else 8.dp, height = 8.dp)
                        .background(if (step == page) colorScheme.primary else quiet, CircleShape)
                )
            }
        }
        Spacer(Modifier.height(DesignTokens.Rhythm.standard))
        Button(
            onClick = onPrimary,
            modifier = Modifier.fillMaxWidth().heightIn(min = DesignTokens.Touch.minTarget).testTag("tutorialPrimary")
        ) { Text(page.primaryAction) }
        if (offersRestore) {
            // Keeps its place on later pages, so the main button never moves.
            Box(Modifier.fillMaxWidth().heightIn(min = 56.dp), contentAlignment = Alignment.Center) {
                if (page == TutorialPage.WELCOME) {
                    TextButton(
                        onClick = onUsedBefore,
                        modifier = Modifier.heightIn(min = DesignTokens.Touch.minTarget).testTag("tutorialUsedBefore")
                    ) { Text("I’ve used Writers Block before") }
                }
            }
        }
    }
}

/** Each page's picture, drawn from the app's own controls. Decorative: the words say it all. */
@Composable
private fun TutorialArt(page: TutorialPage) {
    Box(Modifier.clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        when (page) {
            TutorialPage.WELCOME -> NotesArt()
            TutorialPage.START_SONG -> StartArt()
            TutorialPage.ONE_LINERS -> Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(24.dp)
            ) {
                LyricCard(AnnotatedString("Leave the porch light on for the part of me that’s late"))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    ArtIcon(Icons.Default.Mic, 56.dp)
                    ArtLabel("One Liners")
                }
            }
            TutorialPage.UNBLOCK -> Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(20.dp)
            ) {
                LyricCard(buildAnnotatedString {
                    append("and every door I pass stays ")
                    withStyle(SpanStyle(fontWeight = FontWeight.Bold, textDecoration = TextDecoration.Underline)) { append("shut") }
                })
                Row(
                    Modifier
                        .border(1.dp, outlineStrongColorFor(LocalAppAppearance.current), CircleShape)
                        .padding(horizontal = 20.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Icon(Icons.Default.Lock, contentDescription = null, modifier = Modifier.size(16.dp))
                    ArtLabel("On this device")
                }
            }
            TutorialPage.BACKUP -> ArtSurface(RoundedCornerShape(DesignTokens.Radius.sheet), Modifier.size(128.dp)) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(Icons.Default.Backup, contentDescription = null, modifier = Modifier.size(56.dp))
                }
            }
        }
    }
}

@Composable
private fun NotesArt() {
    val notes = listOf(
        "Paper Moon" to NoteSwatch.Apricot, "Salt Water" to NoteSwatch.Sage,
        "Porch Light" to NoteSwatch.Lilac, "Borrowed Train" to NoteSwatch.Sky
    )
    Column(verticalArrangement = Arrangement.spacedBy(StickyNote.GridGap)) {
        notes.chunked(2).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(StickyNote.GridGap)) {
                row.forEach { (title, swatch) ->
                    Box(Modifier.size(132.dp, 120.dp).background(Color(swatch.argb), StickyNote.Shape).padding(14.dp)) {
                        Text(title, color = StickyNote.Ink, fontSize = 16.sp, lineHeight = 20.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@Composable
private fun StartArt() {
    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        listOf(
            "Template" to FeatherIcons.Template, "Import Song" to FeatherIcons.ImportSong, "New Song" to FeatherIcons.NewSong
        ).forEach { (label, icon) ->
            Row(
                Modifier.padding(end = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                ArtLabel(label)
                ArtIcon(icon, 48.dp)
            }
        }
        ArtIcon(FeatherIcons.Quill, 64.dp, iconSize = 64.dp)
    }
}

@Composable
private fun ArtLabel(text: String) = Text(text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)

@Composable
private fun ArtIcon(icon: ImageVector, size: Dp, iconSize: Dp = 24.dp) {
    Box(Modifier.size(size).background(MaterialTheme.colorScheme.primary, CircleShape), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onPrimary, modifier = Modifier.size(iconSize))
    }
}

@Composable
private fun LyricCard(line: AnnotatedString) {
    ArtSurface(RoundedCornerShape(DesignTokens.Radius.xxl), Modifier.width(280.dp)) {
        Text(line, fontFamily = FontFamily.Serif, fontSize = 20.sp, lineHeight = 28.sp, modifier = Modifier.padding(24.dp))
    }
}

@Composable
private fun ArtSurface(shape: RoundedCornerShape, modifier: Modifier, content: @Composable () -> Unit) {
    Surface(
        modifier = modifier,
        shape = shape,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
        content = content
    )
}
