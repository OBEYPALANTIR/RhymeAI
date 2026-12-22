package com.rhymeai.app.util

import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.TextPaint
import com.rhymeai.app.data.model.SongProject
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.io.ByteArrayOutputStream
import java.time.OffsetDateTime

object LyricsExporter {
    /** Every field, defaults too, like ProjectRepository's store: an `updatedAt` equal to its
     *  default (now) would otherwise be dropped and import as an unknown time. */
    private val json = Json {
        prettyPrint = true
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun buildTxt(project: SongProject): ByteArray {
        val title = project.title.ifBlank { "Untitled" }
        val theme = project.theme.takeIf { it.isNotBlank() }
        val lyrics = project.lyrics.replace("\r\n", "\n").replace("\r", "\n")
        val header = buildString {
            append(title)
            if (theme != null) append("\nTheme: ").append(theme)
            append("\n\n")
        }
        return (header + lyrics).toByteArray(Charsets.UTF_8)
    }

    fun buildJson(project: SongProject): ByteArray {
        return json.encodeToString(SongProject.serializer(), project).toByteArray(Charsets.UTF_8)
    }

    /** Reads a project JSON file for import; the counterpart of [buildJson], like iOS `decodeJsonExport`.
     *  Also reads iOS's export, whose `updatedAt` is an ISO-8601 string rather than epoch millis.
     *  Anything else is decoded from the text exactly as before, which reads quoted millis and throws
     *  on any other value, so the importer reports the file instead of guessing a time. (The tree
     *  decoder is avoided there: it accepts a quoted number with trailing text.) */
    fun parseJson(text: String): SongProject {
        fun asBefore() = json.decodeFromString(SongProject.serializer(), text)
        val obj = json.parseToJsonElement(text) as? JsonObject ?: return asBefore()
        val iso = (obj["updatedAt"] as? JsonPrimitive)?.takeIf { it.isString }?.content
        val millis = iso?.let { runCatching { OffsetDateTime.parse(it).toInstant().toEpochMilli() }.getOrNull() }
            ?: return asBefore()
        return json.decodeFromJsonElement(SongProject.serializer(), JsonObject(obj + ("updatedAt" to JsonPrimitive(millis))))
    }

    fun buildLrc(project: SongProject): ByteArray {
        val title = project.title.ifBlank { "Untitled" }
        val sb = StringBuilder()
        sb.append("[ti:").append(title).append("]\n")
        sb.append("[ar:Unknown]\n")
        sb.append("[al:RhymeAI]\n")
        sb.append("[length:00:00.00]\n\n")
        for (raw in project.lyrics.lines()) {
            val line = raw.trimEnd()
            if (line.isEmpty()) {
                sb.append("\n")
            } else {
                sb.append("[00:00.00]").append(line).append("\n")
            }
        }
        return sb.toString().toByteArray(Charsets.UTF_8)
    }

    /**
     * The bytes of [project] in [format]. An empty PDF means the drawing could not be made, so
     * it is refused rather than saved (Apple `LyricsExporter.data(for:format:)`).
     */
    fun exportBytes(
        project: SongProject,
        format: com.rhymeai.app.data.model.ExportFormat,
        pdf: (SongProject) -> ByteArray = ::buildPdf
    ): ByteArray = when (format) {
        com.rhymeai.app.data.model.ExportFormat.TXT -> buildTxt(project)
        com.rhymeai.app.data.model.ExportFormat.JSON -> buildJson(project)
        com.rhymeai.app.data.model.ExportFormat.PDF -> pdf(project).also {
            if (it.isEmpty()) throw java.io.IOException("The PDF could not be drawn")
        }
        com.rhymeai.app.data.model.ExportFormat.LRC -> buildLrc(project)
    }

    fun buildPdf(project: SongProject): ByteArray {
        val pageWidth = 612   // 8.5" * 72 dpi
        val pageHeight = 792  // 11"  * 72 dpi
        val marginX = 54f
        val marginY = 54f
        val maxLineWidth = pageWidth - marginX * 2

        val titlePaint = TextPaint().apply {
            isAntiAlias = true
            textSize = 22f
            typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
            color = 0xFF111111.toInt()
        }
        val themePaint = TextPaint().apply {
            isAntiAlias = true
            textSize = 11f
            typeface = Typeface.create(Typeface.SERIF, Typeface.ITALIC)
            color = 0xFF666666.toInt()
        }
        val bodyPaint = TextPaint().apply {
            isAntiAlias = true
            textSize = 12f
            typeface = Typeface.create(Typeface.SERIF, Typeface.NORMAL)
            color = 0xFF111111.toInt()
        }
        val sectionPaint = TextPaint(bodyPaint).apply {
            typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
            color = 0xFF333333.toInt()
        }
        val lineHeight = 18f
        val titleHeight = 32f

        val doc = PdfDocument()
        try {
            var pageNumber = 1
            var page = doc.startPage(
                PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNumber).create()
            )
            var canvas = page.canvas
            var y = marginY + titleHeight

            fun startNewPage() {
                doc.finishPage(page)
                pageNumber++
                page = doc.startPage(
                    PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNumber).create()
                )
                canvas = page.canvas
                y = marginY + lineHeight
            }

            canvas.drawText(project.title.ifBlank { "Untitled" }, marginX, y, titlePaint)
            y += 8f
            if (project.theme.isNotBlank()) {
                y += lineHeight
                val rows = wrapLine("Theme: ${project.theme}", maxLineWidth, themePaint::measureText)
                rows.forEachIndexed { index, row ->
                    if (y > pageHeight - marginY) startNewPage()
                    canvas.drawText(row, marginX, y, themePaint)
                    // Every wrapped row moves the shared cursor so the lyrics start below the theme.
                    if (index < rows.lastIndex) y += lineHeight - 4f
                }
                y += lineHeight
            }
            y += lineHeight

            for (raw in project.lyrics.lines()) {
                val line = raw.trimEnd()
                if (line.isEmpty()) {
                    if (y > pageHeight - marginY) startNewPage()
                    y += lineHeight
                    continue
                }
                val paint = if (line.startsWith("[") && line.endsWith("]")) sectionPaint else bodyPaint
                // Page-break per wrapped row, not per logical line, so a long line
                // that wraps near the bottom margin continues on the next page
                // instead of being clipped.
                for (row in wrapLine(line, maxLineWidth, paint::measureText)) {
                    if (y > pageHeight - marginY) startNewPage()
                    canvas.drawText(row, marginX, y, paint)
                    y += lineHeight
                }
            }
            doc.finishPage(page)

            val out = ByteArrayOutputStream()
            doc.writeTo(out)
            return out.toByteArray()
        } finally {
            doc.close()
        }
    }

    // Pure so the row-splitting math is unit-testable without Android's Paint.
    internal fun wrapLine(text: String, maxWidth: Float, measure: (String) -> Float): List<String> {
        if (measure(text) <= maxWidth) return listOf(text)
        val rows = mutableListOf<String>()
        var remaining = text
        while (remaining.isNotEmpty()) {
            var take = 0
            while (take < remaining.length && measure(remaining.substring(0, take + 1)) <= maxWidth) {
                take++
            }
            // Nothing fits (single glyph wider than the page): emit the rest
            // as one overflowing row rather than loop forever.
            if (take <= 0) take = remaining.length
            if (take < remaining.length) {
                val space = remaining.lastIndexOf(' ', take - 1)
                if (space > 0) take = space
            }
            rows.add(remaining.substring(0, take))
            remaining = if (take < remaining.length) remaining.substring(take).trimStart() else ""
        }
        return rows
    }
}
