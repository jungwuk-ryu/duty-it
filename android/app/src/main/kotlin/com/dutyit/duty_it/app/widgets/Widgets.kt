package com.dutyit.app.widgets

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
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
    private val togetherIds get() = ids(DuitTogetherWidget::class.java)
    private val dDayIds get() = ids(DuitDDayWidget::class.java)

    /** Each with the size it is drawn for until it is placed. */
    private val dutyIds: List<Pair<Int, Pair<Int, Int>>>
        get() = DUTY_SIZES.flatMap { (provider, size) -> ids(provider).map { it to size } }

    /** Whether alarms come while the app is closed. A person may rule that out to save the battery. */
    private val isTimely: Boolean
        get() = Build.VERSION.SDK_INT < Build.VERSION_CODES.P ||
            context.getSystemService(ActivityManager::class.java)?.isBackgroundRestricted != true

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
        val dutyIds = dutyIds
        val pinsDuty = store.settings?.pinsDuty
        val roster = if (dutyIds.isEmpty() && pinsDuty != true) null else store.duty
        drawDuties(dutyIds, roster, now)
        pinDuty(pinsDuty, roster, now)
        val togetherIds = togetherIds
        val together = if (togetherIds.isEmpty()) null else store.together
        if (togetherIds.isNotEmpty()) {
            val face = together?.face(now, store.settings?.hidesNames ?: true, isTimely)
            for (id in togetherIds) draw(id) { TogetherViews(context).draw(face ?: TogetherFace.unopened, it) }
        }
        val dDayIds = dDayIds
        val dDay = if (dDayIds.isEmpty()) null else store.dDay
        if (dDayIds.isNotEmpty()) {
            val face = dDay?.face(now, store.settings?.hidesNames ?: true, isTimely)
            for (id in dDayIds) draw(id) { DDayViews(context).draw(face ?: DDayFace.unopened, it) }
        }
        if (scheduleIds.isNotEmpty()) {
            val face = scheduleFace(now)
            for (id in scheduleIds) draw(id) { WidgetViews(context).schedule(face, it) }
        }
        for (id in newJobsIds) {
            keepConditions(id)
            val face = newJobsFace(conditions(id), now)
            draw(id) { WidgetViews(context).newJobs(face, it) }
        }
        val changes = listOfNotNull(
            if (dutyIds.isEmpty()) null else roster?.changes.orEmpty() + listOfNotNull(DutySky.nextChange(now)),
            if (pinsDuty == true) roster?.changes.orEmpty() else null,
            if (togetherIds.isEmpty()) null else together?.changes.orEmpty(),
            if (dDayIds.isEmpty()) null else dDay?.changes.orEmpty(),
        )
        setAlarm(now, scheduleIds, newJobsIds, if (changes.isEmpty()) null else changes.flatten())
        if (needsLoad(now)) startLoad(hurries)
    }

    private fun drawDuties(ids: List<Pair<Int, Pair<Int, Int>>>, roster: DutyFile?, now: Long) {
        if (ids.isEmpty()) return
        val hidesNames = store.settings?.hidesNames ?: true
        val views = DutyViews(context, roster, store.underDuties, store.paper, hidesNames, now, isTimely)
        for ((id, size) in ids) draw(id) { views.draw(id, store.dutyPage(id, now), it, size) }
    }

    /** Keeps the next duty in the notification shade, or takes it out. What cannot be read changes nothing. */
    private fun pinDuty(pins: Boolean?, roster: DutyFile?, now: Long) {
        val notices = DutyNotices(context)
        if (pins == false) {
            notices.hide()
            // Turned on again, it is there again.
            if (store.swipedNotice != null) store.swipedNotice = null
        } else if (pins == true && roster != null) {
            val notice = roster.notice(now, isTimely)
            if (store.swipedNotice == notice.about) return
            val views = DutyViews(context, roster, UnderDuties.Nothing, paper = null, hidesNames = true, now, isTimely)
            notices.show(notice, views.week(notice))
        }
    }

    fun noticeSwiped(about: Long) {
        store.swipedNotice = about
    }

    /** Turns roster widget [id], and no other, to the month [offset] months from now. */
    fun turn(id: Int, offset: Int, now: Long = System.currentTimeMillis()) {
        store.turnDutyPage(id, offset, now)
        drawDuties(dutyIds.filter { it.first == id }, store.duty, now)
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

    /**
     * The next moment something changes: midnight, a deadline, a duty, or a time to load. There are no
     * [changes] at all without a widget of the roster, of the days off with friends or of the D-day,
     * and without a duty in the notification shade.
     */
    private fun setAlarm(now: Long, scheduleIds: IntArray, newJobsIds: IntArray, changes: List<Long>?) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val alarm = PendingIntent.getBroadcast(
            context, 0, Intent(context, WidgetClock::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (scheduleIds.isEmpty() && newJobsIds.isEmpty() && changes == null) return alarms.cancel(alarm)

        val moments = mutableListOf(SeoulTime.midnight(now, 1))
        moments += changes.orEmpty()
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

        private val DUTY_SIZES = mapOf(
            DuitDutyWidget::class.java to (150 to 150),
            DuitDutyWeeksWidget::class.java to (320 to 170),
            DuitDutyMonthWidget::class.java to (320 to 340),
        )

        /** The shortest the system allows. */
        private const val ALARM_WINDOW = 10 * SeoulTime.MINUTE

        /** All days of a month take too long to draw for the thread that the app itself is drawn on. */
        private val drawing by lazy { Handler(HandlerThread("duit-widget-drawing").apply { start() }.looper) }

        /** Does [work] once what was asked for before is drawn, and [then] says that it is done. */
        fun later(context: Context, then: () -> Unit = {}, work: Widgets.() -> Unit) {
            val widgets = Widgets(context.applicationContext)
            drawing.post {
                try {
                    widgets.work()
                } finally {
                    then()
                }
            }
        }
    }
}
