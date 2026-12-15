package com.dutyit.app.widgets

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

abstract class DuitWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        Widgets(context).refresh()

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) = Widgets(context).refresh()

    /** Stops what the last widget needed. */
    override fun onDeleted(context: Context, ids: IntArray) = Widgets(context).refresh()
}

/** Draws the widgets at midnight, when a date passes, and when the clock is set. */
class WidgetClock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Widgets(context).refresh()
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
                Widgets(applicationContext).refresh(hurries = isDone)
            }
        }
        return true
    }

    /** The network went; what has come so far is kept. */
    override fun onStopJob(params: JobParameters): Boolean = true

    companion object {
        /** Read and written on the main thread. */
        internal var isRunning = false
            private set
    }
}
