package com.usethatscreen.client.audio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AudioDelayTest {
    /** Writes every 5 ms from [from] until [to]; returns the last change. */
    private fun AudioDelay.play(from: Long, to: Long, underruns: Int, chunk: Int = 5): Int? {
        var last: Int? = null
        for (t in from..to step 5) beforeWrite(t, underruns, chunk)?.let { last = it }
        return last
    }

    @Test fun startsSmallAndFitsTheChunks() {
        assertEquals(25, AudioDelay().beforeWrite(1000, 0, 5))
        assertEquals(55, AudioDelay().beforeWrite(1000, 0, 20))
    }

    @Test fun growsOncePerShortageUpToTheLimit() {
        val d = AudioDelay()
        assertEquals(25, d.play(1000, 2000, 0))
        assertEquals(35, d.play(2005, 3000, 1))
        assertNull(d.play(3005, 4000, 1))
        var t = 4005L
        for (i in 2..40) { d.play(t, t + 995, i); t += 1000 }
        assertNull(d.play(t, t + 995, 41))
        assertNull(d.beforeWrite(t + 1000, 41, 5))
    }

    @Test fun ignoresRunningDryInAPause() {
        val d = AudioDelay()
        d.play(1000, 2000, 0)
        assertNull(d.play(9000, 9400, 1))
        assertNull(d.play(9405, 12000, 1))
        assertEquals(35, d.play(12005, 13000, 2))
    }

    @Test fun refillsOnceAfterRunningDry() {
        val d = AudioDelay()
        d.play(1000, 2000, 0)
        assertFalse(d.ranDry)
        d.beforeWrite(2005, 1, 5)
        assertTrue(d.ranDry)
        d.beforeWrite(2010, 1, 5)
        assertFalse(d.ranDry)
    }

    @Test fun startsNearWhatWasNeededBefore() {
        assertEquals(45, AudioDelay(55).beforeWrite(1000, 0, 5))
        assertEquals(25, AudioDelay(25).beforeWrite(1000, 0, 5))
    }
}
