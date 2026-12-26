package com.dutyit.app.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews

/** The widgets on the home screen: draws them, and sees that they are drawn again in time. */
internal class Widgets(private val context: Context) {
    /** Null on a phone that has no room for widgets at all. */
    private val manager: AppWidgetManager? = AppWidgetManager.getInstance(context)
    private val store = WidgetStore.of(context)
    private val loader = WidgetLoader(store)

    private fun ids(provider: Class<out AppWidgetProvider>): IntArray =
        manager?.getAppWidgetIds(ComponentName(context, provider)) ?: IntArray(0)

    private val scheduleIds get() = ids(DuitScheduleWidget::class.java)
    private val newJobsIds get() = ids(DuitNewJobsWidget::class.java)

    /** What a new-postings widget follows; until told, the app's regions and hospitals. */
    fun conditions(id: Int): JobConditions =
        store.chosen(id) ?: JobConditions(store.settings?.jobRegions.orEmpty(), setOf(Facility.HOSPITAL))

    /** A widget keeps the regions it was added with, whatever the app's filter becomes. */
    private fun keepConditions(id: Int) {
        val settings = store.settings ?: return
        store.choose(id, JobConditions(settings.jobRegions, setOf(Facility.HOSPITAL)), onlyIfMissing = true)
    }

    /** Draws them, and loads what they lack; without delay if the person is here to see it. */
    fun refresh(hurries: Boolean = false, now: Long = System.currentTimeMillis()) {
        val (scheduleIds, newJobsIds) = scheduleIds to newJobsIds
        if (scheduleIds.isNotEmpty()) {
            val face = scheduleFace(now)
            for (id in scheduleIds) draw(id) { WidgetViews(context).schedule(face, it) }
        }
        for (id in newJobsIds) {
            keepConditions(id)
            val face = newJobsFace(conditions(id), now)
            draw(id) { WidgetViews(context).newJobs(face, it) }
        }
        setAlarm(now, scheduleIds, newJobsIds)
        if (needsLoad(now)) startLoad(hurries)
    }

    private fun draw(id: Int, views: (Bundle) -> RemoteViews) {
        manager?.updateAppWidget(id, views(manager.getAppWidgetOptions(id)))
    }

    fun scheduleFace(now: Long): ScheduleFace {
        val schedule = store.schedule ?: return ScheduleFace.unopened
        return ScheduleFace.of(schedule, store.events, store.settings?.hidesNames ?: true, now)
    }

    fun newJobsFace(conditions: JobConditions, now: Long): PostingsFace {
        val settings = store.settings ?: return PostingsFace.unopened
        val result = store.postings(conditions) ?: return PostingsFace.loading(conditions)
        return PostingsFace.of(result, conditions, store.seen, settings.hidesNames, now)
    }

    // What there is to load.

    private fun needsLoad(now: Long): Boolean = store.settings?.server != null &&
        ((scheduleIds.isNotEmpty() && loader.needsEvents(now)) ||
            newJobsIds.any { loader.needsPostings(conditions(it), now) })

    /** Loads whatever the widgets lack. Not on the main thread. False if some of it is still to come. */
    fun load(now: Long = System.currentTimeMillis()): Boolean {
        if (scheduleIds.isNotEmpty() && loader.needsEvents(now)) loader.loadEvents(now)
        for (conditions in newJobsIds.map(::conditions).distinctBy { it.key }) {
            if (loader.needsPostings(conditions, now)) loader.loadPostings(conditions, now)
        }
        return !needsLoad(now)
    }

    private fun startLoad(hurries: Boolean) {
        if (WidgetLoadJob.isRunning) return  // It looks again when it is done.
        val scheduler = context.getSystemService(JobScheduler::class.java) ?: return
        // One that failed waits longer each time, unless the person is here.
        if (!hurries && scheduler.getPendingJob(LOAD_JOB) != null) return
        scheduler.schedule(
            JobInfo.Builder(LOAD_JOB, ComponentName(context, WidgetLoadJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setBackoffCriteria(10 * SeoulTime.MINUTE, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build(),
        )
    }

    // When to draw again.

    /** The next moment something changes: midnight, a deadline, or a time to load. */
    private fun setAlarm(now: Long, scheduleIds: IntArray, newJobsIds: IntArray) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val alarm = PendingIntent.getBroadcast(
            context, 0, Intent(context, WidgetClock::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (scheduleIds.isEmpty() && newJobsIds.isEmpty()) return alarms.cancel(alarm)

        val moments = mutableListOf(SeoulTime.midnight(now, 1))
        if (scheduleIds.isNotEmpty()) {
            moments += store.schedule?.changes.orEmpty() + store.events?.changes.orEmpty() +
                loader.eventsAt(now)
        }
        for (id in newJobsIds) moments += store.postings(conditions(id))?.changes.orEmpty()
        if (newJobsIds.isNotEmpty()) moments += PostingSlots.next(now, store.offset)
        // It does not wake the phone: what changes in the dark is drawn once the screen is on.
        alarms.setWindow(AlarmManager.RTC, moments.filter { it > now }.min(), ALARM_WINDOW, alarm)
    }

    companion object {
        /** "DUIT", so as not to meet the numbers plugins give their jobs. */
        private const val LOAD_JOB = 0x44554954

        /** The shortest the system allows. */
        private const val ALARM_WINDOW = 10 * SeoulTime.MINUTE
    }
}
