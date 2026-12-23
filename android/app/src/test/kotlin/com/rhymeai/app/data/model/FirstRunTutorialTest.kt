package com.rhymeai.app.data.model

import com.rhymeai.app.data.model.FirstRunTutorial.Decision
import org.junit.Assert.assertEquals
import org.junit.Test

class FirstRunTutorialTest {
    @Test
    fun `only an empty unseen library opens on the tutorial`() {
        assertEquals(Decision.SHOW, FirstRunTutorial.decide(seen = false, libraryCount = 0, busy = false))
        assertEquals(Decision.LEAVE, FirstRunTutorial.decide(seen = true, libraryCount = 0, busy = false))
        // Someone with work here already is never treated as new, even while busy.
        assertEquals(Decision.MARK_SEEN, FirstRunTutorial.decide(seen = false, libraryCount = 1, busy = false))
        assertEquals(Decision.MARK_SEEN, FirstRunTutorial.decide(seen = false, libraryCount = 1, busy = true))
    }

    @Test
    fun `a busy or unreadable launch asks again next time`() {
        assertEquals(Decision.LEAVE, FirstRunTutorial.decide(seen = false, libraryCount = 0, busy = true))
        assertEquals(Decision.LEAVE, FirstRunTutorial.decide(seen = false, libraryCount = null, busy = false))
    }

    @Test
    fun `pages run in order and end on writing`() {
        val visited = generateSequence(TutorialPage.WELCOME) { it.next }.toList()
        assertEquals(TutorialPage.entries.toList(), visited)
        assertEquals("Start writing", visited.last().primaryAction)
        assertEquals(null, visited.first().previous)
    }
}
