package com.rhymeai.app.ui.components

import com.rhymeai.app.data.model.DominantHand
import com.rhymeai.app.data.sync.BackupStatus
import com.rhymeai.app.data.sync.backupStatusLine
import com.rhymeai.app.service.AIModel
import com.rhymeai.app.service.AIProvider
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SettingsDraftTest {
    @Test
    fun `provider and model choices resolve to the model applied at once`() {
        // Local always runs the on-device model.
        assertEquals(AIModel.LOCAL_MODEL, immediateAIModel(AIProvider.LOCAL, AIModel.GEMINI_35_FLASH))
        // Switching provider keeps the current model when it belongs to that provider, else takes its first.
        assertEquals(AIModel.GEMINI_25_PRO, immediateAIModel(AIProvider.GEMINI, AIModel.GEMINI_25_PRO))
        assertEquals(AIModel.modelsForProvider(AIProvider.OPENAI).first(), immediateAIModel(AIProvider.OPENAI, AIModel.GEMINI_25_PRO))
        // A picked model of the provider wins; one of another provider is ignored.
        assertEquals(AIModel.GPT_54, immediateAIModel(AIProvider.OPENAI, AIModel.GPT_55, picked = AIModel.GPT_54))
        assertEquals(AIModel.GPT_55, immediateAIModel(AIProvider.OPENAI, AIModel.GPT_55, picked = AIModel.GEMINI_25_PRO))
    }

    @Test
    fun `model setup opens AI and ordinary Settings opens the hub`() {
        assertEquals(SettingsPage.BACKUP, initialSettingsPage(openAiSetup = false, openBackup = true))
        assertEquals(SettingsPage.HUB, initialSettingsPage(openAiSetup = false))
        assertEquals(SettingsPage.AI_MODELS, initialSettingsPage(openAiSetup = true))
    }

    @Test
    fun `AI summary names the model and marks unsaved changes`() {
        assertEquals(
            "Local · On-device model",
            aiSettingsSubtitle(AIProvider.LOCAL, AIModel.LOCAL_MODEL, null, pending = false)
        )
        assertEquals(
            "Local · Gemma",
            aiSettingsSubtitle(AIProvider.LOCAL, AIModel.LOCAL_MODEL, "Gemma", pending = false)
        )
        assertEquals(
            "OpenAI · GPT-4o Mini · Unsaved changes",
            aiSettingsSubtitle(AIProvider.OPENAI, AIModel.GPT_4O_MINI, "Gemma", pending = true)
        )
    }

    @Test
    fun `editor summary counts active switches and names the physical hand`() {
        assertEquals("3 active · Left hand", editorSettingsSubtitle(DominantHand.LEFT, true, false, true, false, false, true))
        assertEquals("0 active · Right hand", editorSettingsSubtitle(DominantHand.RIGHT, false, false, false, false, false, false))
    }

    @Test
    fun `backup summary reports the connection and relative backup time`() {
        val now = 120_000L
        assertEquals("Not connected", backupStatusLine(BackupStatus.NotConnected, now))
        assertEquals("Last backed up 2 min ago · Google Drive", backupStatusLine(BackupStatus.Connected(0L), now))
    }

    @Test
    fun `discard returns the AI summary to the saved settings`() {
        val currentProvider = AIProvider.GEMINI
        val currentModel = AIModel.GEMINI_35_FLASH
        fun summary(draft: AISettingsDraft) = aiSettingsSubtitle(
            draft.provider ?: currentProvider,
            draft.model ?: currentModel,
            localModelName = null,
            pending = draft.hasPendingChanges(currentProvider, currentModel)
        )
        val staged = AISettingsDraft(
            provider = AIProvider.OPENAI,
            model = AIModel.GPT_4O_MINI,
            openaiKey = "test-key",
            keysToRemove = setOf(AIProvider.CLAUDE)
        )
        assertEquals("OpenAI · GPT-4o Mini · Unsaved changes", summary(staged))
        assertEquals("Gemini · Gemini 3.5 Flash", summary(AISettingsDraft()))
    }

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
