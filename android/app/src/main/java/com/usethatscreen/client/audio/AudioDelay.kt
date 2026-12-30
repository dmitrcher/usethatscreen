package com.usethatscreen.client.audio

/**
 * Decides how much sound to keep in store: little at first, so that it matches the picture, and more
 * each time playback runs dry, as it does on an uneven network.
 */
internal class AudioDelay(learned: Int = 0) {
    /** The most sound to hold now. A new player starts a step below what the last one needed. */
    var ms = learned - STEP_MS
        private set
    /** Playback just ran dry: the store must be filled up again, or it would stay empty. */
    var ranDry = false
        private set
    private var started = false
    private var underruns = 0
    private var lastWrite = 0L
    private var steadySince = 0L

    /** The new store in ms if it changed. [underruns] is the player's running count. */
    fun beforeWrite(now: Long, underruns: Int, chunkMs: Int): Int? {
        val old = ms
        ranDry = false
        // Running dry in a pause of the sound, or just after one, says nothing about the network.
        if (lastWrite == 0L || now - lastWrite > PAUSE_MS) steadySince = now + SETTLE_MS
        lastWrite = now
        if (now >= steadySince && underruns > this.underruns) {
            ms += STEP_MS
            ranDry = true
            steadySince = now + SETTLE_MS
        }
        this.underruns = underruns
        ms = ms.coerceIn(minOf(MIN_MS + 2 * chunkMs, MAX_MS), MAX_MS)
        return ms.takeIf { it != old || !started }.also { started = true }
    }

    companion object {
        const val MIN_MS = 15
        const val STEP_MS = 10
        const val MAX_MS = 150
        const val PAUSE_MS = 250L
        const val SETTLE_MS = 500L
    }
}
