package com.usethatscreen.client.session

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import com.usethatscreen.client.Elog

/**
 * Keeps Wi-Fi out of power saving while a computer streams. A radio that sleeps between packets holds each one back
 * until the next beacon. Android applies the low-latency lock only while the app is in front and the screen is on.
 */
class WifiAwake(context: Context) {
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
    private val lock = wifi?.createWifiLock(
        @Suppress("DEPRECATION")
        if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF,
        "UseThatScreen:stream",
    )?.apply { setReferenceCounted(false) }

    fun hold(on: Boolean) {
        val lock = lock ?: return
        if (on == lock.isHeld) return
        try {
            if (on) lock.acquire() else lock.release()
            Elog.i("keep Wi-Fi awake: $on")
        } catch (e: Exception) {
            Elog.w("Wi-Fi lock failed: ${e.message}")
        }
    }
}
