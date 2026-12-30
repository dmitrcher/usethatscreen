package com.usethatscreen.client.audio

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import android.os.SystemClock
import com.usethatscreen.client.Elog

/**
 * Plays AUDIO_DATA (PCM s16le interleaved) through a low-latency AudioTrack.
 * The track's own buffer, filled as far as [AudioDelay] says, is the jitter buffer: writes never block, and whatever does not fit
 * because playback is too far behind is dropped, so latency cannot build up.
 */
class AudioPlayer {
    private var track: AudioTrack? = null
    private var frameBytes = 4
    private var sampleRate = 48000
    private var framesWritten = 0L
    private var delay: AudioDelay? = null
    private var learnedMs = 0
    var droppedBytes = 0L
        private set

    @Synchronized
    fun configure(rate: Int, channelCount: Int, codec: Int) {
        release()
        if (codec != 0 || rate <= 0 || channelCount !in 1..2) {
            Elog.w("unsupported audio config rate=$rate ch=$channelCount codec=$codec")
            return
        }
        sampleRate = rate
        frameBytes = channelCount * 2
        val mask = if (channelCount == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO
        val min = AudioTrack.getMinBufferSize(rate, mask, AudioFormat.ENCODING_PCM_16BIT)
        // Only as much of it is filled as AudioDelay allows: a full buffer would hold the sound back.
        val size = maxOf(min, rate * frameBytes * BUFFER_MS / 1000)
        track = try {
            AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(rate).setChannelMask(mask).build())
                .setBufferSizeInBytes(size)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .apply {
                    if (Build.VERSION.SDK_INT >= 26) {
                        setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                    }
                }
                .build()
                .also {
                    // Sound may start before the whole buffer is full.
                    if (Build.VERSION.SDK_INT >= 31) it.setStartThresholdInFrames(rate * START_MS / 1000)
                    it.play()
                }
        } catch (e: Exception) {
            Elog.e("AudioTrack creation failed", e)
            null
        }
        framesWritten = 0
        droppedBytes = 0
        delay = AudioDelay(learnedMs)
        Elog.i("audio: ${rate}Hz x$channelCount buffer=${track?.bufferSizeInFrames} frames")
    }

    @Synchronized
    fun write(data: ByteArray, offset: Int, length: Int) {
        val t = track ?: return
        val n = length - length % frameBytes
        val chunkMs = n / frameBytes * 1000 / sampleRate
        delay?.beforeWrite(SystemClock.elapsedRealtime(), t.underrunCount, chunkMs)?.let {
            // What does not fit is dropped below, so this is also the longest the sound can lag.
            t.setBufferSizeInFrames(sampleRate * it / 1000)
            Elog.i("audio: keeping $it ms")
        }
        if (delay?.ranDry == true) {
            // The gap was heard already. Make it a little longer once, so that the next one does not come.
            val fill = sampleRate * (delay!!.ms - chunkMs - AudioDelay.STEP_MS) / 1000 * frameBytes
            if (fill > 0) t.write(ByteArray(fill), 0, fill, AudioTrack.WRITE_NON_BLOCKING)
        }
        val written = t.write(data, offset, n, AudioTrack.WRITE_NON_BLOCKING)
        if (written > 0) framesWritten += written / frameBytes
        if (written < n) droppedBytes += n - written.coerceAtLeast(0)
    }

    @Synchronized
    fun release() {
        val t = track ?: return
        track = null
        learnedMs = delay?.ms ?: learnedMs
        delay = null
        Elog.i("audio: stopped after ${framesWritten * 1000 / sampleRate} ms played, ${droppedBytes * 1000 / (sampleRate * frameBytes)} ms dropped")
        try { t.stop() } catch (_: Exception) {}
        t.release()
    }

    companion object {
        /** Room for a bad network; [AudioDelay] decides how much of it is used. */
        const val BUFFER_MS = AudioDelay.MAX_MS
        const val START_MS = 15
    }
}
