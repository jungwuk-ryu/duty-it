package com.dutyit.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Answers the Flutter app about its home-screen widgets over `com.dutyit.app/widgets`. The app
 * writes what they show itself, where [WidgetStore] reads it.
 */
internal class WidgetBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    /** Null on a phone that has no room for widgets at all. */
    private val manager: AppWidgetManager? = AppWidgetManager.getInstance(context)
    private val kinds = mapOf(
        "schedule" to ComponentName(context, DuitScheduleWidget::class.java),
        "new_jobs" to ComponentName(context, DuitNewJobsWidget::class.java),
    )

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/widgets").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "reload" -> {
                Widgets(context).refresh(hurries = true)
                result.success(null)
            }
            "jobsSeen" -> {
                SeoulTime.parse(call.argument("at"))?.let {
                    WidgetStore.of(context).noteSeen(
                        JobsSeen(
                            Regions.parse(call.argument("regions")),
                            Facility.parse(call.argument("facilities")), at = it,
                        ),
                    )
                    Widgets(context).refresh(hurries = true)
                }
                result.success(null)
            }
            "installed" -> result.success(
                manager?.let {
                    kinds.flatMap { (kind, provider) ->
                        it.getAppWidgetIds(provider)
                            .map { id -> mapOf("kind" to kind, "size" to size(it.getAppWidgetOptions(id))) }
                    }
                },
            )
            "canPin" -> result.success(canPin)
            "pin" -> result.success(pin(call))
            else -> result.notImplemented()
        }
    }

    private fun size(options: Bundle): String {
        val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        return if (width >= WidgetViews.WIDE) "medium" else "small"
    }

    private val canPin: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager?.isRequestPinAppWidgetSupported == true

    /** Asks the launcher to add a widget; it asks the person. */
    private fun pin(call: MethodCall): Boolean {
        val kind = call.argument<String>("kind")
        val provider = kinds[kind] ?: return false
        if (manager == null || !canPin || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val added = Intent(context, WidgetAdded::class.java)
            .putExtra(WidgetAdded.REGIONS, call.argument<String>("regions"))
            .putExtra(WidgetAdded.FACILITIES, call.argument<String>("facilities"))
        // The launcher fills in the widget's id.
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val callback = PendingIntent.getBroadcast(
            context, 0, added, PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
        return manager.requestPinAppWidget(provider, Bundle.EMPTY, callback.takeIf { kind == "new_jobs" })
    }
}

/** A new-postings widget was added from the app: it follows what the app was showing. */
class WidgetAdded : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
        WidgetStore.of(context).choose(
            id,
            JobConditions(
                Regions.parse(intent.getStringExtra(REGIONS)),
                Facility.parse(intent.getStringExtra(FACILITIES)) - Facility.OTHER,
            ),
        )
        Widgets(context).refresh(hurries = true)
    }

    companion object {
        const val REGIONS = "regions"
        const val FACILITIES = "facilities"
    }
}
