package com.dutyit.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Lets people pick whom to call over `com.dutyit.app/contacts`. The phone's own list shows them
 * their contacts and hands over the one number, so the app asks for no permission and sees none of
 * the others.
 */
internal class ContactBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var answer: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/contacts").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result)
            else -> result.notImplemented()
        }
    }

    /** Answers null when the person left without picking. */
    private fun pick(result: MethodChannel.Result) {
        if (answer != null) return result.success(null)
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI), PICK)
            answer = result
        } catch (_: ActivityNotFoundException) {
            result.error("missing", null, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK) return false
        val answer = answer ?: return true
        this.answer = null
        val picked = data?.data.takeIf { resultCode == Activity.RESULT_OK }
        try {
            answer.success(picked?.let(::read))
        } catch (_: SecurityException) {
            // The list handed the number over without the leave to read it.
            answer.error("refused", null, null)
        }
        return true
    }

    private fun read(number: Uri): Map<String, String?>? = activity.contentResolver
        .query(number, arrayOf(Phone.NUMBER, Phone.DISPLAY_NAME), null, null, null)
        ?.use {
            if (!it.moveToFirst()) null
            else mapOf("number" to it.getString(0), "name" to it.getString(1))
        }

    private companion object {
        const val PICK = 0x4457
    }
}
