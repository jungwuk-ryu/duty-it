package com.dutyit.app.widgets

import android.app.PendingIntent
import android.app.job.JobParameters
import android.app.job.JobService
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import kotlin.concurrent.thread

// What the system starts. It also updates the widgets after a restart of the phone and after an
// update of the app.

/**
 * 내 일정: counts down to the bookmarks. Renaming this class takes the widget off every home screen
 * that has it.
 */
class DuitScheduleWidget : DuitWidget()

/**
 * 새 공고: counts what was posted since the job list was last seen. Renaming this class takes the
 * widget off every home screen that has it.
 */
class DuitNewJobsWidget : DuitWidget() {
    override fun onDeleted(context: Context, ids: IntArray) {
        WidgetStore.of(context).forget(ids)
        super.onDeleted(context, ids)
    }
}

// 내 근무: the roster, in three to choose from. They show the same at the same size. Renaming one of
// these classes takes the widget off every home screen that has it.

/** 다음 근무: how long it is until the next duty. */
class DuitDutyWidget : DuitWidget()

/** 2주 근무표: this week and the next. */
class DuitDutyWeeksWidget : DuitWidget()

/** 한 달 근무표: a month, and the way to those beside it. */
class DuitDutyMonthWidget : DuitWidget()

/**
 * 디데이: the day that is counted down to in the calendar. Renaming this class takes the widget off
 * every home screen that has it.
 */
class DuitDDayWidget : DuitWidget()

/**
 * 같이 쉬는 날: the next day off that friends have as well. Renaming this class takes the widget off
 * every home screen that has it.
 */
class DuitTogetherWidget : DuitWidget()

abstract class DuitWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        draws(context) { refresh() }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) = draws(context) { refresh() }

    /** Stops what the last widget needed. */
    override fun onDeleted(context: Context, ids: IntArray) = draws(context) { refresh() }
}

/** Lets the system know that the app is still at it until [work] is done. */
internal fun BroadcastReceiver.draws(context: Context, work: Widgets.() -> Unit) {
    val broadcast: BroadcastReceiver.PendingResult? = goAsync()
    Widgets.later(context, then = { broadcast?.finish() }, work = work)
}

/**
 * Draws the widgets at midnight, when a date or a duty passes, and when the clock is set. After a
 * restart of the phone or an update of the app it also brings back the duty in the notification shade.
 */
class WidgetClock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = draws(context) { refresh() }
}

/** Turns a roster widget to the month before or after. */
class DutyMonthTurned : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return
        draws(context) { turn(id, intent.getIntExtra(OFFSET, 0)) }
    }

    companion object {
        private const val OFFSET = "offset"

        /** For [button] of widget [id], to show the month [offset] months from now. */
        internal fun intent(context: Context, id: Int, button: Int, offset: Int): PendingIntent =
            PendingIntent.getBroadcast(
                context, id,
                // Extras do not tell one intent from another; the button's name does.
                Intent(context.resources.getResourceEntryName(button), null, context, DutyMonthTurned::class.java)
                    .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id).putExtra(OFFSET, offset),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
    }
}

/** Loads what the widgets lack, once there is a network. */
class WidgetLoadJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        isRunning = true
        thread(name = "duit-widgets") {
            val isDone = Widgets(applicationContext).load()
            Handler(Looper.getMainLooper()).post {
                isRunning = false
                jobFinished(params, !isDone)
                // If there is more to load after all, it was asked for meanwhile.
                Widgets.later(applicationContext) { refresh(hurries = isDone) }
            }
        }
        return true
    }

    /** The network went; what has come so far is kept. */
    override fun onStopJob(params: JobParameters): Boolean = true

    companion object {
        /** Written on the main thread. */
        @Volatile
        internal var isRunning = false
            private set
    }
}
