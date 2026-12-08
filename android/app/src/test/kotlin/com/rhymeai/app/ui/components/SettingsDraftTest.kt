package com.rhymeai.app.ui.components

import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SettingsDraftTest {
    @Test
    fun `only staged provider model or key changes require confirmation`() {
        assertFalse(pending())
        assertFalse(pending(keyDrafts = listOf("", "  ")))
        assertTrue(pending(provider = AIProvider.OPENAI))
        assertTrue(pending(model = AIModel.GEMINI_31_PRO))
        assertTrue(pending(keyDrafts = listOf("", "replacement", "")))
        assertTrue(pending(removals = setOf(AIProvider.CLAUDE)))
    }

    @Test
    fun `local model install clears staged provider and model without dropping typed keys`() {
        val staged = AISettingsDraft(
            provider = AIProvider.OPENAI,
            model = AIModel.GPT_4O_MINI,
            openaiKey = "sk-test",
            keysToRemove = setOf(AIProvider.CLAUDE)
        )
        val afterInstall = staged.clearSelectionOnLocalInstall()
        assertFalse(afterInstall.copy(openaiKey = "", keysToRemove = emptySet()).hasPendingChanges(AIProvider.LOCAL, AIModel.LOCAL_MODEL))
        assertEquals("sk-test", afterInstall.openaiKey)
        assertEquals(setOf(AIProvider.CLAUDE), afterInstall.keysToRemove)
        assertTrue(afterInstall.hasPendingChanges(AIProvider.LOCAL, AIModel.LOCAL_MODEL))
    }

    private fun pending(
        provider: AIProvider = AIProvider.GEMINI,
        model: AIModel = AIModel.GEMINI_35_FLASH,
        keyDrafts: List<String> = emptyList(),
        removals: Set<AIProvider> = emptySet()
    ) = hasPendingAISettings(
        AIProvider.GEMINI, AIModel.GEMINI_35_FLASH, provider, model, keyDrafts, removals
    )
}
