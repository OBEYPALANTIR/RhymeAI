package com.rhymeai.app.data.model

import kotlinx.serialization.Serializable

@Serializable
data class SongProject(
    val id: String = java.util.UUID.randomUUID().toString(),
    val title: String = "",
    val lyrics: String = "",
    val theme: String = "",
    val updatedAt: Long = System.currentTimeMillis(),
    /** A37: [updatedAt] is a first-seen repair of a missing time (A32), not an edit. */
    val precedenceRepaired: Boolean = false,
    /** Song Library tags, normalized by [SongTags.normalize]; empty for songs saved before tags existed. */
    val tags: List<String> = emptyList(),
    /** A [NoteSwatch] hex such as `#fde7b6`; null keeps the song's deterministic swatch ([NoteSwatch.forSong]). */
    val noteColor: String? = null
)

/** The six sticky-note colours of the Song Library. */
enum class NoteSwatch(val displayName: String, val hex: String, val argb: Long) {
    Butter("Butter", "#fde7b6", 0xFFFDE7B6),
    Sage("Sage", "#d2e5c5", 0xFFD2E5C5),
    Sky("Sky", "#cddcee", 0xFFCDDCEE),
    Apricot("Apricot", "#fbcdab", 0xFFFBCDAB),
    Lilac("Lilac", "#e4d3f2", 0xFFE4D3F2),
    Rose("Rose", "#f6d0d8", 0xFFF6D0D8);

    companion object {
        fun fromHex(hex: String?): NoteSwatch? = hex?.let { value -> entries.firstOrNull { it.hex.equals(value.trim(), ignoreCase = true) } }

        /**
         * The song's chosen swatch, or one picked from its id. The id hash is a stable FNV-1a over
         * UTF-8 (not [String.hashCode]), so the fallback never changes between runs or devices.
         */
        fun forSong(id: String, noteColor: String?): NoteSwatch {
            fromHex(noteColor)?.let { return it }
            var hash = 0x811c9dc5.toInt()
            for (byte in id.toByteArray(Charsets.UTF_8)) {
                hash = (hash xor (byte.toInt() and 0xff)) * 0x01000193
            }
            return entries[Integer.remainderUnsigned(hash, entries.size)]
        }
    }
}

object SongTags {
    /** Lowercase, spaces to hyphens, only letters, digits and hyphens; a leading `#` is dropped. Blank when nothing is left. */
    fun normalize(raw: String): String = raw.trim().trimStart('#').lowercase()
        .replace(Regex("\\s+"), "-")
        .replace(Regex("[^\\p{L}\\p{N}-]"), "")
        .trim('-')
        .take(MAX_LENGTH)

    /** Tags by how many songs carry them, most first; ties alphabetical. */
    fun byFrequency(projects: List<SongProject>): List<String> = projects
        .flatMap { it.tags.distinct() }
        .groupingBy { it }.eachCount()
        .entries.sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key })
        .map { it.key }

    const val MAX_LENGTH = 32
}
