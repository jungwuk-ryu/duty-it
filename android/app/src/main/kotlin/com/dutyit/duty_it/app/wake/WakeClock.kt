package com.dutyit.app.wake

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.dutyit.app.MainActivity

/**
 * Keeps the [WakeBook], and gives what is still to ring to the system's alarm clock, which wakes
 * the phone for it on the minute, whether the app runs or not.
 *
 * All of it is where it can be read before the phone is first unlocked: a phone that restarts at
 * night has to ring in the morning.
 */
internal class WakeClock(context: Context) {
    private val context: Context = context.applicationContext
    private val kept = context.createDeviceProtectedStorageContext()
        .getSharedPreferences("wake", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)

    val book: WakeBook get() = WakeBook.read(kept.getString(BOOK, null))

    /** Whether it may ring on the minute. Without leave it rings late, or not at all. */
    val isExact: Boolean
        get() = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()

    fun change(now: Long = System.currentTimeMillis(), change: (WakeBook) -> WakeBook) {
        // The system may end the app as soon as it has nothing more to do.
        kept.edit().putString(BOOK, change(book).toString()).commit()
        follow(now)
    }

    /**
     * Sets what is not set yet, and takes back what is not to ring any more. With [startsOver] all
     * of it: a restart leaves nothing, and what was set without leave to be exact is not. Nor is
     * there anything left once that leave is gone, which nobody tells the app.
     *
     * One that is due is left to come, however late the system is with it. After a restart it
     * [catchesUp] with it: it rings at once.
     */
    fun follow(
        now: Long = System.currentTimeMillis(), startsOver: Boolean = false, catchesUp: Boolean = false,
    ) {
        val isExact = isExact
        val isOther = !kept.contains(EXACT) || kept.getBoolean(EXACT, false) != isExact
        if (isOther) kept.edit().putBoolean(EXACT, isExact).commit()
        val setsAll = startsOver || isOther
        val book = book
        val rings = book.ringsAfter(now).take(MOST_RINGS)
        val before = kept.getStringSet(SET, null).orEmpty()
        val due = book.ringsDue(now).associateBy(::address)
        if (catchesUp) for ((address, ring) in due) set(address, ring)
        val after = rings.associateBy(::address) + due
        for (address in before - after.keys) {
            find(address)?.let {
                alarms.cancel(it)
                it.cancel()
            }
        }
        for ((address, ring) in after - due.keys) {
            if (setsAll || address !in before || find(address) == null) set(address, ring)
        }
        if (before != after.keys) kept.edit().putStringSet(SET, HashSet(after.keys)).commit()
        followCheck(now, setsAll)
        WakeJob.guard(context, isNeeded = rings.isNotEmpty())
    }

    /**
     * Sets when to look at the phone next: to the minute, as who has gone to sleep is not to hear
     * of it any more. One that is due and has not come yet is not passed over for that of tomorrow.
     */
    private fun followCheck(now: Long, startsOver: Boolean) {
        val before = kept.getLong(CHECK, 0)
        val next = if (before in now - MOST_LATE..now) before else book.checkAfter(now) ?: 0
        if (next == before && !startsOver) return
        val operation = PendingIntent.getBroadcast(
            context, 0, Intent(context, WakeReceiver::class.java).setAction(WakeReceiver.CHECK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (next == 0L) {
            alarms.cancel(operation)
        } else {
            setExactly(next, operation) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, operation)
            }
        }
        kept.edit().putLong(CHECK, next).commit()
    }

    /**
     * Looks whether the phone is going to be heard, as it is before they go to sleep, and says so
     * only where it may not.
     */
    fun check(now: Long = System.currentTimeMillis()) {
        kept.edit().remove(CHECK).commit()
        followCheck(now, startsOver = false)
        val alarm = book.checkedAt(now) ?: return
        val state = WakeState.of(context)
        val worries = state.worries
        val news = book.toTell(worries)
        change(now) { it.told(worries) }
        if (news.isNotEmpty()) WakeNotices(context).worry(alarm, news.map(state::words), now)
    }

    /** The times the system has in its hands. Those of an app that was stopped by force are gone. */
    fun timesSet(now: Long = System.currentTimeMillis()): List<Long> =
        book.ringsAfter(now).filter { find(address(it)) != null }.map(WakeRing::at)

    private fun set(address: String, ring: WakeRing) {
        val operation = PendingIntent.getBroadcast(
            context, 0, ringIntent(address, ring),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        setExactly(ring.at, operation) {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(ring.at, open), operation)
        }
    }

    /** Some time after [at] will have to do where there is no leave for [exactly]. */
    private fun setExactly(at: Long, operation: PendingIntent, exactly: () -> Unit) {
        try {
            if (isExact) return exactly()
        } catch (_: SecurityException) {
            // It was taken away this very moment.
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
    }

    private fun find(address: String): PendingIntent? = PendingIntent.getBroadcast(
        context, 0, Intent(context, WakeReceiver::class.java).setAction(WakeReceiver.RING).setData(Uri.parse(address)),
        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun ringIntent(address: String, ring: WakeRing) =
        Intent(context, WakeReceiver::class.java).setAction(WakeReceiver.RING).setData(Uri.parse(address))
            .putExtra(WakeReceiver.KEY, ring.alarm.key)
            .putExtra(WakeReceiver.INDEX, ring.index)
            // In the foreground queue: a phone that just started is slow with the others.
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)

    /** Different for every time an alarm rings, and for every time it is moved to. */
    private fun address(ring: WakeRing): String = Uri.Builder().scheme("dutyit-wake").authority("ring")
        .appendPath(ring.alarm.key).appendPath("${ring.index}").appendPath("${ring.at}").build().toString()

    private companion object {
        const val BOOK = "book"
        const val SET = "set"
        const val CHECK = "check"

        /** Whether there was leave to be exact as they were set. */
        const val EXACT = "exact"
        const val MOST_LATE = 2 * 60 * 60_000L

        /** The system takes five hundred of one app. */
        const val MOST_RINGS = 400
    }
}
