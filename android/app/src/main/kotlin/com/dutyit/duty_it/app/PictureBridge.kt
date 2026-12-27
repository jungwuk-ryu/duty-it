package com.dutyit.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * Lets people pick pictures of the calendar they used until now, over `com.dutyit.app/pictures`.
 * The phone's own picker shows them their library and hands over only what they pick, so the app
 * asks for no permission. Nothing is written to a file.
 */
internal class PictureBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    /** What was picked last, until the app has read it. */
    private var picked = emptyList<Uri>()
    private var most = 1
    private var answer: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/pictures").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(call.arguments() ?: 1, result)
            "read" -> read(call.arguments() ?: 0, result)
            "forget" -> {
                picked = emptyList()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Answers how many pictures were picked, none when the person left the picker. */
    private fun pick(most: Int, result: MethodChannel.Result) {
        if (answer != null) return result.success(0)
        this.most = most
        answer = result
        try {
            activity.startActivityForResult(request(most), REQUEST)
        } catch (_: ActivityNotFoundException) {
            finish(emptyList())
        }
    }

    private fun request(most: Int): Intent {
        val hasPicker = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2
        if (!hasPicker) {
            return Intent(Intent.ACTION_GET_CONTENT)
                .setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE)
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, most > 1)
        }
        return Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*").apply {
            // For one it is left out: the picker takes no other number below two.
            if (most > 1) {
                putExtra(
                    MediaStore.EXTRA_PICK_IMAGES_MAX,
                    minOf(most, MediaStore.getPickImagesMaxLimit()),
                )
            }
        }
    }

    /** Returns whether the answer was one to [pick]. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val clip = data?.clipData
        finish(
            when {
                resultCode != Activity.RESULT_OK -> emptyList()
                clip != null -> List(clip.itemCount) { clip.getItemAt(it).uri }
                else -> listOfNotNull(data?.data)
            },
        )
        return true
    }

    /** The app may have been closed behind the picker: then nobody waits for an answer. */
    private fun finish(uris: List<Uri>) {
        val waiting = answer ?: return
        answer = null
        picked = uris.take(most)
        waiting.success(picked.size)
    }

    /** One picture at a time, or a dozen photos would fill the memory. */
    private fun read(index: Int, result: MethodChannel.Result) {
        val uri = picked.getOrNull(index) ?: return result.success(null)
        val resolver = activity.applicationContext.contentResolver
        thread {
            // A picture kept in a cloud may be out of reach, or gone by now.
            val bytes = runCatching {
                resolver.openInputStream(uri)?.use { it.readBytes() }
            }.getOrNull()
            main.post { result.success(bytes) }
        }
    }

    private companion object {
        const val REQUEST = 0x4455
    }
}
