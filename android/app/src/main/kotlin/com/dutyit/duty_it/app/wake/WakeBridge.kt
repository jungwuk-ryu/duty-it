package com.dutyit.app.wake

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.AlarmClock
import android.provider.Settings
import com.dutyit.app.isTablet
import com.dutyit.app.widgets.parseJson
import com.dutyit.app.widgets.toJson
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Lets the Flutter side hand in its alarms, see to it that they can ring, and answer the one that
 * does, over `com.dutyit.app/wake`. The app has one, and so has the page over the lock screen.
 */
internal class WakeBridge(
    private val context: Context,
    /** Whether this is the app, with an account at hand. */
    private val isApp: Boolean = false,
    /** Gives the page what only the rest of the app needs. */
    private val onPlugins: (() -> Unit)? = null,
    private val onOpen: ((link: String?) -> Unit)? = null,
    private val onDone: (() -> Unit)? = null,
) : MethodChannel.MethodCallHandler {
    private val clock = WakeClock(context)
    private var channel: MethodChannel? = null
    private val senses = WakeSenses(context) { kind, value ->
        channel?.invokeMethod("sense", mapOf("kind" to kind, "value" to value))
    }

    /** Has the app look again at what rings, and at what became of it. */
    private val watcher = { channel?.invokeMethod("changed", null) ?: Unit }

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "com.dutyit.app/wake").also { it.setMethodCallHandler(this) }
        WakeService.watchers += watcher
        if (isApp) {
            app = this
            WakeCourier.giveWay()
        }
    }

    fun detach() {
        senses.stop()
        WakeService.watchers -= watcher
        channel?.setMethodCallHandler(null)
        channel = null
        if (app === this) app = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(state())
            "set" -> {
                val next = WakeAlarm.readAll(call.argument("alarms"))
                val now = System.currentTimeMillis()
                clock.change(now) { it.handIn(next, reports = call.argument<Boolean>("reports") == true, now) }
                result.success(clock.timesSet())
            }
            "add" -> {
                val now = System.currentTimeMillis()
                parseJson(call.arguments())?.let(WakeAlarm::read)?.let { extra -> clock.change(now) { it.add(extra, now) } }
                result.success(null)
            }
            "ringing" -> result.success(ringing())
            "hush" -> {
                WakeService.hush()
                result.success(null)
            }
            "snooze" -> {
                WakeService.snooze()
                result.success(null)
            }
            "off" -> {
                WakeService.off(
                    context,
                    key = call.argument<String>("key").orEmpty(),
                    question = parseJson(call.argument("question"))?.let(WakeAlarm::read),
                    isHeard = call.argument<Boolean>("isHeard") != false,
                    isKnown = call.argument<Boolean>("isKnown") == true,
                )
                result.success(null)
            }
            "records" -> result.success(clock.book.records.toJson(WakeRecord::toJson).toString())
            "sent" -> {
                val key = call.argument<String>("key").orEmpty()
                val at = call.argument<Number>("at")?.toLong() ?: 0
                clock.change { it.sent(key, at) }
                result.success(null)
            }
            "sense" -> result.success(senses.start(call.argument("kind")))
            "settings" -> result.success(openSettings(call.arguments()))
            "clock" -> result.success(setClock(call.argument("minute") ?: 0, call.argument("label")))
            "plugins" -> {
                onPlugins?.invoke()
                result.success(null)
            }
            "open" -> {
                onOpen?.invoke(call.arguments())
                result.success(null)
            }
            "done" -> {
                onDone?.invoke()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun ringing(): String? = WakeService.ringing?.let { (ring, phase) ->
        JSONObject()
            .put("alarm", ring.alarm.toJson())
            .put("index", ring.index)
            .put("phase", phase.name)
            .toString()
    }

    private fun state(): Map<String, Any?> {
        val state = WakeState.of(context)
        return mapOf(
            "isTablet" to context.isTablet,
            "isAllowed" to state.isExact,
            "notifies" to state.notifies,
            "isOverLock" to state.isOverLock,
            "isLeftAlone" to state.isLeftAlone,
            "volume" to state.volume,
            "maxVolume" to state.maxVolume,
            "blocksAlarms" to state.blocksAlarms,
            "battery" to state.battery,
            "isCharging" to state.isCharging,
            "senses" to senses.known,
            "set" to clock.timesSet(),
        )
    }

    /** The page where the phone keeps what [name] says, or the next best. */
    private fun openSettings(name: String?): Boolean {
        val us = Uri.fromParts("package", context.packageName, null)
        if (name == "volume") {
            // The slider for alarms, right here.
            context.getSystemService(AudioManager::class.java).adjustStreamVolume(
                AudioManager.STREAM_ALARM, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI,
            )
            return true
        }
        val page = when {
            name == "exact" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, us)
            name == "overLock" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE ->
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, us)
            name == "notices" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            name == "battery" -> Intent("android.settings.VIEW_ADVANCED_POWER_USAGE_DETAIL", us)
            name == "quiet" -> Intent("android.settings.ZEN_MODE_SETTINGS")
            else -> null
        }
        return open(page) || open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, us))
    }

    /** One more in the clock of the phone, for the next time it is [minute] past midnight. */
    private fun setClock(minute: Int, label: String?): Boolean = open(
        Intent(AlarmClock.ACTION_SET_ALARM)
            .putExtra(AlarmClock.EXTRA_HOUR, minute / 60)
            .putExtra(AlarmClock.EXTRA_MINUTES, minute % 60)
            .putExtra(AlarmClock.EXTRA_MESSAGE, label)
            .putExtra(AlarmClock.EXTRA_SKIP_UI, true),
    )

    private fun open(page: Intent?): Boolean {
        if (page == null) return false
        return try {
            context.startActivity(page.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    companion object {
        private var app: WakeBridge? = null

        /** Whether the app runs, which then sees to an answer by itself. */
        val isAppThere: Boolean get() = app != null

        /**
         * Has the app, which is not to be seen, look what the account knows: whether they are
         * `awake`, or what was changed for a `sync`.
         */
        fun askApp(what: String, onDone: () -> Unit = {}) {
            val done = object : MethodChannel.Result {
                override fun success(result: Any?) = onDone()
                override fun error(code: String, message: String?, details: Any?) = onDone()
                override fun notImplemented() = onDone()
            }
            app?.channel?.invokeMethod(what, null, done) ?: onDone()
        }
    }
}
