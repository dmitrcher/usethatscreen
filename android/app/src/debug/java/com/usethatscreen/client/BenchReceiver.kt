package com.usethatscreen.client

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.usethatscreen.client.data.Settings

/** Debug builds only: `adb shell am broadcast -n <package>/com.usethatscreen.client.BenchReceiver --ez wifi_awake false`. */
class BenchReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!intent.hasExtra(Settings.K_WIFI_AWAKE)) return
        Settings(context).prefs.edit().putBoolean(Settings.K_WIFI_AWAKE, intent.getBooleanExtra(Settings.K_WIFI_AWAKE, true)).commit()
    }
}
