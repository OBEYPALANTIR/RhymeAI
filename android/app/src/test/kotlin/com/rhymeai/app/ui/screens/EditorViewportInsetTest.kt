package com.rhymeai.app.ui.screens

import androidx.compose.ui.unit.dp
import com.rhymeai.app.ui.theme.DesignTokens
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class EditorViewportInsetTest {
    @Test
    fun viewportInsetIsZeroWhenKeyboardAndRewriteAreHidden() {
        val inset = editorViewportBottomInset(
            keyboardVisible = false,
            imeBottom = 0.dp,
            rewriteBarVisible = false,
            rewriteViewportInset = 120.dp
        )
        assertEquals(0.dp, inset)
    }

    @Test
    fun viewportInsetClearsOnlyImeWhenKeyboardIsVisibleWithoutRewriteBar() {
        val ime = 280.dp
        val inset = editorViewportBottomInset(
            keyboardVisible = true,
            imeBottom = ime,
            rewriteBarVisible = false,
            rewriteViewportInset = 400.dp
        )
        assertEquals(ime, inset)
    }

    @Test
    fun viewportInsetUsesRewriteInsetWhenRewriteBarIsVisible() {
        val rewriteInset = 112.dp
        val inset = editorViewportBottomInset(
            keyboardVisible = false,
            imeBottom = 0.dp,
            rewriteBarVisible = true,
            rewriteViewportInset = rewriteInset
        )
        assertEquals(rewriteInset, inset)
    }

    @Test
    fun trailingScrollSpaceAlwaysClearsFloatingChromeAndNavBar() {
        val navBar = 48.dp
        val clearance = editorFloatingChromeClearance(
            fabRowVisible = true,
            navigationBarBottom = navBar,
            keyboardVisible = false
        )
        val trailing = editorTrailingScrollSpace(
            keyboardVisible = false,
            rewriteBarVisible = false,
            viewportMaxHeight = 760.dp,
            floatingChromeClearance = clearance,
            navigationBarBottom = navBar
        )
        assertTrue("Expected trailing scroll space ($trailing) > floating clearance ($clearance)", trailing > clearance)
        assertTrue(trailing >= DesignTokens.Editor.bottomRest)

        val keyboardClearance = editorFloatingChromeClearance(
            fabRowVisible = true,
            navigationBarBottom = navBar,
            keyboardVisible = true
        )
        val keyboardTrailing = editorTrailingScrollSpace(
            keyboardVisible = true,
            rewriteBarVisible = false,
            viewportMaxHeight = 400.dp,
            floatingChromeClearance = keyboardClearance,
            navigationBarBottom = navBar
        )
        assertTrue(
            "Expected keyboard trailing space ($keyboardTrailing) > floating clearance ($keyboardClearance)",
            keyboardTrailing > keyboardClearance
        )
    }
}
