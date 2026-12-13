package dev.calyptra.pappus

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Has the device's camera app take one photograph into a file of ours.
 *
 * `ACTION_IMAGE_CAPTURE` and not a camera of our own: the camera app holds the
 * `CAMERA` permission, so this app neither needs nor declares it. Declaring it
 * would even break this, since Android refuses the intent to an app that
 * declares the permission and has not been granted it.
 *
 * The Dart side names the file, inside `cache/captured/` (`camera_flow.dart`),
 * and the camera writes to it through [DocumentFileProvider] with a grant on
 * that one URI. `take` answers whether a picture was taken, or fails with
 * [NO_CAMERA] where no app takes one.
 *
 * Android may end this app while the camera is in front of it. The answer then
 * arrives at an activity with no `take` waiting, and is dropped here: the Dart
 * side remembers which file it was waiting for and looks for it on launch.
 */
class CameraCapture(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val CHANNEL = "dev.calyptra.pappus/camera"
        const val NO_CAMERA = "noCamera"
        private const val TAG = "CameraCapture"

        /** Ours among whatever else the activity starts for a result. */
        const val REQUEST_CODE = 0x9109

        private const val GRANT =
            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION
    }

    /** The `take` call waiting for the camera, and the URI it writes to. */
    private var pending: Pair<MethodChannel.Result, Uri>? = null

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "take") {
                take(call.argument<String>("path"), result)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun take(path: String?, result: MethodChannel.Result) {
        // One camera at a time; a second press while one is opening is answered
        // rather than left waiting for a result that never comes.
        if (path == null || pending != null) {
            result.success(false)
            return
        }
        try {
            val uri = FileProvider.getUriForFile(
                activity, "${activity.packageName}.opened", File(path)
            )
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                .putExtra(MediaStore.EXTRA_OUTPUT, uri)
                .addFlags(GRANT)
            // The grant covers the intent's data and clip, not its extras.
            intent.clipData = ClipData.newRawUri("", uri)
            activity.startActivityForResult(intent, REQUEST_CODE)
            pending = result to uri
        } catch (e: ActivityNotFoundException) {
            result.error(NO_CAMERA, "No app takes a photograph", null)
        } catch (e: SecurityException) {
            Log.e(TAG, "The camera app would not be started", e)
            result.error(NO_CAMERA, "The camera app would not be started", null)
        }
    }

    /** The camera's answer. Returns whether it was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val (result, uri) = pending ?: return true
        pending = null
        activity.revokeUriPermission(uri, GRANT)
        result.success(resultCode == Activity.RESULT_OK)
        return true
    }
}
