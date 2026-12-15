package com.rhymeai.app.service

import com.google.ai.client.generativeai.GenerativeModel
import com.google.ai.client.generativeai.type.generationConfig
import com.rhymeai.app.SuggestedLine
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.data.model.RhymeComplexity
import com.rhymeai.app.data.model.RhymeType
import com.rhymeai.app.data.model.SongSection
import com.rhymeai.app.util.PronunciationDictionary
import com.rhymeai.app.util.ProsodyAnalyzer
import com.rhymeai.app.util.RhymeConstraint
import com.rhymeai.app.util.RhymeLineFilter
import com.rhymeai.app.util.SectionMap
import com.rhymeai.app.util.SectionRef
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.flow.transformWhile
import kotlinx.coroutines.job
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.io.IOException
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException

enum class AIProvider(val displayName: String) {
    LOCAL("Local"),
    GEMINI("Gemini"),
    OPENAI("OpenAI"),
    CLAUDE("Claude");

    companion object {
        fun fromName(name: String): AIProvider =
            entries.find { it.name == name } ?: LOCAL
    }
}

enum class AIModel(val id: String, val displayName: String, val provider: AIProvider) {
    // Gemini
    GEMINI_35_FLASH("gemini-3.5-flash", "Gemini 3.5 Flash", AIProvider.GEMINI),
    GEMINI_31_PRO("gemini-3.1-pro-preview", "Gemini 3.1 Pro", AIProvider.GEMINI),
    GEMINI_3_FLASH("gemini-3-flash-preview", "Gemini 3 Flash", AIProvider.GEMINI),
    GEMINI_31_FLASH_LITE("gemini-3.1-flash-lite-preview", "Gemini 3.1 Flash Lite", AIProvider.GEMINI),
    GEMINI_25_PRO("gemini-2.5-pro", "Gemini 2.5 Pro", AIProvider.GEMINI),
    GEMINI_25_FLASH("gemini-2.5-flash", "Gemini 2.5 Flash", AIProvider.GEMINI),
    GEMINI_25_FLASH_LITE("gemini-2.5-flash-lite", "Gemini 2.5 Flash Lite", AIProvider.GEMINI),

    // OpenAI
    GPT_55("gpt-5.5", "GPT-5.5", AIProvider.OPENAI),
    GPT_55_PRO("gpt-5.5-pro", "GPT-5.5 Pro", AIProvider.OPENAI),
    GPT_54("gpt-5.4", "GPT-5.4", AIProvider.OPENAI),
    GPT_54_MINI("gpt-5.4-mini", "GPT-5.4 Mini", AIProvider.OPENAI),
    GPT_54_NANO("gpt-5.4-nano", "GPT-5.4 Nano", AIProvider.OPENAI),
    GPT_41("gpt-4.1", "GPT-4.1", AIProvider.OPENAI),
    GPT_41_MINI("gpt-4.1-mini", "GPT-4.1 Mini", AIProvider.OPENAI),
    GPT_41_NANO("gpt-4.1-nano", "GPT-4.1 Nano", AIProvider.OPENAI),
    GPT_4O("gpt-4o", "GPT-4o", AIProvider.OPENAI),
    GPT_4O_MINI("gpt-4o-mini", "GPT-4o Mini", AIProvider.OPENAI),

    // Claude
    CLAUDE_OPUS_47("claude-opus-4-7", "Claude Opus 4.7", AIProvider.CLAUDE),
    CLAUDE_SONNET_46("claude-sonnet-4-6", "Claude Sonnet 4.6", AIProvider.CLAUDE),
    CLAUDE_OPUS("claude-opus-4-20250514", "Claude Opus 4", AIProvider.CLAUDE),
    CLAUDE_SONNET("claude-sonnet-4-20250514", "Claude Sonnet 4", AIProvider.CLAUDE),
    CLAUDE_HAIKU("claude-haiku-4-5-20251001", "Claude Haiku 4.5", AIProvider.CLAUDE),

    // Local on-device
    LOCAL_MODEL("local-model", "On-Device Model", AIProvider.LOCAL);

    companion object {
        val DEFAULT = GEMINI_35_FLASH
        fun fromId(id: String): AIModel =
            entries.find { it.id == id } ?: DEFAULT
        fun modelsForProvider(provider: AIProvider): List<AIModel> =
            entries.filter { it.provider == provider }
    }
}

class AIService internal constructor(private val openConnection: (String) -> HttpURLConnection) {
    constructor() : this({ URL(it).openConnection() as HttpURLConnection })

    // Opt-in observer for synthetic parser tests; no production sink or file logging.
    internal data class LocalSuggestionDecision(
        val rawLine: String,
        val candidate: String?,
        val disposition: String
    )

    /** Dedupe keys and counts shared by the local path's first and retry pass. */
    internal class LineStreamState {
        val seen = mutableSetOf<String>()
        var accepted = 0
        var emitted = 0
    }

    internal data class SingleWordRewriteContext(
        val previousWord: String?,
        val nextWord: String?,
        val isLineEnding: Boolean
    )

    // Computed once per suggestion request and shared by the prompt builders
    // (constrain end words, over-generate) and the output filter (verify).
    internal data class SuggestionRhymeConstraint(
        val targetLine: String,
        val targetWord: String,
        val candidateWords: List<String>,
        val rhymeType: RhymeType,
        val dictionary: PronunciationDictionary,
        /** The resolved section ref for the current cursor position, if any. */
        val sectionRef: SectionRef? = null,
        /** End-words of lines in the first chorus instance, used for chorus-repeat
         *  candidate promotion and verse/bridge exclusion. Empty when no chorus exists. */
        val chorusEndWords: Set<String> = emptySet()
    ) {
        /** The returned-line filter for this request: admits only [rhymeType]. */
        val lineFilter: RhymeLineFilter? by lazy { RhymeLineFilter.create(targetLine, rhymeType, dictionary) }
    }

    /** No returned line matched the requested relation; mirrors iOS `noMatchingRhymes`. */
    internal class NoMatchingRhymesException(rhymeType: RhymeType) : RuntimeException(
        "The provider returned lines, but none matched the requested ${rhymeType.name.lowercase()} rhyme. Try another rhyme type."
    )

    /**
     * The request cannot run until the writer finishes setup in Settings: no API key for a cloud
     * provider, or no local model loaded. Mirrors iOS `AIServiceError.noApiKey`, whose recovery is
     * "Open Settings" rather than Retry.
     */
    internal class SetupRequiredException(message: String) : IllegalStateException(message)

    private class ProviderStatusException(code: Int) : RuntimeException(userFacingStatusMessage(code))
    private class ClaudeStreamInterruptedException(message: String) : IllegalStateException(message)

    private companion object {
        const val SUGGESTION_COUNT = 6
        /** Local rule (PARITY.md): fewer than [SUGGESTION_COUNT] survivors retries once; fewer than this after that is an error. */
        const val MIN_SUGGESTIONS = 3
        // On-device lyric context budget, shared with iOS (see PARITY.md).
        const val LOCAL_RECENT_CONTEXT_CHARS = 1200
        const val LOCAL_WHOLE_SONG_HEAD_CHARS = 450
        const val LOCAL_WHOLE_SONG_TAIL_CHARS = 1350
        const val LOCAL_TRIM_MARKER = "[Lyrics trimmed for on-device speed]"
        /** Next-line intent sentence, byte-identical to iOS `localSuggestionIntent`. */
        const val LOCAL_SUGGESTION_INTENT =
            "The writer is stuck on the next line and wants ideas to pick from, not a finished verse."
        const val LOCAL_REWRITE_ATTEMPTS = 2
        const val LOCAL_INCOMPLETE_RESPONSE =
            "Local model returned an incomplete response. Try again or use a cloud provider."

        fun userFacingStatusMessage(code: Int): String = when (code) {
            401, 403 -> "Provider rejected the request — check your API key in Settings."
            404 -> "Provider could not find the requested model — pick another in Settings."
            429 -> "Provider rate limit reached — wait a moment and retry."
            in 500..599 -> "Provider service error — try again shortly."
            else -> "Provider request failed (status $code)."
        }

        fun userFacingProviderException(error: Throwable): RuntimeException {
            if (error is CancellationException) throw error
            if (error is NoMatchingRhymesException ||
                error is ProviderStatusException ||
                error is ClaudeStreamInterruptedException
            ) return error
            val causes = error.causes()
            val rawMessage = causes.joinToString(" ") { cause ->
                "${cause::class.java.simpleName} ${cause.message.orEmpty()}"
            }
            val blocked = listOf("blocked", "safety", "finishReason", "prohibited")
                .any { rawMessage.contains(it, ignoreCase = true) }
            if (blocked) {
                return RuntimeException("Provider blocked the response for safety. Try adjusting the lyric or prompt.")
            }
            val networkFailure = causes.any { it is IOException || it is SocketTimeoutException || it is UnknownHostException } ||
                listOf("timeout", "timed out", "Unable to resolve host", "UnknownHostException", "SocketTimeoutException")
                    .any { rawMessage.contains(it, ignoreCase = true) }
            if (networkFailure) {
                return RuntimeException("Provider request failed — check your connection and try again.")
            }
            val status = Regex("\\b(?:401|403|404|429|5\\d\\d)\\b")
                .find(rawMessage)
                ?.value
                ?.toIntOrNull()
            val message = status?.let(::userFacingStatusMessage)
                ?: "Provider request failed — check your connection, API key, and selected model."
            return RuntimeException(message)
        }

        private fun Throwable.causes(): List<Throwable> {
            val chain = mutableListOf<Throwable>()
            var current: Throwable? = this
            while (current != null && current !in chain) {
                chain += current
                current = current.cause
            }
            return chain
        }
    }

