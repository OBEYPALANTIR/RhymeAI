package com.rhymeai.app.service

import com.rhymeai.app.data.model.RewriteAction
import com.rhymeai.app.data.model.RhymeComplexity
import com.rhymeai.app.data.model.RhymeType
import com.rhymeai.app.data.model.SongSection
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.runBlocking
import java.io.IOException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import kotlin.test.Test
import kotlin.test.assertContains
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class AIServiceFailureTest {
    private open class Connection(private val status: Int) : HttpURLConnection(URL("https://example.invalid")) {
        override fun connect() = Unit
        override fun disconnect() = Unit
        override fun usingProxy() = false
        override fun getOutputStream() = ByteArrayOutputStream()
        override fun getResponseCode() = status
        override fun getErrorStream(): InputStream? = null
    }

    private suspend fun AIService.request(provider: AIProvider, stream: Boolean) {
        val model = AIModel.modelsForProvider(provider).first().id
        if (stream) {
            streamSuggestions(
                provider, "test", model, theme = "", lyrics = "one line", targetRhymeLine = null,
                rhymeType = RhymeType.PERFECT, rhymeScheme = "AABB", currentLetter = "A",
                currentSection = SongSection.UNKNOWN, complexity = RhymeComplexity.MODERATE,
                useWholeSongContext = false
            ).toList()
        } else {
            getSynonyms(provider, "test", model, "line", "one line")
        }
    }

    @Test
    fun bothHttpProvidersRedactTransportFailuresAndPreserveBodylessStatuses() = runBlocking {
        for (provider in listOf(AIProvider.OPENAI, AIProvider.CLAUDE)) {
            for (stream in listOf(false, true)) {
                val failed = AIService { throw IOException("private request details") }
                val error = assertFailsWith<RuntimeException> { failed.request(provider, stream) }
                assertEquals("Provider request failed — check your connection and try again.", error.message)
                for (status in listOf(401, 429)) {
                    val service = AIService { Connection(status) }
                    val rejected = assertFailsWith<RuntimeException> { service.request(provider, stream) }
                    assertEquals(service.userFacingStatusMessageForStatus(status), rejected.message)
                }
            }
        }
    }

    @Test
    fun cancellingEitherPostDisconnectsWhileTheReadIsStillBlocked() = runBlocking {
        for (stream in listOf(false, true)) {
            val reading = CompletableDeferred<Unit>()
            val disconnected = CountDownLatch(1)
            val service = AIService {
                object : Connection(200) {
                    override fun getInputStream() = object : InputStream() {
                        override fun read(): Int {
                            reading.complete(Unit)
                            disconnected.await(10, TimeUnit.SECONDS)
                            throw IOException("socket closed")
                        }
                    }
                    override fun disconnect() = disconnected.countDown()
                }
            }
            val request = launch { service.request(AIProvider.OPENAI, stream) }
            try {
                withTimeout(3000) {
                    reading.await()
                    request.cancelAndJoin()
                }
                assertTrue(request.isCancelled)
                assertEquals(0L, disconnected.count)
            } finally {
                disconnected.countDown()
            }
        }
    }

    @Test
    fun claudeMidStreamErrorPreservesDedicatedMessageThroughStreamSuggestions() = runBlocking {
        val sse = buildString {
            append("data: {\"type\":\"content_block_delta\",\"delta\":{\"text\":\"We bend like branches\\n\"}}\n\n")
            append("data: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"private provider detail\"}}\n\n")
        }
        val service = AIService {
            object : Connection(200) {
                override fun getInputStream(): InputStream = sse.byteInputStream(Charsets.UTF_8)
            }
        }
        val error = assertFailsWith<IllegalStateException> {
            service.request(AIProvider.CLAUDE, stream = true)
        }
        assertEquals("Claude could not finish the response. Try again.", error.message)
    }


    @Test
    fun cloudStreamSurfacesNoKeyBeforeNetworkWork() = runBlocking {
        val error = assertFailsWith<IllegalStateException> {
            AIService().streamSuggestions(
                provider = AIProvider.GEMINI,
                apiKey = "",
                modelId = AIModel.DEFAULT.id,
                theme = "",
                lyrics = "one line",
                targetRhymeLine = null,
                rhymeType = RhymeType.PERFECT,
                rhymeScheme = "AABB",
                currentLetter = "A",
                currentSection = SongSection.UNKNOWN,
                complexity = RhymeComplexity.MODERATE,
                useWholeSongContext = false
            ).toList()
        }

        assertEquals("No API key set. Go to Settings to add your Gemini API key.", error.message)
    }

    @Test
    fun cloudRewriteAndSynonymsSurfaceNoKeyBeforeNetworkWork() = runBlocking {
        val service = AIService()

        val rewriteError = assertFailsWith<IllegalStateException> {
            service.getRewrite(
                provider = AIProvider.GEMINI,
                apiKey = "",
                modelId = AIModel.DEFAULT.id,
                action = RewriteAction.REPHRASE,
                fullLyrics = "one line",
                selection = "one line",
                currentSection = SongSection.UNKNOWN
            )
        }
        val synonymsError = assertFailsWith<IllegalStateException> {
            service.getSynonyms(
                provider = AIProvider.GEMINI,
                apiKey = "",
                modelId = AIModel.DEFAULT.id,
                word = "line",
                lineContext = "one line"
            )
        }

        assertContains(rewriteError.message.orEmpty(), "No API key set")
        assertContains(synonymsError.message.orEmpty(), "No API key set")
    }

    @Test
    fun localProviderSurfacesNoModelInsteadOfApiKeyError() = runBlocking {
        val service = AIService()

        val streamError = assertFailsWith<IllegalStateException> {
            service.streamSuggestions(
                provider = AIProvider.LOCAL,
                apiKey = "",
                modelId = AIModel.LOCAL_MODEL.id,
                theme = "",
                lyrics = "one line",
                targetRhymeLine = null,
                rhymeType = RhymeType.PERFECT,
                rhymeScheme = "AABB",
                currentLetter = "A",
                currentSection = SongSection.UNKNOWN,
                complexity = RhymeComplexity.MODERATE,
                useWholeSongContext = false
            ).toList()
        }
        val rewriteError = assertFailsWith<IllegalStateException> {
            service.getRewrite(
                provider = AIProvider.LOCAL,
                apiKey = "",
                modelId = AIModel.LOCAL_MODEL.id,
                action = RewriteAction.REPHRASE,
                fullLyrics = "one line",
                selection = "one line",
                currentSection = SongSection.UNKNOWN
            )
        }
        val synonymsError = assertFailsWith<IllegalStateException> {
            service.getSynonyms(
                provider = AIProvider.LOCAL,
                apiKey = "",
                modelId = AIModel.LOCAL_MODEL.id,
                word = "line",
                lineContext = "one line"
            )
        }

        val expected = "No local model loaded. Go to Settings to load a model file."
        assertEquals(expected, streamError.message)
        assertEquals(expected, rewriteError.message)
        assertEquals(expected, synonymsError.message)
    }

    @Test
    fun providerStatusMessagesAreUserFacing() {
        val service = AIService()

        assertEquals(
            "Provider rejected the request — check your API key in Settings.",
            service.userFacingStatusMessageForStatus(401)
        )
        assertEquals(
            "Provider could not find the requested model — pick another in Settings.",
            service.userFacingStatusMessageForStatus(404)
        )
        assertEquals(
            "Provider rate limit reached — wait a moment and retry.",
            service.userFacingStatusMessageForStatus(429)
        )
        assertEquals(
            "Provider service error — try again shortly.",
            service.userFacingStatusMessageForStatus(503)
        )
    }

    @Test
    fun providerNetworkErrorsAreUserFacing() {
        val service = AIService()

        assertEquals(
            "Provider request failed — check your connection and try again.",
            service.userFacingProviderMessageForError(SocketTimeoutException("timeout"))
        )
        assertEquals(
            "Provider request failed — check your connection and try again.",
            service.userFacingProviderMessageForError(UnknownHostException())
        )
        assertEquals(
            "Provider request failed — check your connection and try again.",
            service.userFacingProviderMessageForError(RuntimeException("wrapped", IOException("network down")))
        )
    }

    @Test
    fun blockedProviderResponsesAreUserFacing() {
        val service = AIService()

        assertEquals(
            "Provider blocked the response for safety. Try adjusting the lyric or prompt.",
            service.userFacingProviderMessageForError(RuntimeException("finishReason=SAFETY response blocked"))
        )
    }
}
