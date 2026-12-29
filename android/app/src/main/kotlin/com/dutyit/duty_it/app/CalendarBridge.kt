package com.dutyit.app

import android.content.ContentValues
import android.content.Context
import android.provider.CalendarContract.Reminders
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Has the phone remind of what the app put into its calendar, over `com.dutyit.app/calendars`. */
internal class CalendarBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/calendars").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "remind") return result.notImplemented()
        val event = call.argument<String>("event")?.toLongOrNull()
        val minutes = call.argument<Int>("minutes")
        result.success(event != null && minutes != null && remind(event, minutes))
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
