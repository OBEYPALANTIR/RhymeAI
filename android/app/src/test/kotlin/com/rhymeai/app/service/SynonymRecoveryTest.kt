package com.rhymeai.app.service

import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/** The Word Inspector's synonym recovery: setup problems open Settings, anything else retries (iOS `SynonymResultPresentation`). */
class SynonymRecoveryTest {
    private fun failure(provider: AIProvider, apiKey: String = "") = assertFailsWith<AIService.SetupRequiredException> {
        runBlocking {
            AIService().getSynonyms(
                provider = provider,
                apiKey = apiKey,
                modelId = AIModel.modelsForProvider(provider).first().id,
                word = "night",
                lineContext = "the night is young"
            )
        }
    }

    @Test
    fun aMissingCloudApiKeyOffersSettings() {
        val error = failure(AIProvider.GEMINI)
        assertEquals(SynonymRecoveryAction.OPEN_SETTINGS, SynonymRecovery.actionFor(error))
        assertEquals("No API key set. Go to Settings to add your Gemini API key.", error.message)
    }

    @Test
    fun aMissingLocalModelOffersSettings() {
        val error = failure(AIProvider.LOCAL)
        assertEquals(SynonymRecoveryAction.OPEN_SETTINGS, SynonymRecovery.actionFor(error))
    }

    @Test
    fun otherFailuresOfferRetry() {
        assertEquals(SynonymRecoveryAction.RETRY, SynonymRecovery.actionFor(RuntimeException("Provider request failed")))
        assertEquals(SynonymRecoveryAction.RETRY, SynonymRecovery.actionFor(IllegalStateException("No safe synonyms")))
    }
}
