package com.dutyit.duty_it.app

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * Puts a file among the person's downloads that they want to keep, over `com.dutyit.app/files`. It
 * takes no permission for that, and the app sees none of the others.
 */
internal class FileBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/files").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Before Android 10 it took the permission to see all the files there are.
            "canSave" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
            "save" -> save(call, result)
            else -> result.notImplemented()
        }
    }

    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val content = call.argument<ByteArray>("content")
        val name = call.argument<String>("name")
        val type = call.argument<String>("type")
        if (content == null || name == null || type == null ||
            Build.VERSION.SDK_INT < Build.VERSION_CODES.Q
        ) {
            return result.success(false)
        }
        thread {
            val isSaved = runCatching { write(content, name, type) }.getOrDefault(false)
            main.post { result.success(isSaved) }
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun write(content: ByteArray, name: String, type: String): Boolean {
        val files = context.contentResolver
        val downloads =
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val description = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, type)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            // Nobody sees half of it.
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = files.insert(downloads, description) ?: return false
        var isThere = false
        try {
            files.openOutputStream(uri)!!.use { it.write(content) }
            val done = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
            isThere = files.update(uri, done, null, null) > 0
        } finally {
            if (!isThere) files.delete(uri, null, null)
        }
        return isThere
    }
}