    private val json = Json { ignoreUnknownKeys = true }

    internal fun userFacingStatusMessageForStatus(code: Int): String =
        userFacingStatusMessage(code)

    internal fun userFacingProviderMessageForError(error: Throwable): String =
        userFacingProviderException(error).message.orEmpty()

    // LLMs rhyme unreliably because tokens hide phonetics. When the dictionary
    // knows the target end word, we pin suggestions to verified rhyme words and
    // ask for double the lines so the phonetic filter still has six that pass.
    // The complexity level shapes the allowed list (RhymeConstraint.levelEndWords):
    // two-or-more-syllable rhymes first at COMPLEX, one-syllable rhymes at SIMPLE.
    internal fun suggestionRhymeConstraint(
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        dictionary: PronunciationDictionary = PronunciationDictionary.shared,
        sectionRef: SectionRef? = null,
        chorusEndWords: Set<String> = emptySet(),
        complexity: RhymeComplexity = RhymeComplexity.MODERATE
    ): SuggestionRhymeConstraint? {
        if (targetRhymeLine.isNullOrBlank()) return null
        val targetWord = RhymeConstraint.lineEndWord(targetRhymeLine)
        if (targetWord.isEmpty()) return null
        var candidates = RhymeConstraint.candidateEndWords(
            targetWord, rhymeType, dictionary = dictionary, complexity = complexity
        )
        if (candidates.isEmpty()) return null

        val type = sectionRef?.type ?: SongSection.UNKNOWN
        val ordinal = sectionRef?.ordinal ?: 1

        // Chorus repeat (2nd+): first-chorus end words that stand in the requested
        // rhyme relation to the target go first. The relation is verified directly
        // (the same check RhymeLineFilter applies to returned lines), not by
        // membership in the level's 12-word cut or the index's capped pools, so a
        // hook the Complex or Simple ordering pushed past the limit is still
        // promoted; the merged list is then cut back to the limit. Hooks are not
        // filtered through the level: chorus consistency wins (the Simple hint says
        // "Prefer one-syllable end words" for this reason).
        if (type == SongSection.CHORUS && ordinal >= 2 && chorusEndWords.isNotEmpty()) {
            val promoted = chorusEndWords.filter {
                it != targetWord && ProsodyAnalyzer.rhymeRelation(it, targetWord, dictionary) == rhymeType
            }
            candidates = (promoted + candidates.filter { it !in promoted }).take(RhymeConstraint.CANDIDATE_LIMIT)
        }

        // Verse and bridge: exclude the chorus's end-words unless that would empty the list.
        if ((type == SongSection.VERSE || type == SongSection.BRIDGE) && chorusEndWords.isNotEmpty()) {
            val filtered = candidates.filter { it !in chorusEndWords }
            if (filtered.isNotEmpty()) candidates = filtered
        }

        return SuggestionRhymeConstraint(
            targetRhymeLine, targetWord, candidates, rhymeType, dictionary, sectionRef, chorusEndWords
        )
    }

    /** Collects the normalised end-words of all lyric lines within the *first*
     *  CHORUS section in [lyrics]. Returns an empty set when no chorus exists. */
    internal fun firstChorusEndWords(
        lyrics: String,
        dictionary: PronunciationDictionary = PronunciationDictionary.shared,
        useWholeSongContext: Boolean = true,
        cursorLine: Int? = null
    ): Set<String> {
        val scoped = chorusContext(lyrics, useWholeSongContext)
        val map = SectionMap.parse(scoped)
        val firstChorus = map.allSections.firstOrNull { it.type == SongSection.CHORUS }
            ?: return emptySet()
        val lines = scoped.split('\n')
        return firstChorus.lineRange
            .mapNotNull { idx -> lines.getOrNull(idx) }
            .filter { SectionMap.headerTitle(it) == null }
            .map { RhymeConstraint.lineEndWord(it) }
            .filter { it.isNotEmpty() }
            .toSet()
    }

    private fun constraintInstruction(constraint: SuggestionRhymeConstraint): String =
        "The new line must rhyme with: \"${constraint.targetLine}\" (it ends with \"${constraint.targetWord}\").\n" +
            "End each line with one of these rhyming words: ${constraint.candidateWords.joinToString(", ")} (choose the most natural fit)."

    /**
     * Returns an additional directive sentence (with trailing newline) based on the
     * section ref, or an empty string when no special directive applies.
     *
     * These exact sentences are part of the iOS/Android prompt parity contract —
     * do NOT change them without updating the iOS AIService mirror.
     */
    private fun chorusContext(lyrics: String, wholeSong: Boolean): String =
        if (wholeSong) lyrics else ""

    private fun buildSectionDirective(
        ref: SectionRef?, lyrics: String, wholeSong: Boolean = true,
        includeExcerpt: Boolean = true
    ): String {
        if (ref == null) return ""
        val instanceDirective = when (ref.type) {
            SongSection.VERSE -> "This is Verse ${ref.ordinal}.\n"
            SongSection.BRIDGE -> "This is the bridge — introduce a contrasting rhyme sound and cadence; avoid the chorus's ending words.\n"
            SongSection.CHORUS -> {
                if (ref.ordinal < 2) return ""
                // Collect the first chorus's lines to anchor hook language.
                val firstChorusLines = if (includeExcerpt) firstChorusLines(chorusContext(lyrics, wholeSong)) else emptyList()
                if (firstChorusLines.isEmpty()) return ""
                val chorusBlock = "\n" + firstChorusLines.take(6).joinToString("\n").takeUtf16CodeUnits(320)
                "This is the chorus (instance ${ref.ordinal}). Keep hook language and ending words consistent with the established chorus:$chorusBlock\n"
            }
            SongSection.UNKNOWN -> ""
        }
        return instanceDirective
    }

    /** Lines of lyrics content (non-header, non-blank) within the first chorus section. */
    private fun firstChorusLines(lyrics: String): List<String> {
        val map = SectionMap.parse(lyrics)
        val firstChorus = map.allSections.firstOrNull { it.type == SongSection.CHORUS }
            ?: return emptyList()
        val lines = lyrics.split('\n')
        return firstChorus.lineRange
            .mapNotNull { idx -> lines.getOrNull(idx) }
            .filter { it.isNotBlank() && SectionMap.headerTitle(it) == null }
    }

    internal fun buildPrompt(
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        complexity: RhymeComplexity,
        useWholeSongContext: Boolean,
        constraint: SuggestionRhymeConstraint? = null,
        sectionRef: SectionRef? = constraint?.sectionRef
    ): String {
        val providerLyrics = if (useWholeSongContext) lyrics else targetRhymeLine.orEmpty()
        val providerSection = sectionRef.takeIf { useWholeSongContext }
        val providerConstraint = if (useWholeSongContext) constraint else constraint?.let {
            suggestionRhymeConstraint(targetRhymeLine, rhymeType, it.dictionary, complexity = complexity)
        }
        val rhymeInstruction = if (targetRhymeLine != null) {
            "Crucially, the new line MUST end with a **${rhymeType.displayName}** to this specific line: \"$targetRhymeLine\"."
        } else {
            "Since this is a new rhyme sound (\"$currentLetter\"), the new line should introduce a new end-rhyme that fits the meter and theme."
        }
        val constraintBlock = providerConstraint?.let { "\n" + constraintInstruction(it) }.orEmpty()
        val requestCount = if (providerConstraint != null) SUGGESTION_COUNT * 2 else SUGGESTION_COUNT
        val songContextInstruction = if (useWholeSongContext) {
            "Analyze the whole song for story arc, recurring images, hook language, speaker perspective, tone, and vocabulary. Make each suggestion feel connected to the entire song while still fitting the immediate target line and rhyme scheme."
        } else {
            "Prioritize the target line, rhyme scheme, and provided theme/context."
        }

        // A written theme is sent in both modes; whole-song context only changes the fallback.
        val effectiveTheme = theme.ifEmpty {
            if (useWholeSongContext) "Whole song context enabled; infer the theme from the full lyrics."
            else "No specific theme provided"
        }

        val sectionDirective = buildSectionDirective(providerSection, providerLyrics)

        return """
You are an expert songwriter and lyricist.
The user is writing a song with the following theme/context: "$effectiveTheme".
Here are the current lyrics:
${"\"\"\""}
$providerLyrics
${"\"\"\""}

The user needs a line that follows the current lyrics.
The current stanza follows a "$rhymeScheme" rhyme scheme, and the next line corresponds to the letter "$currentLetter".
Current song section: ${currentSection.displayName}.
${currentSection.promptHint}
$sectionDirective$rhymeInstruction$constraintBlock
$songContextInstruction

Complexity level: ${complexity.label}. ${complexity.promptHint}

Provide $requestCount creative, poetic, and contextually relevant suggestions for the next line.
Make sure the rhythm and meter match the style of the current lyrics${if (targetRhymeLine != null) ", and strictly adhere to the requested rhyme type (${rhymeType.displayName})" else ""}.

Respond with exactly $requestCount lines, one suggestion per line. No numbering, no bullets, no quotes, no markdown, no code fences, and no commentary — just the bare suggestion lines.
""".trimIndent()
    }

