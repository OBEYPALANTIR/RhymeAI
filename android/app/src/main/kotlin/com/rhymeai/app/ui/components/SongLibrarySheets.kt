package com.rhymeai.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rhymeai.app.data.model.NoteSwatch
import com.rhymeai.app.data.model.SongProject
import com.rhymeai.app.data.model.SongTags

/** The Song Library's filtering, tag and selection rules, kept apart from the UI so they are tested directly. */
internal object SongLibraryModel {
    enum class TagState { On, Mixed, Off }

    /** On when every selected song has [tag], Mixed when some do, Off when none (or nothing is selected). */
    fun tagState(tag: String, selected: Collection<SongProject>): TagState {
        val having = selected.count { tag in it.tags }
        return when {
            selected.isEmpty() || having == 0 -> TagState.Off
            having == selected.size -> TagState.On
            else -> TagState.Mixed
        }
    }

    /** A tap on a tag chip in the Tag sheet: an On tag comes off every selected song; Mixed or Off goes on all of them. */
    fun addsOnToggle(state: TagState): Boolean = state != TagState.On

    /** Songs matching the search (title, words, theme or a tag) and carrying [tag] (null for All), newest first. */
    fun visibleSongs(projects: List<SongProject>, query: String, tag: String?): List<SongProject> {
        val needle = query.trim()
        return projects.sortedByDescending { it.updatedAt }.filter { project ->
            (tag == null || tag in project.tags) && (
                needle.isEmpty() ||
                    project.title.ifEmpty { "Untitled Song" }.contains(needle, ignoreCase = true) ||
                    project.lyrics.contains(needle, ignoreCase = true) ||
                    project.theme.contains(needle, ignoreCase = true) ||
                    project.tags.any { it.contains(needle.trimStart('#'), ignoreCase = true) && needle.trimStart('#').isNotEmpty() }
                )
        }
    }

    fun idsWithTag(projects: List<SongProject>, tag: String?): List<String> =
        projects.filter { tag == null || tag in it.tags }.map { it.id }

    /** A chip pressed in select mode: on when every song with its tag (every song, for All) is selected. */
    fun tagFullySelected(selection: Set<String>, projects: List<SongProject>, tag: String?): Boolean {
        val ids = idsWithTag(projects, tag)
        return ids.isNotEmpty() && selection.containsAll(ids)
    }

    /** Select mode's chip tap: selects every song with the tag, or deselects them all when they already are. */
    fun toggleTagSelection(selection: Set<String>, projects: List<SongProject>, tag: String?): Set<String> {
        val ids = idsWithTag(projects, tag)
        return if (ids.isNotEmpty() && selection.containsAll(ids)) selection - ids.toSet() else selection + ids
    }

    /** Every tag in the library, alphabetical: the toggles of the Tag and Customize sheets. */
    fun sheetTags(projects: List<SongProject>, extra: Collection<String> = emptyList()): List<String> =
        (projects.flatMap { it.tags } + extra).distinct().sorted()

    fun tagMessage(tag: String, add: Boolean, count: Int): String {
        val songs = if (count == 1) "1 song" else "$count songs"
        return if (add) "Added #$tag to $songs" else "Removed #$tag from $songs"
    }

    fun deletedMessage(titles: List<String>): String =
        if (titles.size == 1) "${titles.single().ifEmpty { "Untitled Song" }} deleted" else "${titles.size} songs deleted"
}

private val SheetShape = RoundedCornerShape(24.dp)

@Composable
private fun SheetSurface(label: String, modifier: Modifier, content: @Composable () -> Unit) {
    Surface(
        modifier = modifier.fillMaxWidth().semantics { contentDescription = label },
        shape = SheetShape,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        contentColor = MaterialTheme.colorScheme.onSurface,
        shadowElevation = 14.dp,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.4f))
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { content() }
    }
}

/** A sheet's title, briefly replaced by a confirmation in the success colour after a tag change. */
@Composable
private fun SheetTitle(title: String, message: String?, modifier: Modifier = Modifier) {
    Text(
        message ?: title,
        fontSize = 15.sp,
        fontWeight = FontWeight.Bold,
        color = if (message != null) MaterialTheme.colorScheme.tertiary else MaterialTheme.colorScheme.onSurface,
        modifier = modifier.semantics { liveRegion = LiveRegionMode.Polite }
    )
}

