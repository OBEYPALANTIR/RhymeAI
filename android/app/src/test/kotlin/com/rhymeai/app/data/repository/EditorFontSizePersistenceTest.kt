package com.rhymeai.app.data.repository

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.floatPreferencesKey
import com.rhymeai.app.data.model.EditorFontSize
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals

class EditorFontSizePersistenceTest {
    private val secureStore = object : SecureKeyStore {
        override fun getKey(provider: String) = ""
        override fun setKey(provider: String, key: String) = Unit
        override fun allKeys(): Map<String, String> = emptyMap()
        override fun clear() = Unit
    }

    @Test
    fun textSizeDefaultsToSixteenPersistsAndIsClampedBothWays() = runBlocking {
        val directory = kotlin.io.path.createTempDirectory("rhymeai-editor-font-size").toFile()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val file = File(directory, "font.preferences_pb")
        try {
            val dataStore = PreferenceDataStoreFactory.create(scope = scope) { file }
            val repository = ProjectRepository(dataStore, secureStore)
            assertEquals(EditorFontSize.DEFAULT_SP, repository.editorFontSizeFlow.first(), "unset reads as 16 sp")

            repository.saveEditorFontSize(22f)
            assertEquals(22f, repository.editorFontSizeFlow.first())

            // A write past the range is stored clamped.
            repository.saveEditorFontSize(80f)
            assertEquals(32f, repository.editorFontSizeFlow.first())
            assertEquals(32f, dataStore.data.first()[floatPreferencesKey("editor_font_size_sp")])

            // A stored value from elsewhere (an older build, a restore) is clamped on read.
            dataStore.edit { it[floatPreferencesKey("editor_font_size_sp")] = 3f }
            assertEquals(12f, repository.editorFontSizeFlow.first())
        } finally {
            // Joined, so the file is released before the next store opens it.
            scope.coroutineContext[Job]!!.cancelAndJoin()
        }

        // The size survives a fresh store over the same file (an app restart).
        val reopenScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        try {
            val reopened = ProjectRepository(PreferenceDataStoreFactory.create(scope = reopenScope) { file }, secureStore)
            assertEquals(12f, reopened.editorFontSizeFlow.first())
        } finally {
            reopenScope.cancel()
            directory.deleteRecursively()
        }
    }
}
