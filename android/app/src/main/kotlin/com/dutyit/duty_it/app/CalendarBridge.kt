package com.dutyit.app

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.CalendarContract.Reminders
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Has the phone remind of what the app put into its calendar, and leads to where its accounts are
 * kept in step, over `com.dutyit.app/calendars`. Tells a Galaxy, which has a calendar of its own.
 */
internal class CalendarBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/calendars").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "remind" -> {
                val event = call.argument<String>("event")?.toLongOrNull()
                val minutes = call.argument<Int>("minutes")
                result.success(event != null && minutes != null && remind(event, minutes))
            }
            "accounts" -> result.success(openAccounts())
            "isGalaxy" -> result.success(Build.MANUFACTURER.equals("samsung", ignoreCase = true))
            else -> result.notImplemented()
        }
    }

    private fun openAccounts(): Boolean = try {
        context.startActivity(
            Intent(Settings.ACTION_SYNC_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun remind(event: Long, minutes: Int): Boolean = try {
        val reminder = ContentValues().apply {
            put(Reminders.EVENT_ID, event)
            put(Reminders.MINUTES, minutes)
            put(Reminders.METHOD, Reminders.METHOD_ALERT)
        }
        context.contentResolver.insert(Reminders.CONTENT_URI, reminder) != null
    } catch (_: SecurityException) {
        false
    } catch (_: IllegalArgumentException) {
        // The event is gone, or its calendar takes no reminders.
        false
    }
}