@Composable
private fun PillField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    prefix: String? = null,
    bold: Boolean = false,
    imeAction: ImeAction = ImeAction.Done,
    onIme: () -> Unit = {}
) {
    val colorScheme = MaterialTheme.colorScheme
    val textStyle = TextStyle(color = colorScheme.onSurface, fontSize = 15.sp, fontWeight = if (bold) FontWeight.SemiBold else FontWeight.Normal)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        textStyle = textStyle,
        cursorBrush = SolidColor(colorScheme.primary),
        keyboardOptions = KeyboardOptions(capitalization = if (prefix == null) KeyboardCapitalization.Words else KeyboardCapitalization.None, imeAction = imeAction),
        keyboardActions = KeyboardActions(onAny = { onIme() }),
        modifier = modifier.semantics { contentDescription = placeholder },
        decorationBox = { inner ->
            Row(
                Modifier
                    .height(40.dp)
                    .background(colorScheme.surfaceContainerLowest, CircleShape)
                    .border(1.dp, colorScheme.outlineVariant, CircleShape)
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (prefix != null) Text(prefix, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = colorScheme.onSurfaceVariant)
                if (prefix != null) Spacer(Modifier.width(2.dp))
                Box(Modifier.weight(1f)) {
                    if (value.isEmpty()) Text(placeholder, style = textStyle.copy(color = colorScheme.onSurfaceVariant))
                    inner()
                }
            }
        }
    )
}

/** `# new tag` and Add: hands a normalized tag to [onAdd]; a tag that normalizes to nothing is not added. */
@Composable
private fun NewTagRow(onAdd: (String) -> Unit) {
    var text by remember { mutableStateOf("") }
    fun add() {
        val tag = SongTags.normalize(text)
        if (tag.isEmpty()) return
        text = ""
        onAdd(tag)
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        PillField(
            value = text,
            onValueChange = { text = it.trimStart('#') },
            placeholder = "new tag",
            prefix = "#",
            modifier = Modifier.weight(1f),
            onIme = ::add
        )
        Button(
            onClick = ::add,
            modifier = Modifier.height(40.dp),
            colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.onSurface, contentColor = MaterialTheme.colorScheme.surface)
        ) { Text("Add", fontWeight = FontWeight.Bold) }
    }
}

/** A tag toggle: filled when on, a dashed outline when only some selected songs carry it. */
@Composable
internal fun TagToggleChip(tag: String, state: SongLibraryModel.TagState, onClick: () -> Unit) {
    val colorScheme = MaterialTheme.colorScheme
    val mixed = state == SongLibraryModel.TagState.Mixed
    val dashColor = colorScheme.onSurfaceVariant
    FilterChip(
        selected = state == SongLibraryModel.TagState.On,
        onClick = onClick,
        label = { Text("#$tag", fontWeight = FontWeight.SemiBold) },
        shape = CircleShape,
        colors = FilterChipDefaults.filterChipColors(
            containerColor = colorScheme.surfaceContainerLow,
            labelColor = colorScheme.onSurface,
            selectedContainerColor = colorScheme.onSurface,
            selectedLabelColor = colorScheme.surface
        ),
        border = if (mixed) null else FilterChipDefaults.filterChipBorder(
            enabled = true, selected = state == SongLibraryModel.TagState.On,
            borderColor = colorScheme.outlineVariant, selectedBorderColor = colorScheme.onSurface
        ),
        modifier = Modifier
            .height(36.dp)
            .then(
                if (mixed) Modifier.drawWithContent {
                    drawContent()
                    val stroke = 1.dp.toPx()
                    drawRoundRect(
                        color = dashColor,
                        topLeft = androidx.compose.ui.geometry.Offset(stroke / 2, stroke / 2),
                        size = androidx.compose.ui.geometry.Size(size.width - stroke, size.height - stroke),
                        cornerRadius = CornerRadius(size.height / 2),
                        style = Stroke(stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())))
                    )
                } else Modifier
            )
            .semantics { if (mixed) stateDescription = "On some selected songs" }
    )
}

