package com.rhymeai.app.ui.screens

import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.components.trashColumnMaxWidth
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** Tablet (>= 760dp) layout, as on iPadOS: an inline Assistant column and a centred Trash. */
class TabletLayoutTest {
    @Test
    fun phonesKeepTheAssistantSheetAndTabletsGetASideColumn() {
        assertNull(assistantSideColumnWidth(411.dp))
        assertNull(assistantSideColumnWidth(759.dp))
        // 38.2% of the window, never under 380dp.
        assertEquals(380.dp, assistantSideColumnWidth(760.dp))
        assertEquals(1280.dp * 0.382f, assistantSideColumnWidth(1280.dp))
    }

    @Test
    fun trashIsACentredColumnOnlyOnTablets() {
        assertNull(trashColumnMaxWidth(600.dp))
        assertEquals(740.dp, trashColumnMaxWidth(760.dp))
        assertEquals(740.dp, trashColumnMaxWidth(1366.dp))
    }
}
