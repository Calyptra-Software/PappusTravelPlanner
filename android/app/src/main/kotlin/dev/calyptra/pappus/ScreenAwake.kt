package dev.calyptra.pappus

import android.app.Activity
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps the screen on while a route is being navigated, and lets it go again.
 *
 * A window flag, `FLAG_KEEP_SCREEN_ON`, and not a wake lock: it holds only while
 * this activity is in front, ends by itself when it is not, and needs no
 * permission (`WAKE_LOCK` stays removed from the manifest).
 */
class ScreenAwake(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val CHANNEL = "dev.calyptra.pappus/screen_awake"
    }

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "set") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val on = call.arguments as? Boolean ?: false
            activity.runOnUiThread {
                if (on) {
                    activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
        }
    }
}
