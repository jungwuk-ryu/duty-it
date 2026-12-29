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
import androidx.annotation.RequiresApi
import com.dutyit.app.wake.WakeCourier
import com.dutyit.app.wake.WakeJob
import com.dutyit.app.wake.WakeNudge
import com.dutyit.app.widgets.child
import com.dutyit.app.widgets.flag
import com.dutyit.app.widgets.text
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
        when (texts["type"]) {
            "awake" -> return WakeCourier.hear(context)
            "sync" -> return WakeJob.follow(context)
        }
        if (push == null) return
        val kept = (push.application ?: push.request)?.let { DutyBox.read(context) }
        show(
            context,
            push.withExamNumber(push.application?.let { kept?.examNumber(it) }),
            push.request?.let { kept?.phoneNumber(it) },
        )
    }

    /** With a [number] it has a button to call there. */
    private fun show(context: Context, push: DataPush, number: String?) {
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
                Notification.Builder(
                    context,
                    if (push.request != null) callChannel(manager) else channel(context, manager),
                )
            }
        if (number != null) {
            val dial = Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            builder.addAction(
                Notification.Action.Builder(
                    null, "전화하기",
                    PendingIntent.getActivity(
                        context, push.tag.hashCode(), dial,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                ).build(),
            )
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

    /** One of its own for whoever does not get up: it comes over what is on the screen. */
    @RequiresApi(Build.VERSION_CODES.O)
    private fun callChannel(manager: NotificationManager): String {
        val id = "wake_help"
        manager.createNotificationChannel(
            NotificationChannel(id, "깨워 주기", NotificationManager.IMPORTANCE_HIGH),
        )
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

    /** What somebody asked for who does not get up now. */
    val request: String?
        get() = data["requestId"]?.takeIf { data["type"] == "wake_no_answer" }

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

/** What the app keeps on the phone alone, and only it writes. */
internal class DutyBox(text: String) {
    private val kept = JSONObject(text)

    /** Whether somebody turned the alarms on for this very phone. */
    val ringsHere: Boolean get() = kept.child("local/alarms")?.flag("isOn") == true

    /** What the results of a [posting] are looked up by. */
    fun examNumber(posting: String): String? {
        val number = kept.child("local/examNumber/$posting") ?: return null
        val (its, owner) = number.text("o") to kept.text("owner")
        // Not one of somebody else who was signed in here.
        return number.text("n").takeIf { its == null || owner == null || its == owner }
    }

    /** Where to call whoever asked for it with a [request]. */
    fun phoneNumber(request: String): String? {
        val contact = kept.child("local/wakeContact/$request") ?: return null
        val owner = kept.child("local/wakePeople")?.text("owner")
        return contact.text("t").takeIf { contact.text("o") == owner }
    }

    companion object {
        private const val MAX_BYTES = 16L * 1024 * 1024

        fun read(context: Context): DutyBox? = try {
            // Where Flutter has the documents of an app.
            val file = File(context.getDir("flutter", Context.MODE_PRIVATE), "dutySpace.gs")
            if (file.length() in 1..MAX_BYTES) DutyBox(file.readText()) else null
        } catch (_: IOException) {
            null
        } catch (_: JSONException) {
            null
        }
    }
}
