package com.dutyit.app

import android.app.ActivityManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.dutyit.app.wake.WakeCourier
import com.dutyit.app.wake.WakeNudge
import java.io.File
import java.io.IOException
import org.json.JSONException
import org.json.JSONObject

/**
 * Shows the pushes that come as data alone. The server leaves those to phones that sign in one by
 * one, which may have something to add that only they know. While the app is open, it shows them
 * inside itself.
 */
class DataPushReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val extras = intent.extras ?: return
        val texts = extras.keySet().associateWith(extras::getString)
        val push = DataPush.read(texts)
        // An alarm rings in the open app as well.
        if (push != null && WakeNudge.of(push)?.ring(context) == true) return
        if (isOnScreen(context)) return
        if (texts["type"] == "awake") return WakeCourier.hear(context)
        if (push == null) return
        val number = push.application?.let { ExamNumbers.read(context, it) }
        show(context, push.withExamNumber(number))
    }

    private fun show(context: Context, push: DataPush) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val link = Uri.Builder().scheme("dutyit").authority("push")
        push.data.forEach(link::appendQueryParameter)
        val open = Intent(Intent.ACTION_VIEW, link.build(), context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val builder =
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
            } else {
                Notification.Builder(context, channel(context, manager))
            }
        manager.notify(
            push.tag,
            0,
            builder
                .setSmallIcon(R.mipmap.ic_notify)
                .setContentTitle(push.title)
                .setContentText(push.body)
                .setStyle(Notification.BigTextStyle().bigText(push.body))
                .setAutoCancel(true)
                .setContentIntent(
                    PendingIntent.getActivity(
                        context, push.tag.hashCode(), open,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
                .build(),
        )
    }

    /**
     * The one the system's own pushes are in, so that what someone set for our notifications goes
     * for these too.
     */
    private fun channel(context: Context, manager: NotificationManager): String {
        val id = "fcm_fallback_notification_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(id) == null
        ) {
            val name = context.resources
                .getIdentifier("${id}_label", "string", context.packageName)
                .takeIf { it != 0 }?.let(context::getString) ?: "알림"
            manager.createNotificationChannel(
                NotificationChannel(id, name, NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        return id
    }

    /** By the rule firebase_messaging hands a push to the open app by, so that one of us shows it. */
    private fun isOnScreen(context: Context): Boolean {
        if (context.getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true) {
            return false
        }
        return context.getSystemService(ActivityManager::class.java)?.runningAppProcesses.orEmpty()
            .any {
                it.processName == context.packageName &&
                    it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
            }
    }
}

/** What there is to show, and the [data] that tells the app what to open. */
internal data class DataPush(val title: String?, val body: String?, val data: Map<String, String>) {
    /** The same alarm again takes the place of the one before. */
    val tag: String get() = data["alarmId"]?.let { "alarm-$it" } ?: "push-${data["type"]}"

    /** The posting it is about, for one that tells of a job applied for. */
    val application: String?
        get() = data["link"]?.let { APPLICATION.matchEntire(it)?.groupValues?.get(1) }

    /** With what the results are looked up by, which the server is never told. */
    fun withExamNumber(number: String?): DataPush =
        if (number == null) this
        else copy(body = listOfNotNull(body, "수험번호 $number").joinToString(" · "))

    companion object {
        private val APPLICATION = Regex("^/job-applications/([1-9]\\d{0,17})$")

        /** Null for a push the system shows, and for one that shows nothing. */
        fun read(extras: Map<String, String?>): DataPush? {
            if (extras.keys.any { it.startsWith("gcm.n.") || it.startsWith("gcm.notification.") }) {
                return null
            }
            val title = extras["title"]?.takeIf(String::isNotBlank)
            val body = extras["body"]?.takeIf(String::isNotBlank)
            if (title == null && body == null) return null
            // The rest is about how the message travelled.
            val data = extras.filterKeys {
                it != "title" && it != "body" && it != "from" && it != "collapse_key" &&
                    !it.startsWith("google.") && !it.startsWith("gcm.")
            }
            return DataPush(title, body, data.mapNotNull { (key, value) -> value?.let { key to it } }.toMap())
        }
    }
}

/** The numbers someone wrote down for the jobs they applied for, as the app keeps them. */
internal object ExamNumbers {
    private const val MAX_BYTES = 16L * 1024 * 1024

    fun read(context: Context, posting: String): String? = try {
        // Where Flutter has the documents of an app.
        val file = File(context.getDir("flutter", Context.MODE_PRIVATE), "dutySpace.gs")
        if (file.length() in 1..MAX_BYTES) of(file.readText(), posting) else null
    } catch (_: IOException) {
        null
    }

    /** Null for a number of somebody else who was signed in here. */
    fun of(box: String, posting: String): String? = try {
        val kept = JSONObject(box)
        val number = kept.optJSONObject("local/examNumber/$posting")
        val its = number?.text("o")
        val owner = kept.text("owner")
        number?.text("n")?.takeIf { its == null || owner == null || its == owner }
    } catch (_: JSONException) {
        null
    }

    /** Android reads a null as the word for it. */
    private fun JSONObject.text(name: String): String? =
        if (isNull(name)) null else optString(name).takeIf(String::isNotBlank)
}
