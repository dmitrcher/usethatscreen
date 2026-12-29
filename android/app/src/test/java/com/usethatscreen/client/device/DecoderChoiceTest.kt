package com.usethatscreen.client.device

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class DecoderChoiceTest {
    private val decoder = DecoderChoice(2, "video/hevc", "hardware", true, false, 4096, 2176, null)

    @Test fun portraitCanTryTheLandscapeLimitWithoutChangingDeclaredSupport() {
        assertFalse(decoder.supports(1840, 2944))
        assertEquals(1840 to 2944, decoder.streamSize(1840, 2944, true))
        assertEquals(1340 to 2146, decoder.streamSize(1840, 2944, false))
        assertEquals(2944 to 1840, decoder.streamSize(2944, 1840, false))
    }

    @Test fun onlyHardwareWithSwappedSupportCanTryUndeclaredPortrait() {
        assertEquals(1340 to 2146, decoder.copy(hardware = false).streamSize(1840, 2944, true))
        assertFalse(decoder.canTryPortrait(2500, 3000))
        assertFalse(decoder.canTryPortrait(1080, 1920))
        assertFalse(decoder.canTryPortrait(2944, 1840))
    }
}
