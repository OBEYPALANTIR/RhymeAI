package com.rhymeai.app.data.model

import kotlin.test.Test
import kotlin.test.assertEquals

class OneLinerInstantActionTest {
    @Test
    fun `options are listed in settings order`() {
        assertEquals(listOf("Keyboard", "Mic"), OneLinerInstantAction.entries.map { it.displayName })
    }

    @Test
    fun `stored values round trip`() {
        assertEquals("keyboard", OneLinerInstantAction.KEYBOARD.storageValue)
        assertEquals("mic", OneLinerInstantAction.MIC.storageValue)
        assertEquals(OneLinerInstantAction.KEYBOARD, OneLinerInstantAction.fromStorage("keyboard"))
        assertEquals(OneLinerInstantAction.MIC, OneLinerInstantAction.fromStorage("mic"))
    }

    @Test
    fun `missing and unknown values default to keyboard`() {
        assertEquals(OneLinerInstantAction.KEYBOARD, OneLinerInstantAction.fromStorage(null))
        assertEquals(OneLinerInstantAction.KEYBOARD, OneLinerInstantAction.fromStorage("unknown"))
    }
}
