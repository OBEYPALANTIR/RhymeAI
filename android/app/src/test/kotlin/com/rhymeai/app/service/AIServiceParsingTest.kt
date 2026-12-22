package com.rhymeai.app.service

import com.rhymeai.app.SuggestedLine
import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.util.PronunciationDictionary
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertContains
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AIServiceParsingTest {
    @Test
    fun claudeErrorsBeforeTheSuggestionCapFailTheStream() = runBlocking<Unit> {
        val payload = """{"type":"content_block_delta","delta":{"text":"We bend like branches\nLight from the kitchen\n"}}"""
        val failure = """{"type":"error","error":{"type":"overloaded_error","message":"private provider detail"}}"""
        val received = mutableListOf<SuggestedLine>()
        val error = assertFailsWith<IllegalStateException> {
            AIService().claudeSuggestionsFromPayloads(flowOf(payload, failure)).toList(received)
        }
        assertEquals(2, received.size)
        assertEquals("Claude could not finish the response. Try again.", error.message)
    }

    @Test
    fun claudeRateLimitMidStreamMapsToRateLimitMessage() = runBlocking<Unit> {
        val failure = """{"type":"error","error":{"type":"rate_limit_error","message":"private rate detail"}}"""
        val error = assertFailsWith<RuntimeException> {
            AIService().claudeSuggestionsFromPayloads(flowOf(failure)).toList()
        }
        assertEquals("Provider rate limit reached — wait a moment and retry.", error.message)
    }

    @Test
    fun suggestionStreamDropsAssistantPreamblesWithoutDroppingRealLyricOpeners() {
        val raw = """
            Sure, here you go
            Sure here you go
            Here are six lines
            Here are three suggestions:
            Here are my suggestions:
            Here are twelve lines
            Here are the next-line suggestions:
            I can't help with that
            I can’t help with that
            I can't know the exact melody, but:
            I cannot do that
            As an AI, I write
            Return only the lines
            Do not number them
            Do not resolve or conclude the song, do not sum it up, and no grand statements.
            Do not copy any existing lyric line.
            Do not apologize, explain limitations, or restate the rules.
            I can't let go of yesterday
            I cannot sleep tonight
            Do not fade away
            Sure as the sun will rise
            Here are scars we carry
            Sure! Here they are
        """.trimIndent()

        assertEquals(
            listOf(
                "I can't let go of yesterday",
                "I cannot sleep tonight",
                "Do not fade away",
                "Sure as the sun will rise",
                "Here are scars we carry",
                "Sure! Here they are"
            ),
            streamedLines(raw)
        )
    }

    private val dictionary = PronunciationDictionary.fromLines(
        sequenceOf(
            "glow\tG L OW1",
            "gleam\tG L IY1 M",
            "shine\tSH AY1 N",
            "radiance\tR EY1 D IY0 AH0 N S",
            "real\tR IY1 L",
            "feel\tF IY1 L",
            "reality\tR IY0 AE1 L AH0 T IY0",
            "calls\tK AO1 L Z",
            "walls\tW AO1 L Z",
            "make\tM EY1 K",
            "deceive\tD IH0 S IY1 V",
            "feeds\tF IY1 D Z",
            "streams\tS T R IY1 M Z"
        )
    )

    private fun streamedLines(raw: String): List<String> = runBlocking {
        val service = AIService()
        flow<SuggestedLine> { with(service) { emitLinesFromTokens(flowOf(raw)) } }.toList().map { it.text }
    }

    @Test
    fun suggestionStreamSanitizesProviderLineResponses() {
        val raw = """
            1. "Yellow lights keep pulling me home"
            * Yellow lights keep pulling me home
            - Static in the choir of the road
            model_response>
            You are RhymeAI's on-device songwriting assistant.
            2) I trade the dark for a borrowed glow
        """.trimIndent()

        assertEquals(
            listOf(
                "Yellow lights keep pulling me home",
                "Static in the choir of the road",
                "I trade the dark for a borrowed glow"
            ),
            streamedLines(raw)
        )
    }

    @Test
    fun suggestionStreamDropsLocalModelChatterForCloudCompatibility() {
        val raw = """
            Sure, here are six options:
            Here are the next-line suggestions:
            I can't know the exact melody, but:
            start_of_turn>
            - Static in the choir of the road
            - I trade the dark for a borrowed glow
        """.trimIndent()

        assertEquals(
            listOf("Static in the choir of the road", "I trade the dark for a borrowed glow"),
            streamedLines(raw)
        )
    }

    @Test
    fun localSuggestionBoundaryRequiresThreeDistinctCompleteLines() = runBlocking {
        val service = AIService()
        val valid = (1..6).joinToString("\n") { "Original lyric option $it" }

        assertEquals(
            (1..6).map { "Original lyric option $it" },
            service.validatedLocalSuggestionStream({ flowOf(valid) }, lyrics = "Existing lyric").toList().map { it.text }
        )
        assertEquals(
            listOf("One", "Two", "Five"),
            service.validatedLocalSuggestionStream({ flowOf("One\nTwo\nTwo\nExisting lyric\nFive") }, lyrics = "Existing lyric")
                .toList().map { it.text }
        )

        val error = assertFailsWith<RuntimeException> {
            service.validatedLocalSuggestionStream(
                { flowOf("One\nTwo\nTwo\nExisting lyric") },
                lyrics = "Existing lyric"
            ).toList()
        }
        assertEquals("Local model returned an incomplete response. Try again or use a cloud provider.", error.message)
    }

    @Test
    fun localSuggestionBoundaryStreamsOnlyCompleteValidatedLines() = runBlocking {
        val lines = AIService().validatedLocalSuggestionStream(
            { flowOf("First line\nSecond", " line\nThird line\nFourth line\nFifth line\nSixth line") },
            lyrics = ""
        ).toList().map { it.text }

        assertEquals(
            listOf("First line", "Second line", "Third line", "Fourth line", "Fifth line", "Sixth line"),
            lines
        )
    }

    @Test
    fun localSuggestionBoundaryRejectsMarkupBeforeCleanup() = runBlocking {
        val error = assertFailsWith<RuntimeException> {
            AIService().validatedLocalSuggestionStream(
                { flowOf("<start_of_turn>model\nOne\nTwo\nThree\nFour\nFive\nSix") },
                lyrics = ""
            ).toList()
        }
        assertEquals("Local model returned an incomplete response. Try again or use a cloud provider.", error.message)
    }

    @Test
    fun passageRewritePreservesLineStructureAndRejectsLeakageOrUnchangedText() {
        val service = AIService()
        val selection = "First source line\n\nSecond source line"

        assertEquals(
            "First changed line\n\nSecond changed line",
            service.cleanLocalRewrite("First changed line\n\nSecond changed line", selection)
        )
        assertTrue(service.cleanLocalRewrite("Only one line", selection).isBlank())
        assertTrue(service.cleanLocalRewrite("First changed line\nSecond changed line\nThird line", selection).isBlank())
        assertTrue(service.cleanLocalRewrite(selection, selection).isBlank())
        assertTrue(service.cleanLocalRewrite("<end_of_turn>\nFirst changed line\n\nSecond changed line", selection).isBlank())
    }

    @Test
    fun rewritePromptAndValidatorUseTheSameInnerPassageForLfAndCrlf() {
        val service = AIService()
        for (newline in listOf("\n", "\r\n")) {
            val selection = "${newline}First source line$newline${newline}Second source line$newline"
            val prompt = service.buildLocalRewriteUserPrompt(RewriteAction.REPHRASE, selection, selection)
            assertContains(prompt, "Return exactly 3 lines.")
            assertEquals(
                "First changed line$newline${newline}Second changed line",
                service.cleanLocalRewrite("First changed line\n\nSecond changed line", selection)
            )
            assertEquals("", service.cleanLocalRewrite("First changed line${newline}Second changed line", selection))
        }
        val paddedSelection = "   \nFirst source line\n   "
        assertContains(
            service.buildLocalRewriteUserPrompt(RewriteAction.REPHRASE, paddedSelection, paddedSelection),
            "Return exactly 1 line."
        )
        assertEquals("First changed line", service.cleanLocalRewrite("First changed line", paddedSelection))
    }

    @Test
    fun cloudRewriteAcceptsDifferentLineCountAndPreservesCrlf() {
        val service = AIService()
        assertEquals(
            "Single concise line",
            service.normalizeCloudRewrite("""{"rewrite":"Single concise line"}""", "First line\nSecond line")
        )
        assertEquals(
            "Line one\r\nLine two\r\nLine three",
            service.normalizeCloudRewrite(
                """{"rewrite":"Line one\nLine two\nLine three\n"}""",
                "Original one\r\nOriginal two"
            )
        )
    }

    @Test
    fun localRewriteCleanerAcceptsPlainOrJsonAndRejectsTurnMarkers() {
        val service = AIService()

        assertEquals(
            "Where we swear we're free",
            service.cleanLocalRewrite("Where we swear we're free", selection = "Where we claim to be free")
        )
        assertEquals(
            "Cold corporate walls still listen",
            service.cleanLocalRewrite(
                """{"rewrite":"Cold corporate walls still listen"}""",
                selection = "Cold corporate walls"
            )
        )
        assertTrue(
            service.cleanLocalRewrite(
                "<start_of_turn>model\nWhere we swear we're free\n<end_of_turn>",
                selection = "Where we claim to be free"
            ).isBlank()
        )
    }

    @Test
    fun singleWordBoundaryRejectsLabelsMarkupLossySpellingsAndExclusions() {
        val service = AIService()

        assertEquals("gleam", service.cleanLocalRewrite("gleam", selection = "glow"))
        assertTrue(service.cleanLocalRewrite("Replacement: gleam", selection = "glow").isBlank())
        assertTrue(service.cleanLocalRewrite("<b>gleam</b>", selection = "glow").isBlank())
        listOf("g-l-e-a-m", "Gleam").forEach { candidate ->
            assertTrue(
                service.acceptLocalSingleWordRewrite(
                    candidate = candidate,
                    selection = "glow",
                    action = RewriteAction.REPHRASE,
                    context = null,
                    rejectedCandidates = setOf("gleam"),
                    dictionary = dictionary
                ).isBlank()
            )
        }
    }

    @Test
    fun harderRhymeRequiresLineEndingKnownWordAndRhymeFit() {
        val service = AIService()

        assertEquals(
            "feel",
            service.acceptLocalSingleWordRewrite(
                candidate = "feel",
                selection = "real",
                action = RewriteAction.HARDER_RHYME,
                context = service.singleWordRewriteContext("What is real", "real", 8),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            )
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "reality",
                selection = "real",
                action = RewriteAction.HARDER_RHYME,
                context = service.singleWordRewriteContext("What is real", "real", 8),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            ).isBlank()
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "feel",
                selection = "real",
                action = RewriteAction.HARDER_RHYME,
                context = service.singleWordRewriteContext("The real thing", "real", 4),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            ).isBlank()
        )
    }

    @Test
    fun harderRhymePreservesMainContextRejectionsAndValidRetry() {
        val service = AIService()
        fun context(line: String, word: String) =
            service.singleWordRewriteContext(line, word, line.indexOf(word))

        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "walls",
                selection = "calls",
                action = RewriteAction.HARDER_RHYME,
                context = context("Birds chirping in phone calls", "calls"),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            ).isBlank()
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "deceive",
                selection = "make",
                action = RewriteAction.HARDER_RHYME,
                context = context("In the land of make believe", "make"),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            ).isBlank()
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "streams",
                selection = "feeds",
                action = RewriteAction.HARDER_RHYME,
                context = context("Personalized social feeds", "feeds"),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            ).isBlank()
        )
        val validContext = context("Cold corporate calls", "calls")
        assertEquals(
            "walls",
            service.acceptLocalSingleWordRewrite(
                candidate = "walls",
                selection = "calls",
                action = RewriteAction.HARDER_RHYME,
                context = validContext,
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            )
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "walls",
                selection = "calls",
                action = RewriteAction.HARDER_RHYME,
                context = validContext,
                rejectedCandidates = setOf("WALLS"),
                dictionary = dictionary
            ).isBlank()
        )
    }

    @Test
    fun localSingleWordValidatorRejectsPreviousPreviewOnRedo() {
        val service = AIService()

        assertEquals(
            "feel",
            service.acceptLocalSingleWordRewrite(
                candidate = "feel",
                selection = "real",
                action = RewriteAction.HARDER_RHYME,
                context = service.singleWordRewriteContext("What is real", "real", 8),
                rejectedCandidates = emptySet(),
                dictionary = dictionary
            )
        )
        assertTrue(
            service.acceptLocalSingleWordRewrite(
                candidate = "feel",
                selection = "real",
                action = RewriteAction.HARDER_RHYME,
                context = service.singleWordRewriteContext("What is real", "real", 8),
                rejectedCandidates = setOf("FEEL"),
                dictionary = dictionary
            ).isBlank()
        )
    }

    @Test
    fun synonymBoundaryAllowsKnownWordsAndBlocksAdversaries() {
        val service = AIService()

        assertEquals(
            listOf("gleam", "shine", "radiance"),
            service.extractSynonyms("gleam, shine, glow, radiance", exclude = "glow", dictionary = dictionary)
        )
        assertEquals(
            emptyList(),
            service.extractSynonyms("g-l-e-a-m, a-skew, GLOW", exclude = "glow", dictionary = dictionary)
        )
        assertEquals(
            emptyList(),
            service.extractSynonyms("<start_of_turn>model\ngleam", exclude = "glow", dictionary = dictionary)
        )
    }

    @Test
    fun localSynonymPromptAsksForPlainWordsInsteadOfJson() {
        val prompt = AIService().buildLocalSynonymsPrompt(
            word = "glow",
            lineContext = "Static in the dashboard glow",
            limit = 6
        )

        assertFalse(prompt.contains("<start_of_turn>"))
        assertFalse(prompt.contains("<|turn>"))
        assertContains(prompt, "Return only replacement words")
        assertContains(prompt, "one per line")
        assertContains(prompt, "No JSON")
    }
}
