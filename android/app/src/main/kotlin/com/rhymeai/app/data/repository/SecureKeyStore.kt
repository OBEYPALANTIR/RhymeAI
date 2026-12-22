package com.rhymeai.app.data.repository

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import kotlinx.coroutines.CancellationException

/**
 * Provider-keyed credential store. The real implementation persists encrypted at rest
 * using Android Keystore via EncryptedSharedPreferences; the interface exists so that
 * migration and consumer logic can be unit-tested with an in-memory fake.
 */
interface SecureKeyStore {
    fun getKey(provider: String): String
    fun setKey(provider: String, key: String)
    fun removeKey(provider: String) = setKey(provider, "")
    fun allKeys(): Map<String, String>
    fun clear()

    companion object {
        val SUPPORTED_PROVIDERS: List<String> = listOf("GEMINI", "OPENAI", "CLAUDE")
    }
}

class EncryptedPrefsKeyStore internal constructor(open: () -> SharedPreferences) : SecureKeyStore {
    constructor(context: Context) : this({
        val masterKey = MasterKey.Builder(context.applicationContext)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context.applicationContext,
            FILE_NAME,
            masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    })

    // A failed open can be retried. Never replace or clear an unreadable encrypted file.
    private val prefs by lazy(open)

    override fun getKey(provider: String): String = try {
        prefs.getString(provider, "").orEmpty()
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: Exception) {
        ""
    }

    override fun setKey(provider: String, key: String) {
        check(prefs.edit().putString(provider, key).commit()) {
            "Secure credential storage failed"
        }
    }

    override fun removeKey(provider: String) {
        check(prefs.edit().remove(provider).commit()) { "Secure credential storage failed" }
    }

    // Launch and migration must distinguish unavailable storage from a genuinely empty key.
    override fun allKeys(): Map<String, String> =
        SecureKeyStore.SUPPORTED_PROVIDERS.associateWith { prefs.getString(it, "").orEmpty() }

    override fun clear() {
        prefs.edit().clear().apply()
    }

    companion object {
        private const val FILE_NAME = "rhymeai_secure_keys"
    }
}

/**
 * One-shot migration of plaintext API keys into the secure store. Pure function so it
 * can be unit-tested without Android dependencies. Returns true iff any legacy
 * plaintext entry exists, so the caller knows to wipe the legacy storage — even when
 * the secure store already held the key (e.g. a crash between migrate and wipe on a
 * previous launch); otherwise the plaintext copy would survive forever.
 */
object ApiKeyMigration {
    fun apply(legacyPlaintext: Map<String, String>, secure: SecureKeyStore): Boolean {
        val existing by lazy { secure.allKeys() }
        var hadLegacy = false
        for (provider in SecureKeyStore.SUPPORTED_PROVIDERS) {
            val candidate = legacyPlaintext[provider]
            if (candidate.isNullOrEmpty()) continue
            hadLegacy = true
            if (existing[provider].isNullOrEmpty()) {
                secure.setKey(provider, candidate)
            }
        }
        return hadLegacy
    }
}
