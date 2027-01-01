package com.dutyit.app.wake

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.UserManager
import com.dutyit.app.MainActivity
import com.dutyit.app.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** What the phone shows of an alarm outside the app. */
internal class WakeNotices(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /**
     * If it [calls], it brings the page up over the lock screen or lies on top of what is being done
     * on the phone. Otherwise it is just there.
     */
    fun ringing(ringing: Ringing, calls: Boolean): Notification {
        val (ring, phase) = ringing
        val alarm = ring.alarm
        val next = ring.next
        val builder = (if (calls) loud() else quiet())
            .setContentTitle("${clockOf(alarm.rings.first())} ${alarm.title}")
            .setContentText(
                if (phase.isQuiet && next != null) "${clockOf(next)}에 다시 울려요" else alarm.text,
            )
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setContentIntent(page())
        if (calls) builder.setFullScreenIntent(page(), true)
        if (phase == WakePhase.SOUNDING) {
            ring.snooze?.let { builder.addAction(action(it, service(WakeService.SNOOZE))) }
        }
        val task = alarm.task.takeIf { isUnlocked }
        return builder.addAction(
            if (task == null) action("끄기", service(WakeService.OFF)) else action(task, page(begins = true)),
        ).build()
    }

    /** For as long as the account is being told. */
    fun off(): Notification = quiet().setContentTitle("알람을 껐어요").build()

    /** So that who finds the phone later knows that it did ring. */
    fun missed(ring: WakeRing, now: Long) = notify(
        ring.alarm,
        quiet()
            .setContentTitle("${clockOf(ring.alarm.rings.first())} ${ring.alarm.title}")
            .setContentText("${clockOf(now)}까지 울렸는데 아직 답이 없어요")
            .setAutoCancel(true)
            .setContentIntent(app())
            .build(),
    )

    /** All that is left where the system lets no alarm ring by itself. */
    fun ringOnce(alarm: WakeAlarm) = notify(
        alarm,
        builder(LATE, "늦게 온 기상 알람", NotificationManager.IMPORTANCE_HIGH, RingtoneManager.TYPE_ALARM)
            .setContentTitle(alarm.title)
            .setContentText(alarm.text)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(app())
            .build(),
    )

    /** Before they go to sleep: what may keep [alarm] from being heard. It is over once that rings. */
    fun worry(alarm: WakeAlarm, words: List<String>, now: Long) {
        val at = alarm.rings.first()
        val builder = builder(
            CHECKS, "자기 전 알람 점검", NotificationManager.IMPORTANCE_DEFAULT, RingtoneManager.TYPE_NOTIFICATION,
        )
            .setContentTitle("${if (isTomorrow(at, now)) "내일 " else ""}${clockOf(at)} 알람을 확인해 주세요")
            .setContentText(words.joinToString(" · "))
            .setStyle(Notification.BigTextStyle().bigText(words.joinToString("\n")))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(app("dutyit://wake/alarms"))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) builder.setTimeoutAfter(at - now)
        notify(alarm, builder.build())
    }

    private fun notify(alarm: WakeAlarm, notification: Notification) =
        manager.notify("wake-${alarm.key}", 0, notification)

    private fun loud() = builder(RINGS, "기상 알람", NotificationManager.IMPORTANCE_HIGH)

    private fun quiet() = builder(TELLS, "알람 안내", NotificationManager.IMPORTANCE_LOW)

    /** [sound] is the kind of ringtone it comes with, null for one without. */
    private fun builder(
        channel: String, name: String, importance: Int, sound: Int? = null,
    ): Notification.Builder {
        val tone = sound?.let(RingtoneManager::getDefaultUri)
        val attributes = AudioAttributes.Builder().setUsage(
            if (sound == RingtoneManager.TYPE_NOTIFICATION) AudioAttributes.USAGE_NOTIFICATION
            else AudioAttributes.USAGE_ALARM,
        ).build()
        val builder = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(
                    when (importance) {
                        NotificationManager.IMPORTANCE_LOW -> Notification.PRIORITY_LOW
                        NotificationManager.IMPORTANCE_DEFAULT -> Notification.PRIORITY_DEFAULT
                        else -> Notification.PRIORITY_MAX
                    },
                )
                .setSound(tone, attributes)
        } else {
            manager.createNotificationChannel(
                NotificationChannel(channel, name, importance).apply {
                    // The service sounds and buzzes by itself, for longer than a notification may.
                    setSound(tone, attributes)
                    enableVibration(tone != null)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                },
            )
            Notification.Builder(context, channel)
        }
        return builder.setSmallIcon(R.mipmap.ic_notify).setShowWhen(false)
    }

    /**
     * Whether the page of an alarm may come up. Somebody may have turned down that kind of notice
     * alone. Before the first one there is none to ask about.
     */
    val mayCall: Boolean
        get() = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            (manager.getNotificationChannel(RINGS)?.importance ?: NotificationManager.IMPORTANCE_HIGH) >=
            NotificationManager.IMPORTANCE_HIGH

    private val isUnlocked get() = context.getSystemService(UserManager::class.java).isUserUnlocked

    /** Before the first unlock the app cannot run, and a plain page takes the place of its own. */
    private fun page(begins: Boolean = false): PendingIntent {
        val page = Intent(context, if (isUnlocked) WakeActivity::class.java else WakePlainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (begins) page.putExtra(WakeActivity.BEGINS, true)
        return PendingIntent.getActivity(
            context, if (begins) 1 else 0, page,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun app(link: String? = null): PendingIntent {
        val app = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (link != null) app.setAction(Intent.ACTION_VIEW).data = Uri.parse(link)
        return PendingIntent.getActivity(context, 0, app, PendingIntent.FLAG_IMMUTABLE)
    }

    private fun service(action: String): PendingIntent = PendingIntent.getService(
        context, 0, Intent(context, WakeService::class.java).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun action(label: String, intent: PendingIntent): Notification.Action =
        Notification.Action.Builder(null, label, intent).build()

    companion object {
        private const val RINGS = "wake"
        private const val LATE = "wake_late"
        private const val TELLS = "wake_note"
        private const val CHECKS = "wake_check"

        /** By the clock of the phone, which is the one people look at when it rings. */
        fun clockOf(time: Long): String = SimpleDateFormat("HH:mm", Locale.KOREA).format(Date(time))

        private fun isTomorrow(time: Long, now: Long): Boolean =
            SimpleDateFormat("yyyyMMdd", Locale.KOREA).run { format(Date(time)) != format(Date(now)) }
    }
}
