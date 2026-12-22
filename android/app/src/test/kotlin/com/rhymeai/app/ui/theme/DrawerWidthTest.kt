package com.rhymeai.app.ui.theme

import androidx.compose.ui.unit.dp
import kotlin.test.Test
import kotlin.test.assertEquals

class DrawerWidthTest {
    @Test
    fun `drawer keeps compact windows full width and reserves at least half for wide windows`() {
        assertEquals(412.dp, DesignTokens.Drawer.panelWidth(412.dp))
        assertEquals(719.dp, DesignTokens.Drawer.panelWidth(719.dp))
        assertEquals(360.dp, DesignTokens.Drawer.panelWidth(720.dp))
        assertEquals(360.dp, DesignTokens.Drawer.panelWidth(900.dp))
        assertEquals(458.36f, DesignTokens.Drawer.panelWidth(1200.dp).value, absoluteTolerance = 0.01f)
    }
}