    var localModelService: LocalModelService? = null
        internal set

    fun streamSuggestions(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        complexity: RhymeComplexity = RhymeComplexity.MODERATE,
        useWholeSongContext: Boolean = false,
        sectionRef: SectionRef? = null,
        fullLyrics: String = lyrics,
        cursorLine: Int? = null
    ): Flow<SuggestedLine> = flow {
        if (provider != AIProvider.LOCAL && apiKey.isBlank()) {
            throw IllegalStateException("No API key set. Go to Settings to add your ${provider.displayName} API key.")
        }

        val includeSong = provider == AIProvider.LOCAL || useWholeSongContext
        val chorusEnds = if (includeSong) firstChorusEndWords(fullLyrics, useWholeSongContext = useWholeSongContext, cursorLine = cursorLine) else emptySet()
        val constraint = suggestionRhymeConstraint(
            targetRhymeLine, rhymeType, sectionRef = sectionRef.takeIf { includeSong }, chorusEndWords = chorusEnds,
            complexity = complexity
        )
        if (provider == AIProvider.LOCAL) {
            val service = localModelService
                ?: throw IllegalStateException("No local model loaded. Go to Settings to load a model file.")
            if (!service.isLoaded) {
                throw IllegalStateException("No local model loaded. Go to Settings to load a model file.")
            }
            val prompts = localSuggestionPromptCandidates { lyricLimit, excerpt, themeLimit ->
                buildLocalPrompt(
                    theme = theme.takeUtf16CodeUnits(themeLimit),
                    lyrics = lyrics,
                    targetRhymeLine = targetRhymeLine,
                    rhymeType = rhymeType,
                    rhymeScheme = rhymeScheme,
                    currentLetter = currentLetter,
                    currentSection = currentSection,
                    complexity = complexity,
                    useWholeSongContext = useWholeSongContext,
                    constraint = constraint,
                    cursorLine = cursorLine,
                    sectionRef = sectionRef,
                    lyricLimit = lyricLimit,
                    includeExcerpt = excerpt
                )
            }
            validatedLocalSuggestionStream({ service.streamResponse(prompts, LocalModelService.SUGGESTION_TOKENS) }, lyrics, constraint)
                .collect { emit(it) }
        } else {
            val prompt = buildPrompt(
                theme,
                lyrics,
                targetRhymeLine,
                rhymeType,
                rhymeScheme,
                currentLetter,
                currentSection,
                complexity,
                useWholeSongContext,
                constraint,
                sectionRef
            )
            val stream = when (provider) {
                AIProvider.GEMINI -> streamGemini(apiKey, modelId, prompt, constraint)
                AIProvider.OPENAI -> streamOpenAI(apiKey, modelId, prompt, constraint)
                AIProvider.CLAUDE -> streamClaude(apiKey, modelId, prompt, constraint)
                AIProvider.LOCAL -> error("unreachable")
            }
            stream.catch { throw userFacingProviderException(it) }.collect { emit(it) }
        }
    }.flowOn(Dispatchers.IO)

    private fun streamGemini(apiKey: String, modelId: String, prompt: String, constraint: SuggestionRhymeConstraint? = null): Flow<SuggestedLine> = flow {
        val model = GenerativeModel(modelName = modelId, apiKey = apiKey)
        val tokens = model.generateContentStream(prompt).mapNotNull { it.text }
        emitLinesFromTokens(tokens, constraint)
    }

    private fun streamOpenAI(apiKey: String, modelId: String, prompt: String, constraint: SuggestionRhymeConstraint? = null): Flow<SuggestedLine> = flow {
        val payloads = httpPostStream(
            url = "https://api.openai.com/v1/chat/completions",
            headers = mapOf(
                "Authorization" to "Bearer $apiKey",
                "Content-Type" to "application/json",
                "Accept" to "text/event-stream"
            ),
            body = buildOpenAIChatRequestBody(
                modelId = modelId,
                prompt = prompt,
                temperature = 0.8,
                stream = true
            ).toString()
        )
        val tokens = payloads.mapNotNull(::parseOpenAIStreamToken)
        emitLinesFromTokens(tokens, constraint)
    }

    private fun streamClaude(apiKey: String, modelId: String, prompt: String, constraint: SuggestionRhymeConstraint? = null): Flow<SuggestedLine> {
        val payloads = httpPostStream(
            url = "https://api.anthropic.com/v1/messages",
            headers = mapOf(
                "x-api-key" to apiKey,
                "anthropic-version" to "2023-06-01",
                "Content-Type" to "application/json",
                "Accept" to "text/event-stream"
            ),
            body = buildClaudeMessagesRequestBody(
                modelId = modelId,
                prompt = prompt,
                stream = true
            ).toString()
        )
        return claudeSuggestionsFromPayloads(payloads, constraint)
    }

    internal fun claudeSuggestionsFromPayloads(
        payloads: Flow<String>,
        constraint: SuggestionRhymeConstraint? = null
    ): Flow<SuggestedLine> = flow {
        emitLinesFromTokens(payloads.mapNotNull(::parseClaudeStreamToken), constraint)
    }

    internal fun buildOpenAIChatRequestBody(
        modelId: String,
        prompt: String,
        temperature: Double,
        stream: Boolean = false,
        jsonResponse: Boolean = false
    ) = buildJsonObject {
        put("model", modelId)
        put("messages", buildJsonArray {
            add(buildJsonObject {
                put("role", "user")
                put("content", prompt)
            })
        })
        put("temperature", temperature)
        if (jsonResponse) {
            put("response_format", buildJsonObject {
                put("type", "json_object")
            })
        }
        if (stream) {
            put("stream", true)
        }
    }

    private fun parseOpenAIMessageContent(responseText: String): String? {
        val responseJson = json.parseToJsonElement(responseText).jsonObject
        return responseJson["choices"]?.jsonArray
            ?.firstOrNull()?.jsonObject
            ?.get("message")?.jsonObject
            ?.get("content")?.jsonPrimitive?.content
    }

    private fun parseOpenAIStreamToken(payload: String): String? =
        runCatching {
            json.parseToJsonElement(payload).jsonObject["choices"]
                ?.jsonArray?.firstOrNull()?.jsonObject
                ?.get("delta")?.jsonObject
                ?.get("content")?.jsonPrimitive?.content
        }.getOrNull()

    internal fun buildClaudeMessagesRequestBody(
        modelId: String,
        prompt: String,
        stream: Boolean = false
    ) = buildJsonObject {
        put("model", modelId)
        put("max_tokens", 1024)
        if (stream) {
            put("stream", true)
        }
        put("messages", buildJsonArray {
            add(buildJsonObject {
                put("role", "user")
                put("content", prompt)
            })
        })
    }

    private fun parseClaudeMessageText(responseText: String): String? {
        val responseJson = json.parseToJsonElement(responseText).jsonObject
        return responseJson["content"]?.jsonArray
            ?.firstOrNull()?.jsonObject
            ?.get("text")?.jsonPrimitive?.content
    }

    private fun parseClaudeStreamToken(payload: String): String? {
        val obj = runCatching { json.parseToJsonElement(payload).jsonObject }.getOrNull() ?: return null
        return when ((obj["type"] as? JsonPrimitive)?.content) {
            "error" -> {
                val errorType = runCatching {
                    obj["error"]?.jsonObject?.get("type")?.jsonPrimitive?.content
                }.getOrNull()
                if (errorType == "rate_limit_error") throw ProviderStatusException(429)
                throw ClaudeStreamInterruptedException("Claude could not finish the response. Try again.")
            }
            "content_block_delta" -> runCatching {
                obj["delta"]?.jsonObject?.get("text")?.jsonPrimitive?.content
            }.getOrNull()
            else -> null
        }
    }

    private fun geminiModel(
        apiKey: String,
        modelId: String,
        mimeType: String? = null
    ): GenerativeModel =
        mimeType?.let { responseType ->
            GenerativeModel(
                modelName = modelId,
                apiKey = apiKey,
                generationConfig = generationConfig {
                    responseMimeType = responseType
                }
            )
        } ?: GenerativeModel(modelName = modelId, apiKey = apiKey)

    private suspend fun generateGeminiText(
        apiKey: String,
        modelId: String,
        prompt: String,
        responseMimeType: String? = null
    ): String? =
        geminiModel(apiKey, modelId, responseMimeType)
            .generateContent(prompt)
            .text
            ?.trim()

