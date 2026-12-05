package com.rhymeai.app.data.model

/**
 * Which edge the floating chrome (UnBlock + mic, One Liners Record + Type) sits on.
 * Declared Left then Right so the Settings control reads physically; storage uses [storageValue].
 */
enum class DominantHand(val storageValue: String, val displayName: String) {
    LEFT("left", "Left"),
    RIGHT("right", "Right");

    companion object {
        fun fromStorage(value: String?): DominantHand =
            entries.firstOrNull { it.storageValue == value } ?: RIGHT
    }
}
