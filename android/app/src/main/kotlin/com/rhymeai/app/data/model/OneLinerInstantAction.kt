package com.rhymeai.app.data.model

enum class OneLinerInstantAction(val storageValue: String, val displayName: String) {
    KEYBOARD("keyboard", "Keyboard"),
    MIC("mic", "Mic");

    companion object {
        fun fromStorage(value: String?): OneLinerInstantAction =
            entries.firstOrNull { it.storageValue == value } ?: KEYBOARD
    }
}