    internal suspend fun FlowCollector<SuggestedLine>.emitLinesFromTokens(
        tokens: Flow<String>,
        constraint: SuggestionRhymeConstraint? = null,
        excludedKeys: Set<String> = emptySet(),
        onDecision: ((LocalSuggestionDecision) -> Unit)? = null,
        /** Local path only: state carried into the retry pass; the caller applies the count rule afterwards. */
        localPass: LineStreamState? = null
    ) {
        val buffer = StringBuilder()
        val state = localPass ?: LineStreamState()
        // Constrained requests over-generate 2x and emit only lines that end in
        // the requested relation, as they arrive (iOS `emitLines`).
        val filter = constraint?.lineFilter
        val acceptLimit = if (filter != null) SUGGESTION_COUNT * 2 else SUGGESTION_COUNT
        // The budget is per generation; a retry pass gets a fresh one.
        var passAccepted = 0

        suspend fun flushLine(rawLine: String): Boolean {
            if (passAccepted >= acceptLimit || state.emitted >= SUGGESTION_COUNT) return false
            val cleaned = cleanLocalSuggestionLine(rawLine)
            val key = cleaned?.let(::normalizeSuggestionKey).orEmpty()
            val rejection = when {
                cleaned == null || key.isEmpty() -> "format"
                key in excludedKeys -> "existing_lyric"
                !state.seen.add(key) -> "duplicate"
                else -> null
            }
            if (rejection != null) {
                onDecision?.invoke(LocalSuggestionDecision(rawLine, cleaned, rejection))
                return false
            }
            checkNotNull(cleaned)
            state.accepted++
            passAccepted++
            onDecision?.invoke(LocalSuggestionDecision(rawLine, cleaned, "accepted"))

            val tier = filter?.tier(cleaned) ?: 0
            if (filter != null && tier == 0) {
                onDecision?.invoke(LocalSuggestionDecision(rawLine, cleaned, "rhyme_mismatch"))
                return true
            }
            val isHook = constraint != null && isHookRepeat(cleaned, constraint)
            emit(SuggestedLine(cleaned, tier, isHook))
            state.emitted++
            onDecision?.invoke(LocalSuggestionDecision(rawLine, cleaned, "displayed"))
            return true
        }

        // Stop consuming the model once a cap is reached, as iOS `emitLines` breaks its loop.
        tokens.transformWhile<String, Unit> { chunk ->
            buffer.append(chunk)
            while (passAccepted < acceptLimit && state.emitted < SUGGESTION_COUNT) {
                val newlineIdx = buffer.indexOf('\n')
                if (newlineIdx < 0) break
                val rawLine = buffer.substring(0, newlineIdx)
                buffer.delete(0, newlineIdx + 1)
                flushLine(rawLine)
            }
            passAccepted < acceptLimit && state.emitted < SUGGESTION_COUNT
        }.collect()
        if (buffer.isNotBlank()) {
            flushLine(buffer.toString())
        }
        if (localPass == null && filter != null && state.accepted > 0 && state.emitted == 0) {
            throw NoMatchingRhymesException(filter.rhymeType)
        }
    }

    private fun requireMinimumLocalSuggestions(survivors: Int, accepted: Int, filter: RhymeLineFilter?) {
        if (survivors >= MIN_SUGGESTIONS) return
        if (filter != null && accepted > 0 && survivors == 0) throw NoMatchingRhymesException(filter.rhymeType)
        throw RuntimeException(LOCAL_INCOMPLETE_RESPONSE)
    }

    /** [tokens] is invoked once more for the retry pass. */
    internal fun validatedLocalSuggestionStream(
        tokens: () -> Flow<String>,
        lyrics: String,
        constraint: SuggestionRhymeConstraint? = null,
        onDecision: ((LocalSuggestionDecision) -> Unit)? = null
    ): Flow<SuggestedLine> = flow {
        val existingKeys = lyrics.lines()
            .map(::normalizeSuggestionKey)
            .filter(String::isNotEmpty)
            .toSet()
        val state = LineStreamState()
        // retryFloor = the first pass's count, snapshotted before the retry mutates state.
        suspend fun pass(retryFloor: Int?) {
            try {
                emitLinesFromTokens(
                    tokens = flow {
                        tokens().collect { chunk ->
                            if (containsMarkupOrControlLeakage(chunk)) {
                                onDecision?.invoke(LocalSuggestionDecision(chunk, null, "markup_or_control"))
                                throw RuntimeException(LOCAL_INCOMPLETE_RESPONSE)
                            }
                            emit(chunk)
                        }
                    },
                    constraint = constraint,
                    excludedKeys = existingKeys,
                    onDecision = onDecision,
                    localPass = state
                )
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                // A failed optional retry ends the pass once the first already met the minimum;
                // its unterminated tail is dropped, as iOS skips the flush on a throw.
                if (retryFloor == null && error.message == LOCAL_INCOMPLETE_RESPONSE) return
                if (retryFloor == null || retryFloor < MIN_SUGGESTIONS) throw error
            }
        }
        pass(retryFloor = null)
        // The retry keeps the lines already emitted and starts a fresh completion.
        if (state.emitted < SUGGESTION_COUNT) pass(retryFloor = state.emitted)
        requireMinimumLocalSuggestions(state.emitted, state.accepted, constraint?.lineFilter)
    }

