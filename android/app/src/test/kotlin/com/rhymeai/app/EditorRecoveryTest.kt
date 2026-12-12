package com.rhymeai.app

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import java.io.IOException
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

class EditorRecoveryTest {
    @Test
    fun unreadableRecordingTrashDoesNotCancelOtherDeadlines() = runBlocking<Unit> {
        assertEquals(150L, nextTrashExpiry(100, 200, { throw IOException() }, { 150 }))
        assertEquals(200L, nextTrashExpiry(100, 200, { 80 }, { error("unreadable") }))
        assertNull(nextTrashExpiry(100, null, { error("corrupt deletions") }, { null }))
        assertFailsWith<CancellationException> {
            nextTrashExpiry(100, 200, { throw CancellationException() }, { 150 })
        }
    }

    @Test
    fun rewriteReviewOnlyStartsAfterConsent() {
        var starts = 0
        var pending: (() -> Unit)? = null
        fun ask() = authorizeRewrite({ purpose, action ->
            assertEquals("rewrite", purpose)
            pending = action
            false
        }) { starts++ }

        ask()
        pending = null // dismiss
        assertEquals(0, starts)
        ask()
        pending!!.invoke()
        assertEquals(1, starts)
        authorizeRewrite({ _, _ -> true }) { starts++ }
        assertEquals(2, starts)
    }
}