/** Tag Selected: every library tag as a toggle across the selected songs, plus a new tag. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TagSelectedSheet(
    selected: List<SongProject>,
    library: List<SongProject>,
    message: String?,
    onSetTag: (tag: String, add: Boolean) -> Unit,
    onDone: () -> Unit,
    modifier: Modifier = Modifier
) {
    SheetSurface("Tag selected songs", modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SheetTitle(if (selected.size == 1) "Tag 1 song" else "Tag ${selected.size} songs", message, Modifier.weight(1f))
            TextButton(onClick = onDone) { Text("Done", fontWeight = FontWeight.SemiBold) }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SongLibraryModel.sheetTags(library).forEach { tag ->
                val state = SongLibraryModel.tagState(tag, selected)
                TagToggleChip(tag, state) { onSetTag(tag, SongLibraryModel.addsOnToggle(state)) }
            }
        }
        NewTagRow { onSetTag(it, true) }
    }
}

/** Customize one song: its name, its note colour and its tags. The name is saved when the sheet closes. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CustomizeSongSheet(
    project: SongProject,
    library: List<SongProject>,
    message: String?,
    onRename: (String) -> Unit,
    onColor: (NoteSwatch) -> Unit,
    onSetTag: (tag: String, add: Boolean) -> Unit,
    onSelectMore: () -> Unit,
    onDone: () -> Unit,
    modifier: Modifier = Modifier
) {
    var name by remember(project.id) { mutableStateOf(project.title) }
    val stored by rememberUpdatedState(project.title)
    val rename by rememberUpdatedState(onRename)
    fun commitName() { if (name.trim() != stored.trim()) rename(name) }
    // Leaving by Back, a scrim tap or another song still keeps the typed name.
    DisposableEffect(project.id) { onDispose { if (name.trim() != stored.trim()) rename(name) } }
    val swatch = NoteSwatch.forSong(project.id, project.noteColor)
    val colorScheme = MaterialTheme.colorScheme
    SheetSurface("Customize song", modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            SheetTitle("Customize", message, Modifier.weight(1f))
            TextButton(onClick = { commitName(); onSelectMore() }) {
                Text("Select more", fontWeight = FontWeight.SemiBold, color = colorScheme.onSurfaceVariant)
            }
            TextButton(onClick = { commitName(); onDone() }) { Text("Done", fontWeight = FontWeight.SemiBold) }
        }
        PillField(
            value = name,
            onValueChange = { name = it.filterNot { c -> c == '\n' || c == '\r' } },
            placeholder = "Song name",
            bold = true,
            modifier = Modifier.fillMaxWidth(),
            onIme = ::commitName
        )
        Row(
            Modifier.fillMaxWidth().semantics { contentDescription = "Note color" },
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            NoteSwatch.entries.forEach { option ->
                val on = option == swatch
                Box(
                    Modifier
                        .size(48.dp)
                        .selectable(selected = on, role = Role.RadioButton, onClick = { onColor(option) })
                        .semantics { contentDescription = option.displayName },
                    contentAlignment = Alignment.Center
                ) {
                    Box(
                        Modifier
                            .size(36.dp)
                            .then(
                                if (on) Modifier.border(2.dp, colorScheme.onSurface, CircleShape).padding(4.dp)
                                else Modifier.border(1.dp, Color.Black.copy(alpha = 0.12f), CircleShape)
                            )
                            .background(Color(option.argb), CircleShape)
                    )
                }
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SongLibraryModel.sheetTags(library).forEach { tag ->
                val state = SongLibraryModel.tagState(tag, listOf(project))
                TagToggleChip(tag, state) { onSetTag(tag, SongLibraryModel.addsOnToggle(state)) }
            }
        }
        NewTagRow { onSetTag(it, true) }
    }
}

/** Select mode's bottom bar: # Tag, Edit (one song) and Delete N. */
@Composable
internal fun SongSelectionBar(
    count: Int,
    tagOpen: Boolean,
    editOpen: Boolean,
    onTag: () -> Unit,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier
) {
    val colorScheme = MaterialTheme.colorScheme
    val raised = colorScheme.surfaceContainerHighest
    Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedButton(
            onClick = onTag,
            enabled = count > 0,
            modifier = Modifier.height(52.dp).semantics { stateDescription = if (tagOpen) "Open" else "Closed" },
            colors = ButtonDefaults.outlinedButtonColors(containerColor = if (tagOpen) raised else colorScheme.surfaceContainer)
        ) { Text("#  Tag", fontSize = 16.sp, fontWeight = FontWeight.Bold) }
        OutlinedButton(
            onClick = onEdit,
            enabled = count == 1,
            modifier = Modifier.height(52.dp).semantics { stateDescription = if (editOpen) "Open" else "Closed" },
            colors = ButtonDefaults.outlinedButtonColors(containerColor = if (editOpen) raised else colorScheme.surfaceContainer)
        ) { Text("Edit", fontSize = 16.sp, fontWeight = FontWeight.Bold) }
        Button(
            onClick = onDelete,
            enabled = count > 0,
            modifier = Modifier.weight(1f).height(52.dp),
            colors = ButtonDefaults.buttonColors(
                containerColor = StickyNote.TrashHot, contentColor = StickyNote.TrashHotIcon,
                disabledContainerColor = StickyNote.TrashHot.copy(alpha = 0.45f), disabledContentColor = StickyNote.TrashHotIcon.copy(alpha = 0.6f)
            )
        ) {
            Icon(FeatherIcons.TrashSmall, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
            Text(if (count > 0) "Delete $count" else "Delete", fontSize = 16.sp, fontWeight = FontWeight.Bold)
        }
    }
}