    private fun httpPostStream(
        url: String,
        headers: Map<String, String>,
        body: String
    ): Flow<String> = flow {
        withPost(url, headers, body) { connection ->
            connection.inputStream.bufferedReader().use { reader ->
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isEmpty() || line.startsWith(":")) continue
                    if (!line.startsWith("data:")) continue
                    val payload = line.substring(5).trim()
                    if (payload == "[DONE]") break
                    if (payload.isEmpty()) continue
                    emit(payload)
                }
            }
        }
    }.flowOn(Dispatchers.IO)

    suspend fun getSynonyms(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        word: String,
        lineContext: String,
        limit: Int = 8
    ): List<String> {
        val target = word.trim()
        if (target.isBlank()) return emptyList()
        if (provider != AIProvider.LOCAL && apiKey.isBlank()) {
            throw SetupRequiredException("No API key set. Go to Settings to add your ${provider.displayName} API key.")
        }

        val raw = if (provider == AIProvider.LOCAL) {
            val service = localModelService?.takeIf { it.isLoaded }
                ?: throw SetupRequiredException("No local model loaded. Go to Settings to load a model file.")
            service.generateResponse(buildLocalSynonymsPrompt(target, lineContext, limit), LocalModelService.SYNONYM_TOKENS)
        } else {
            val prompt = buildSynonymsPrompt(target, lineContext, limit)
            callCloudRaw(provider, apiKey, modelId, prompt)
        }
        val synonyms = extractSynonyms(raw, exclude = target).take(limit.coerceAtLeast(0))
        if (provider == AIProvider.LOCAL && synonyms.isEmpty()) {
            throw RuntimeException("Local model returned no valid synonyms. Try again or use a cloud provider.")
        }
        return synonyms
    }

    private fun buildSynonymsPrompt(word: String, lineContext: String, limit: Int): String {
        val contextLine = lineContext.trim().take(240)
        val contextBlock = if (contextLine.isEmpty()) {
            "(no surrounding line)"
        } else {
            contextLine
        }
        return """
You are RhymeAI's word inspector. Given a target word and the lyric line it appears in, return synonyms that could replace the target while preserving meaning, register, and roughly the same syllable count.

Target word: "$word"
Lyric line: "$contextBlock"

Rules:
- Provide up to $limit synonyms.
- No multi-word phrases unless they would naturally read as a single concept.
- No duplicates. No the target word itself.
- Match the tone of the line (slang stays slang, formal stays formal).

Respond ONLY with a JSON object of the form {"synonyms": ["..."]}. No code fences, no commentary.
""".trimIndent()
    }

    internal fun buildLocalSynonymsPrompt(word: String, lineContext: String, limit: Int): String =
        buildLocalSynonymsUserPrompt(word, lineContext, limit)

    private fun centeredLine(line: String, word: String, limit: Int): String {
        if (line.length <= limit) return line
        val index = Regex("(?<![\\p{L}\\p{N}'-])" + Regex.escape(word) + "(?![\\p{L}\\p{N}'-])",
            RegexOption.IGNORE_CASE).find(line)?.range?.first
        val start = index?.let { (it - (limit - word.length) / 2).coerceIn(0, line.length - limit) } ?: 0
        return line.substring(start, start + limit).dropWhile { it.isLowSurrogate() }.dropLastWhile { it.isHighSurrogate() }
    }

    internal fun buildLocalSynonymsUserPrompt(word: String, lineContext: String, limit: Int): String {
        val contextLine = centeredLine(lineContext.trim(), word, 180)
        val contextBlock = if (contextLine.isEmpty()) {
            "(no surrounding line)"
        } else {
            contextLine
        }
        return """
You are RhymeAI's on-device word helper.

Task: give up to $limit single-word replacements for "$word" in this lyric line:
"$contextBlock"

Rules:
- Return only replacement words, one per line.
- No JSON, bullets, numbering, labels, quotes, or commentary.
- Do not include "$word".
- Prefer words with similar tone and syllable count.
""".trimIndent()
    }

    internal fun extractSynonyms(
        raw: String,
        exclude: String,
        dictionary: PronunciationDictionary = PronunciationDictionary.shared
    ): List<String> {
        if (containsMarkupOrControlLeakage(raw)) return emptyList()
        val cleaned = raw.trim()
        if (cleaned.isEmpty()) return emptyList()
        val excludeKey = canonicalWordKey(exclude)
        val tryObject = runCatching {
            val obj = json.parseToJsonElement(cleaned).jsonObject
            obj["synonyms"]?.jsonArray?.mapNotNull { it.jsonPrimitive.content.trim().takeIf(String::isNotEmpty) }
        }.getOrNull()
        val tryArray = if (tryObject == null) runCatching {
            json.decodeFromString<List<String>>(cleaned)
        }.getOrNull() else null
        val candidates = tryObject ?: tryArray ?: cleaned
            .lines()
            .flatMap { it.split(",") }
            .map { line -> line.trim().trim('"', '\'') }
            .filter { it.isNotEmpty() }

        val seen = mutableSetOf<String>()
        return candidates.mapNotNull { candidate ->
            val word = candidate.trim().trim('"', '\'')
            if (!isKnownSingleWord(word, dictionary)) return@mapNotNull null
            val key = canonicalWordKey(word)
            if (key == excludeKey || !seen.add(key)) null else word
        }
    }

    suspend fun getRewrite(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        action: RewriteAction,
        fullLyrics: String,
        selection: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        selectionStart: Int? = null,
        rejectedCandidates: Set<String> = emptySet(),
        useWholeSongContext: Boolean = false
    ): String {
        if (provider != AIProvider.LOCAL && apiKey.isBlank()) {
            throw IllegalStateException("No API key set. Go to Settings to add your ${provider.displayName} API key.")
        }
        if (selection.isBlank()) {
            throw IllegalStateException("Nothing selected to rewrite.")
        }

        return if (provider == AIProvider.LOCAL) {
            callLocalRewrite(
                action = action,
                lyrics = fullLyrics,
                selection = selection,
                currentSection = currentSection,
                selectionStart = selectionStart,
                rejectedCandidates = rejectedCandidates,
                useWholeSongContext = useWholeSongContext
            )
        } else {
            val prompt = buildRewritePrompt(
                action,
                fullLyrics,
                selection,
                currentSection,
                useWholeSongContext
            )
            val raw = callCloudRaw(provider, apiKey, modelId, prompt)
            normalizeCloudRewrite(raw, selection)
                ?: throw RuntimeException("AI did not return a rewrite. Try again.")
        }
    }

    internal fun normalizeCloudRewrite(raw: String, selection: String): String? {
        val normalized = extractRewriteField(raw)?.trim('\r', '\n')?.takeIf { it.isNotBlank() } ?: return null
        return if ("\r\n" in selection) {
            normalized.replace("\r\n", "\n").replace("\n", "\r\n")
        } else {
            normalized
        }
    }

    internal fun buildRewritePrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        useWholeSongContext: Boolean = false
    ): String =
        """
You are an expert songwriter helping the user rewrite a portion of their song.

${if (useWholeSongContext) "Full lyrics for context:" else "Selected passage context:"}
${"\"\"\""}
${if (useWholeSongContext) lyrics else selection}
${"\"\"\""}

The user has selected the following passage from those lyrics. Rewrite ONLY this passage:
${"\"\"\""}
$selection
${"\"\"\""}

Current song section: ${currentSection.displayName}.
${currentSection.promptHint}

Action: ${action.label}
Instruction: ${action.instruction}

Rules:
- Output the rewritten passage only.
- Preserve line breaks where present.
- Do not include the surrounding lyrics, commentary, labels, or markdown.

Respond ONLY with a JSON object of the form {"rewrite": "..."}. No code fences.
""".trimIndent()

    internal fun buildLocalRewritePrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        selectionStart: Int? = null,
        rejectedCandidates: Set<String> = emptySet(),
        useWholeSongContext: Boolean = false,
        lyricLimit: Int = Int.MAX_VALUE
    ): String = buildLocalRewriteUserPrompt(
            action,
            lyrics,
            selection,
            currentSection,
            selectionStart,
            rejectedCandidates,
            useWholeSongContext,
            lyricLimit
        )

    internal fun buildLocalRewriteUserPrompt(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        selectionStart: Int? = null,
        rejectedCandidates: Set<String> = emptySet(),
        useWholeSongContext: Boolean = false,
        lyricLimit: Int = Int.MAX_VALUE
    ): String {
        val lyricContext = limitLyricContext(localRewriteLyricsContext(lyrics, selectionStart, selection, useWholeSongContext), lyricLimit)
        val singleWord = isSingleWordSelection(selection)
        val selectedLine = selectionStart?.takeIf { singleWord }
            ?.let { lyricLineAt(lyrics, it) }
            ?.takeIf { it.isNotBlank() }
            ?.let { if (lyricLimit == Int.MAX_VALUE) it else centeredLine(it, selection, 180) }
        val instructionText = if (singleWord && action == RewriteAction.HARDER_RHYME) {
            "Replace this line-ending word with a stronger, fresher rhyming word that keeps the rhyme sound of \"$selection\" and fits the line's meaning and meter."
        } else action.instruction
        val taskLine = if (singleWord) {
            "Task: replace the selected word with a different word that fits the song."
        } else {
            "Task: rewrite the selected passage from the user's song."
        }
        val originalKey = canonicalWordKey(selection)
        val rejectedKeys = (rewriteRejectKeys(selection, rejectedCandidates) - originalKey).sorted() +
            listOfNotNull(originalKey.takeIf(String::isNotBlank))
        val rejectedRule = if (singleWord && rejectedKeys.isNotEmpty()) {
            "- Do not return any of these rejected words: ${rejectedKeys.joinToString(", ")}."
        } else {
            ""
        }
        val rejectedPassages = rejectedCandidates.filter { it.isNotBlank() && it != selection }.sorted().takeLast(4)
            .map { it.trim().replace(Regex("\\s+"), " ").takeUtf16CodeUnits(96) }
        val passageRule = if (!singleWord && rejectedPassages.isNotEmpty())
            "- Do not repeat any of these rejected rewrites: ${rejectedPassages.joinToString(" | ")}.\n" else ""
        val selectedLineCount = selection.trim().lines().size
        val selectedLineNoun = if (selectedLineCount == 1) "line" else "lines"
        val outputRules = if (singleWord) {
            """
- Return exactly one replacement word.
- The replacement must be different from the selected word.
- Do not return "$selection".
$rejectedRule
- No quotes, no markdown, no labels, no commentary.
""".trimIndent()
        } else {
            """
- Output the rewritten passage only.
- Return exactly $selectedLineCount $selectedLineNoun.
- Preserve line breaks if the selection has multiple lines.
${passageRule}- No quotes, no markdown, no labels, no commentary.
""".trimIndent()
        }
        return """
You are RhymeAI's on-device songwriting assistant.

$taskLine
Current song section: ${currentSection.displayName}.
${currentSection.promptHint}
Action: ${action.label}.
Instruction: $instructionText

Lyrics context:
${"\"\"\""}
$lyricContext
${"\"\"\""}

${selectedLine?.let { "Line containing the selected word:\n\"\"\"\n$it\n\"\"\"\n" }.orEmpty()}
Selected passage to rewrite:
${"\"\"\""}
$selection
${"\"\"\""}

Rules:
$outputRules
""".trimIndent()
    }

    private fun isSingleWordSelection(selection: String): Boolean =
        selection.trim().matches(Regex("[\\p{L}\\p{N}'-]+"))

    private suspend fun callOpenAIRaw(apiKey: String, modelId: String, prompt: String): String {
        val responseText = httpPost(
            url = "https://api.openai.com/v1/chat/completions",
            headers = mapOf(
                "Authorization" to "Bearer $apiKey",
                "Content-Type" to "application/json"
            ),
            body = buildOpenAIChatRequestBody(
                modelId = modelId,
                prompt = prompt,
                temperature = 0.7,
                jsonResponse = true
            ).toString()
        )
        return parseOpenAIMessageContent(responseText).orEmpty()
    }

    private suspend fun callClaudeRaw(apiKey: String, modelId: String, prompt: String): String {
        val responseText = httpPost(
            url = "https://api.anthropic.com/v1/messages",
            headers = mapOf(
                "x-api-key" to apiKey,
                "anthropic-version" to "2023-06-01",
                "Content-Type" to "application/json"
            ),
            body = buildClaudeMessagesRequestBody(modelId, prompt).toString()
        )
        return parseClaudeMessageText(responseText).orEmpty()
    }

    private suspend fun callCloudRaw(
        provider: AIProvider,
        apiKey: String,
        modelId: String,
        prompt: String
    ): String = try {
        when (provider) {
            AIProvider.GEMINI -> generateGeminiText(apiKey, modelId, prompt, responseMimeType = "application/json").orEmpty()
            AIProvider.OPENAI -> callOpenAIRaw(apiKey, modelId, prompt)
            AIProvider.CLAUDE -> callClaudeRaw(apiKey, modelId, prompt)
            AIProvider.LOCAL -> error("unreachable")
        }
    } catch (error: Throwable) {
        throw userFacingProviderException(error)
    }

    private suspend fun callLocalRewrite(
        action: RewriteAction,
        lyrics: String,
        selection: String,
        currentSection: SongSection,
        selectionStart: Int?,
        rejectedCandidates: Set<String>,
        useWholeSongContext: Boolean
    ): String {
        val singleWord = isSingleWordSelection(selection)
        val context = if (singleWord) singleWordRewriteContext(lyrics, selection, selectionStart) else null
        if (action == RewriteAction.HARDER_RHYME && context?.isLineEnding == false) {
            throw RuntimeException("No safe rhyme. Select the line.")
        }
        val service = localModelService
            ?: throw IllegalStateException("No local model loaded. Go to Settings to load a model file.")
        if (!service.isLoaded) {
            throw IllegalStateException("No local model loaded. Go to Settings to load a model file.")
        }

        suspend fun generate(rejected: Set<String>): String {
            val prompts = sequenceOf(Int.MAX_VALUE, 700, 350, 0).map { limit ->
                buildLocalRewritePrompt(action, lyrics, selection, currentSection, selectionStart,
                    rejected, useWholeSongContext, limit)
            }
            val maxTokens = if (singleWord) LocalModelService.WORD_TOKENS else LocalModelService.PASSAGE_TOKENS
            return cleanLocalRewrite(service.streamResponse(prompts, maxTokens).toList().joinToString(""), selection)
        }

        if (!singleWord) {
            val parsed = generate(rejectedCandidates)
            if (parsed.isBlank()) {
                throw RuntimeException("Local model returned no rewrite. Try a different model or use a cloud provider.")
            }
            if (normalizeSuggestionKey(parsed) == normalizeSuggestionKey(selection)) {
                throw RuntimeException("Local model returned the original text unchanged. Try again or use a cloud provider.")
            }
            if (rejectedCandidates.any { normalizeSuggestionKey(parsed) == normalizeSuggestionKey(it) }) {
                throw RuntimeException("Local model repeated a rejected rewrite. Try again or use a cloud provider.")
            }
            return parsed
        }

        val rejectedKeys = rewriteRejectKeys(selection, rejectedCandidates).toMutableSet()
        repeat(LOCAL_REWRITE_ATTEMPTS) {
            val parsed = generate(rejectedKeys)
            val accepted = acceptLocalSingleWordRewrite(parsed, selection, action, context, rejectedKeys)
            if (accepted.isNotBlank()) return accepted
            canonicalWordKey(parsed).takeIf { it.isNotBlank() }?.let { rejectedKeys += it }
        }

        if (action == RewriteAction.HARDER_RHYME) {
            throw RuntimeException("No safe rhyme. Select the line.")
        }
        throw RuntimeException("Local model returned no valid replacement. Try again or use a cloud provider.")
    }

    internal fun acceptLocalSingleWordRewrite(candidate: String, selection: String, action: RewriteAction): String =
        acceptLocalSingleWordRewrite(candidate, selection, action, context = null, rejectedCandidates = emptySet())

    internal fun acceptLocalSingleWordRewrite(
        candidate: String,
        selection: String,
        action: RewriteAction,
        context: SingleWordRewriteContext?,
        rejectedCandidates: Set<String>,
        dictionary: PronunciationDictionary = PronunciationDictionary.shared
    ): String {
        val word = candidate.trim()
        if (!isKnownSingleWord(word, dictionary)) return ""
        val originalKey = canonicalWordKey(selection)
        val candidateKey = canonicalWordKey(word)
        if (
            candidateKey.isEmpty() ||
            candidateKey == originalKey ||
            candidateKey in rewriteRejectKeys(selection, rejectedCandidates)
        ) {
            return ""
        }

        if (action == RewriteAction.HARDER_RHYME) {
            val originalSyllables = ProsodyAnalyzer.analyzeWord(selection, dictionary).syllableCount.coerceAtLeast(1)
            val candidateSyllables = ProsodyAnalyzer.analyzeWord(word, dictionary).syllableCount.coerceAtLeast(1)
            if (candidateSyllables > originalSyllables + 1) return ""
            if (!harderRhymeFitsContext(selection, word, context, dictionary)) return ""
        }

        return word
    }

    internal fun singleWordRewriteContext(
        lyrics: String,
        selection: String,
        selectionStart: Int?
    ): SingleWordRewriteContext? {
        val start = selectionStart ?: return null
        if (start !in 0..lyrics.length) return null
        val lineStart = lyrics.lastIndexOf('\n', start - 1).let { if (it < 0) 0 else it + 1 }
        val lineEnd = lyrics.indexOf('\n', start).let { if (it < 0) lyrics.length else it }
        val line = lyrics.substring(lineStart, lineEnd)
        val relativeStart = start - lineStart
        val relativeEnd = relativeStart + selection.length
        val matches = singleWordPattern.findAll(line).toList()
        val selectedIndex = matches.indexOfFirst { match ->
            val range = match.range
            relativeStart <= range.last + 1 && relativeEnd >= range.first
        }
        if (selectedIndex < 0) return null
        val selectedMatch = matches[selectedIndex]
        val trailing = line.substring(selectedMatch.range.last + 1)
        return SingleWordRewriteContext(
            previousWord = matches.getOrNull(selectedIndex - 1)?.value,
            nextWord = matches.getOrNull(selectedIndex + 1)?.value,
            isLineEnding = trailing.none { it.isLetterOrDigit() }
        )
    }

    private fun harderRhymeFitsContext(
        selection: String,
        candidate: String,
        context: SingleWordRewriteContext?,
        dictionary: PronunciationDictionary
    ): Boolean {
        if (context != null) {
            val originalKey = canonicalWordKey(selection)
            val candidateKey = canonicalWordKey(candidate)
            val previousKey = context.previousWord?.let(::canonicalWordKey).orEmpty()
            val nextKey = context.nextWord?.let(::canonicalWordKey).orEmpty()

            if (!context.isLineEnding) return false
            // Preserve the contextual exclusions already enforced on main and iOS.
            if (originalKey == "make" && nextKey == "believe") return false
            if (previousKey == "phone" && candidateKey in setOf("walls", "falls", "halls")) return false
        }
        return harderRhymeSoundsClose(selection, candidate, dictionary)
    }

    private fun harderRhymeSoundsClose(
        selection: String,
        candidate: String,
        dictionary: PronunciationDictionary
    ): Boolean {
        val originalRhymeKeys = ProsodyAnalyzer.rhymeKeys(selection, maxDepth = 2, dictionary = dictionary).toSet()
        val candidateRhymeKeys = ProsodyAnalyzer.rhymeKeys(candidate, maxDepth = 2, dictionary = dictionary).toSet()
        return originalRhymeKeys.isNotEmpty() &&
            candidateRhymeKeys.isNotEmpty() &&
            originalRhymeKeys.intersect(candidateRhymeKeys).isNotEmpty()
    }

    private fun lyricLineAt(lyrics: String, selectionStart: Int): String {
        val start = selectionStart.coerceIn(0, lyrics.length)
        val lineStart = lyrics.lastIndexOf('\n', start - 1).let { if (it < 0) 0 else it + 1 }
        val lineEnd = lyrics.indexOf('\n', start).let { if (it < 0) lyrics.length else it }
        return lyrics.substring(lineStart, lineEnd).trim()
    }

    private fun rewriteRejectKeys(selection: String, rejectedCandidates: Set<String>): Set<String> =
        (rejectedCandidates + selection)
            .mapNotNull { canonicalWordKey(it).takeIf(String::isNotBlank) }
            .toSet()

    internal fun cleanLocalRewrite(response: String, selection: String? = null): String {
        if (containsMarkupOrControlLeakage(response)) return ""
        val trimmed = stripLocalModelArtifacts(response)
        // If the model still emitted JSON, extract its rewrite field.
        val extracted = extractRewriteField(trimmed)?.let(::stripLocalModelArtifacts) ?: trimmed
        val cleaned = extracted
            .removeSurrounding("\"")
            .removeSurrounding("'")
            .trim()
        val candidate = if (selection != null && isSingleWordSelection(selection)) {
            cleanSingleWordRewrite(cleaned, selection)
        } else {
            cleanRewritePassage(cleaned, selection)
        }
        return if (selection != null && normalizeSuggestionKey(candidate) == normalizeSuggestionKey(selection)) {
            ""
        } else {
            candidate
        }
    }

    private fun cleanRewritePassage(response: String, selection: String?): String {
        val cleaned = stripLocalModelArtifacts(response)
            .lines()
            .map { line ->
                if (line.isBlank()) "" else cleanLocalOutputLine(line, maxLength = 240) ?: return ""
            }
            .joinToString("\n")
            .trim()
        if (cleaned.isBlank()) return ""
        if (localControlMarkerPattern.containsMatchIn(cleaned)) return ""
        return if (selection == null) cleaned else restoreRewriteLineEndings(selection, cleaned).orEmpty()
    }

    private fun restoreRewriteLineEndings(selection: String, rewrite: String): String? {
        val passage = selection.trim()
        val sourceLines = passage.lines()
        val candidateLines = rewrite.lines()
        if (sourceLines.size != candidateLines.size ||
            sourceLines.indices.any { sourceLines[it].isBlank() != candidateLines[it].isBlank() }
        ) return null
        val lineEnding = Regex("\\r\\n|\\r|\\n")
        val originalEndings = lineEnding.findAll(passage).iterator()
        return lineEnding.replace(rewrite) { originalEndings.next().value }
    }

    private fun cleanSingleWordRewrite(response: String, selection: String): String {
        val originalKey = normalizeSuggestionKey(selection)
        val word = response.trim().removeSurrounding("\"").removeSurrounding("'").trim()
        val key = normalizeSuggestionKey(word)
        return word.takeIf {
            isSingleWordSelection(it) &&
                it.length <= 32 &&
                key.isNotEmpty() &&
                key != originalKey
        }.orEmpty()
    }

    private fun extractRewriteField(text: String): String? {
        val cleaned = stripLocalModelArtifacts(text)
            .removePrefix("```json")
            .removePrefix("```")
            .removeSuffix("```")
            .trim()
        if (cleaned.isEmpty()) return null
        return try {
            val obj = json.parseToJsonElement(cleaned).jsonObject
            obj["rewrite"]?.jsonPrimitive?.content
        } catch (_: Exception) {
            null
        }
    }

    /** A repeated first-chorus ending; only changes the badge. */
    private fun isHookRepeat(line: String, constraint: SuggestionRhymeConstraint): Boolean {
        val isChorusRepeat = constraint.sectionRef?.type == SongSection.CHORUS && constraint.sectionRef.ordinal >= 2
        val endWord = RhymeConstraint.lineEndWord(line)
        return isChorusRepeat && endWord.isNotEmpty() && endWord in constraint.chorusEndWords
    }

    internal fun localSuggestionPromptCandidates(build: (Int, Boolean, Int) -> String): Sequence<String> = sequence {
        for (limit in listOf(Int.MAX_VALUE, 700, 350, 0)) yield(build(limit, true, Int.MAX_VALUE))
        yield(build(0, false, Int.MAX_VALUE))
        for (limit in listOf(320, 96, 0)) yield(build(0, false, limit))
    }

    private fun limitLyricContext(context: String, limit: Int): String = when {
        limit == 0 -> ""
        context.length <= limit -> context
        else -> localLyricWindow(context, null, limit, 0)
    }

    internal fun buildLocalPrompt(
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        complexity: RhymeComplexity,
        useWholeSongContext: Boolean,
        constraint: SuggestionRhymeConstraint? = null,
        cursorLine: Int? = null,
        sectionRef: SectionRef? = constraint?.sectionRef,
        lyricLimit: Int = Int.MAX_VALUE,
        includeExcerpt: Boolean = true
    ): String = buildLocalSuggestionUserPrompt(
            theme,
            lyrics,
            targetRhymeLine,
            rhymeType,
            rhymeScheme,
            currentLetter,
            currentSection,
            complexity,
            useWholeSongContext,
            constraint,
            cursorLine,
            sectionRef,
            lyricLimit,
            includeExcerpt
        )

    /**
     * End-word rule for the on-device Rules list, byte-identical to iOS
     * `localEndWordRule`: a list with fewer than six distinct (case-folded) words
     * allows repeats, so a duplicated word never counts twice.
     */
    internal fun localEndWordRule(allowedWords: List<String>?): String = when {
        allowedWords == null -> "- End each line on a different word."
        allowedWords.map { it.lowercase() }.toSet().size >= SUGGESTION_COUNT ->
            "- End each line on a different word from the allowed list."
        else -> "- The allowed list has fewer than six words, so end words may repeat, but the six lines must still be six different ideas."
    }

    internal fun buildLocalSuggestionUserPrompt(
        theme: String,
        lyrics: String,
        targetRhymeLine: String?,
        rhymeType: RhymeType,
        rhymeScheme: String,
        currentLetter: String,
        currentSection: SongSection = SongSection.UNKNOWN,
        complexity: RhymeComplexity,
        useWholeSongContext: Boolean,
        constraint: SuggestionRhymeConstraint? = null,
        cursorLine: Int? = null,
        sectionRef: SectionRef? = constraint?.sectionRef,
        lyricLimit: Int = Int.MAX_VALUE,
        includeExcerpt: Boolean = true
    ): String {
        val rhymeHint = if (targetRhymeLine != null) {
            "End every suggestion with a ${rhymeType.displayName.lowercase()} for: \"$targetRhymeLine\"."
        } else {
            "Start a new rhyme sound for letter \"$currentLetter\"."
        }
        val constraintBlock = constraint?.let { "\n" + constraintInstruction(it) }.orEmpty()
        // Cloud over-generates 2x for the rhyme filter; the on-device model is
        // slow and small, and doubling its output length doubles the chance of
        // malformed output — keep the ask at 6 and let the line filter drop misses.
        val requestCount = SUGGESTION_COUNT
        val songContextInstruction = if (useWholeSongContext) {
            "Use the whole-song context for story arc, recurring images, hook language, speaker perspective, tone, and vocabulary."
        } else {
            "Use the immediate stanza, rhyme target, and theme first."
        }
        val effectiveTheme = if (theme.isNotBlank()) theme.trim() else "Infer from the lyrics."
        val lyricContext = limitLyricContext(localLyricsContext(lyrics, useWholeSongContext, cursorLine), lyricLimit)
        val sectionDirective = buildSectionDirective(sectionRef, lyrics, useWholeSongContext, includeExcerpt)
        val endWordRule = localEndWordRule(constraint?.candidateWords)
        return """
You are RhymeAI's on-device songwriting assistant.

Task: write exactly $requestCount next-line options for the song.
Theme: $effectiveTheme
Rhyme scheme: "$rhymeScheme"; next line is "$currentLetter".
Current song section: ${currentSection.displayName}.
${currentSection.promptHint}
${sectionDirective}$rhymeHint$constraintBlock
$LOCAL_SUGGESTION_INTENT
$songContextInstruction
Complexity: ${complexity.label}. ${complexity.promptHint}

Lyrics context:
${"\"\"\""}
$lyricContext
${"\"\"\""}

Rules:
- Return exactly $requestCount lines.
- One suggestion per line.
- Return only candidate lyric lines.
- Make the six lines six different directions: a different idea, image or angle in each. Do not write the same thought six ways.
$endWordRule
- Write them as raw material in the writer's own voice: match the length, plainness and capitalisation of the lines around it.
- Do not resolve or conclude the song, do not sum it up, and no grand statements.
- Stay inside what the song is already about.
- Do not copy any existing lyric line.
- Do not repeat the same suggestion.
- No numbering, bullets, quotes, markdown, labels, or explanation.
- Do not apologize, explain limitations, or restate the rules.
- Keep each suggestion under 16 words.
""".trimIndent()
    }

    private val listPrefixPattern = Regex("^\\s*(?:[-*]\\s+|\\d+[.)\\-:]\\s*)")
    private val markerOnlyPattern = Regex(
        pattern = "^\\s*(?:_?response>|_?output>|_?model_response>|assistant_response>|model_response>|<?/?(?:start|end)_?(?:of_?)?turn>?\\w*|<[^>]+>|>|user|model|assistant)\\s*$",
        option = RegexOption.IGNORE_CASE
    )
    private val markerPrefixPattern = Regex(
        pattern = "^\\s*(?:_?response>|_?output>|_?model_response>|assistant_response>|model_response>|assistant:|model:|user:|<?/?(?:start|end)_?(?:of_?)?turn>?\\w*)\\s*",
        option = RegexOption.IGNORE_CASE
    )
    private val modelPayloadPrefixPattern = Regex(
        pattern = ".*(?:<start_?(?:of_?)?turn>\\s*model|start_?(?:of_?)?turn>\\s*model|_?model_response>|assistant_response>|model_response>)\\s*",
        options = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    )
    // Turn markers are plain text to the gemma-4 tokenizer, so the model spells
    // them out and a sampling derailment can glue a mutated or truncated marker
    // (e.g. "<end_turn>", "<end_") to the end of an otherwise good line. Strip
    // those instead of rejecting the lyric.
    private val trailingControlMarkerPattern = Regex(
        pattern = "(?:\\s*<?/?(?:start|end)_?(?:of_?)?turn>?)+\\s*$|\\s*<[a-z_/]{0,16}$",
        option = RegexOption.IGNORE_CASE
    )
    private val localControlMarkerPattern = Regex(
        pattern = "<?/?(?:start|end)_?(?:of_?)?turn>?\\w*|_?response>|_?model_response>|assistant_response>|model_response>",
        option = RegexOption.IGNORE_CASE
    )
    private val markupOrControlLeakagePattern = Regex(
        pattern = "```|<[^>\\n]+>|(?:^|\\s)<?/?(?:start|end)_?(?:of_?)?turn>?|(?:^|\\s)(?:assistant|model|user)(?:_response)?>|<[a-z_/]{0,16}$",
        options = setOf(RegexOption.IGNORE_CASE, RegexOption.MULTILINE)
    )
    // Phrases that can begin real lyrics (`Do not`, `Sure `, `Here are`, `I can't`) require
    // assistant-preamble context so real lyric lines are not stripped. Aligned with Apple AIService.
    private val promptEchoPattern = Regex(
        pattern = "^(?:task:|theme:|rhyme scheme:|lyrics context:|rules:|return exactly|return only|one suggestion|no numbering|do not (?:number|include|repeat|add|use|output|explain|write|mention|return|resolve|copy|apologize)\\b|keep each|you are rhymeai|sure(?:,|\\s+here\\b)|here are (?:(?:\\d+|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|some|a few|my|your)\\b|.*:\\s*$)|i can(?:not|['’]t) (?:(?:help|do that|assist|fulfill|provide|generate|write|comply|complete)\\b|.*:\\s*$)|as an ai)",
        option = RegexOption.IGNORE_CASE
    )
    private val normalizedLinePattern = Regex("[^a-z0-9]+")
    private val singleWordPattern = Regex("[\\p{L}\\p{N}'-]+")

    private suspend fun httpPost(url: String, headers: Map<String, String>, body: String): String =
        withContext(Dispatchers.IO) {
            withPost(url, headers, body) { connection ->
                connection.inputStream.bufferedReader().use { it.readText() }
            }
        }

    private suspend inline fun <T> withPost(
        url: String,
        headers: Map<String, String>,
        body: String,
        read: (HttpURLConnection) -> T
    ): T {
        val context = currentCoroutineContext()
        val connection = openConnection(url)
        // A blocked read keeps the caller's job from completing. A child with no work of
        // its own completes immediately on cancellation and can disconnect that read.
        val lifetime = Job(context.job)
        lifetime.invokeOnCompletion { runCatching { connection.disconnect() } }
        try {
            context.ensureActive()
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.connectTimeout = 30000
            connection.readTimeout = 60000
            headers.forEach { (k, v) -> connection.setRequestProperty(k, v) }
            OutputStreamWriter(connection.outputStream, "UTF-8").use { it.write(body) }

            val code = connection.responseCode
            if (code !in 200..299) {
                // Never surface provider payloads or let a missing/broken error body mask the status.
                runCatching { connection.errorStream?.close() }
                throw ProviderStatusException(code)
            }
            return read(connection)
        } finally {
            lifetime.complete()
            context.ensureActive()
        }
    }

    /**
     * Keeps long songs inside the on-device context window without dropping the
     * stanza being written. `cursorLine` is the editor line the cursor is on
     * (`NextLinePlacement.cursorLineIndex`); null means the last line.
     */
    internal fun localLyricsContext(lyrics: String, useWholeSongContext: Boolean, cursorLine: Int? = null): String {
        val lines = lyrics.split('\n')
        val c = (cursorLine ?: lines.lastIndex).coerceIn(lines.indices)
        val start = if (useWholeSongContext) 0 else stanzaStart(lines, c)
        val prefix = lines.subList(start, c + 1).joinToString("\n")
        val head = if (useWholeSongContext) LOCAL_WHOLE_SONG_HEAD_CHARS else 0
        val budget = if (useWholeSongContext) head + LOCAL_WHOLE_SONG_TAIL_CHARS else LOCAL_RECENT_CONTEXT_CHARS
        return localLyricWindow(prefix, c - start, budget, head)
    }

    private fun stanzaStart(lines: List<String>, cursor: Int): Int {
        for (i in cursor downTo 0) {
            if (i < cursor && lines[i].isBlank()) return i + 1
            if (SectionMap.headerTitle(lines[i]) != null) return i
        }
        return 0
    }

    internal fun localRewriteLyricsContext(
        lyrics: String, selectionStart: Int?, selection: String, useWholeSongContext: Boolean
    ): String {
        val endLine = selectionStart?.let { start ->
            lyrics.take(start.coerceIn(0, lyrics.length)).count { it == '\n' } +
                selection.trimEnd('\r', '\n').count { it == '\n' }
        }
        return localLyricsContext(lyrics, useWholeSongContext, endLine)
    }

    internal fun localLyricWindow(lyrics: String, cursorLine: Int?, budget: Int, headBudget: Int): String {
        val allLines = lyrics.split('\n')
        val c = (cursorLine ?: allLines.lastIndex).coerceIn(allLines.indices)
        val lines = allLines.subList(0, c + 1)
        val prefix = lines.joinToString("\n").trim()
        if (prefix.length <= budget) return prefix
        val lineBudget = (budget - 2 * (LOCAL_TRIM_MARKER.length + 1)).coerceAtLeast(1)
        fun cost(i: Int) = lines[i].length + 1
        fun costFrom(start: Int) = (start..c).sumOf { cost(it) }

        var lo = stanzaStart(lines, c)
        if (costFrom(lo) > lineBudget) lo = maxOf(c - 1, 0)
        if (costFrom(lo) > lineBudget) lo = c
        if (cost(c) > lineBudget) {
            val cut = lines[c].takeLast(lineBudget - 1).dropWhile { it.isLowSurrogate() }
            return "$LOCAL_TRIM_MARKER\n$cut".trim()
        }
        var used = costFrom(lo)
        var headCount = 0
        var headUsed = 0
        while (headCount < lo && headUsed + cost(headCount) <= headBudget && used + cost(headCount) <= lineBudget) {
            headUsed += cost(headCount)
            used += cost(headCount)
            headCount++
        }
        while (lo > headCount && used + cost(lo - 1) <= lineBudget) {
            lo--
            used += cost(lo)
        }
        val out = lines.take(headCount).toMutableList()
        if ((headCount until lo).any { lines[it].isNotBlank() }) out += LOCAL_TRIM_MARKER
        out += lines.subList(lo, c + 1)
        return out.joinToString("\n").trim()
    }

    private fun cleanLocalSuggestionLine(line: String): String? {
        if (containsMarkupOrControlLeakage(line)) return null
        var cleaned = stripLocalModelArtifacts(line)
            .removePrefix("```json")
            .removePrefix("```")
            .removeSuffix("```")
            .trim()

        if (cleaned.isBlank() || markerOnlyPattern.matches(cleaned)) return null

        cleaned = cleanLocalOutputLine(cleaned, maxLength = 140) ?: return null
        cleaned = trailingControlMarkerPattern.replace(cleaned, "").trim()

        if (cleaned.isBlank()) return null
        if (markerOnlyPattern.matches(cleaned)) return null
        if (promptEchoPattern.containsMatchIn(cleaned)) return null
        if (localControlMarkerPattern.containsMatchIn(cleaned)) return null
        if (cleaned.length > 140) return null

        return cleaned
    }

    private fun cleanLocalOutputLine(line: String, maxLength: Int): String? {
        val cleaned = stripLocalModelArtifacts(line)
            .let { markerPrefixPattern.replace(it, "") }
            .let { listPrefixPattern.replace(it, "") }
            .trim()
            .removeSurrounding("\"")
            .removeSurrounding("'")
            .trim()

        if (cleaned.isBlank()) return null
        if (markerOnlyPattern.matches(cleaned)) return null
        if (promptEchoPattern.containsMatchIn(cleaned)) return null
        if (localControlMarkerPattern.containsMatchIn(cleaned)) return null
        if (cleaned.length > maxLength) return null
        return cleaned
    }

    private fun stripLocalModelArtifacts(text: String): String {
        return text
            .trim()
            .let { modelPayloadPrefixPattern.replace(it, "") }
            .substringBefore("<end_of_turn>")
            .substringBefore("end_of_turn>")
            .let { localControlMarkerPattern.replace(it, "") }
            .lines()
            .filterNot { line ->
                val trimmed = line.trim()
                trimmed.equals("```json", ignoreCase = true) || trimmed == "```" || markerOnlyPattern.matches(trimmed)
            }
            .joinToString("\n")
            .trim()
            .removePrefix("```json")
            .removePrefix("```")
            .removeSuffix("```")
            .trim()
    }

    private fun normalizeSuggestionKey(text: String): String =
        normalizedLinePattern.replace(text.lowercase().trim(), "")

    private fun canonicalWordKey(text: String): String = normalizeSuggestionKey(text)

    private fun isKnownSingleWord(
        word: String,
        dictionary: PronunciationDictionary = PronunciationDictionary.shared
    ): Boolean {
        val key = word.trim().lowercase()
        return word.length <= 32 &&
            isSingleWordSelection(word) &&
            key.isNotEmpty() &&
            key == ProsodyAnalyzer.normalizeWord(word) &&
            dictionary.pronunciations(key).isNotEmpty()
    }

    private fun containsMarkupOrControlLeakage(text: String): Boolean =
        markupOrControlLeakagePattern.containsMatchIn(text)
}
