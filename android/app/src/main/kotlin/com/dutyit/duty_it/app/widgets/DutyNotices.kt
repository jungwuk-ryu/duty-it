package com.dutyit.app.widgets

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.widget.RemoteViews
import com.dutyit.app.R

/** Keeps the next duty in the notification shade, for who wants it there. */
internal class DutyNotices(context: Context) : WidgetDrawing(context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /**
     * Shows [notice], silently, over the one before. Pulled open it also has what is left of the time
     * and the [week] to come: folded, there is hardly room for the hours. Where notifications are off,
     * nothing happens.
     */
    fun show(notice: DutyNotice, week: RemoteViews?) {
        val builder = builder()
            .setSmallIcon(R.mipmap.ic_notify)
            .setColor(context.getColor(R.color.duty_today))
            .setContentTitle(notice.title)
            .setContentText(notice.text)
            .setCategory(Notification.CATEGORY_STATUS)
            // It says no more than a widget on the home screen.
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setLocalOnly(true)
            .setShowWhen(false)
            .setContentIntent(tap(notice.link, FROM))
            .setDeleteIntent(DutyNoticeSwiped.intent(context, notice.about))
        notice.day?.let { builder.setLargeIcon(tile(it)) }
        if (week != null) {
            builder.setStyle(Notification.DecoratedCustomViewStyle()).setCustomBigContentView(week)
        }
        manager.notify(TAG, 0, builder.build())
    }

    fun hide() = manager.cancel(TAG, 0)

    private fun builder(): Notification.Builder {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            return Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "근무 고정", NotificationManager.IMPORTANCE_LOW).apply {
                description = "다음 근무를 알림창에 계속 보여드려요"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                // It is always there: nothing new to come and see.
                setShowBadge(false)
            },
        )
        return Notification.Builder(context, CHANNEL)
    }

    /**
     * The duty as the app draws it. The shade does not ask for another picture when the phone turns
     * dark, so it is the one for light, which stands out on both.
     */
    private fun tile(day: DutyDay): Bitmap {
        val light = Configuration(context.resources.configuration).apply {
            uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or Configuration.UI_MODE_NIGHT_NO
        }
        val colors = context.createConfigurationContext(light)
        val (top, bottom, ink) = when (day.kind) {
            DutyKind.DAY -> listOf(R.color.duty_day_top, R.color.duty_day_bottom, R.color.duty_day_ink)
            DutyKind.EVENING ->
                listOf(R.color.duty_evening_top, R.color.duty_evening_bottom, R.color.duty_evening_ink)
            DutyKind.NIGHT -> listOf(R.color.duty_night_top, R.color.duty_night_bottom, R.color.duty_night_ink)
            else -> listOf(R.color.duty_education_top, R.color.duty_education_bottom, R.color.duty_education_ink)
        }.map(colors::getColor)
        val side = px(TILE).toFloat()
        val picture = Bitmap.createBitmap(side.toInt(), side.toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(picture)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader = LinearGradient(0f, 0f, 0f, side, top, bottom, Shader.TileMode.CLAMP)
        canvas.drawRoundRect(0f, 0f, side, side, side * .32f, side * .32f, paint)
        paint.shader = null
        paint.color = ink
        paint.textAlign = Paint.Align.CENTER
        paint.typeface = Typeface.DEFAULT_BOLD
        paint.textSize = side * .42f * DutyRoom.letterShare(day.letter)
        val middle = (paint.descent() + paint.ascent()) / 2
        canvas.drawText(day.letter, side / 2, side / 2 - middle, paint)
        return picture
    }

    // What keeps it from being seen.

    /** Whether the phone lets it through: the person may have turned off all of the app's, or this one. */
    val isBlocked: Boolean
        get() = !manager.areNotificationsEnabled() || (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE)

    /** Opens the page of the phone's settings where that is changed. */
    fun openSettings() {
        val page = when {
            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ->
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
            !manager.areNotificationsEnabled() || manager.getNotificationChannel(CHANNEL) == null ->
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            else -> Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL)
        }
        context.startActivity(page.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    companion object {
        /** Where a tap on it came from. */
        const val FROM = "duty_notice"
        private const val TAG = "duty"
        private const val CHANNEL = "duty_pinned"

        /** As large as the system shows it, in dp. */
        private const val TILE = 48f
    }
}

/** The person swiped it away: it stays away for as long as it would be about the same duty. */
class DutyNoticeSwiped : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val about = intent.getLongExtra(ABOUT, 0)
        draws(context) { noticeSwiped(about) }
    }

    companion object {
        private const val ABOUT = "about"

        internal fun intent(context: Context, about: Long): PendingIntent = PendingIntent.getBroadcast(
            context, 0, Intent(context, DutyNoticeSwiped::class.java).putExtra(ABOUT, about),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
