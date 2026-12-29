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
     * of it: a restart leaves nothing, and what was set without leave to be exact is not.
     */
    fun follow(now: Long = System.currentTimeMillis(), startsOver: Boolean = false) {
        val rings = book.ringsAfter(now).take(MOST_RINGS)
        val before = kept.getStringSet(SET, null).orEmpty()
        val after = rings.associateBy(::address)
        for (address in before - after.keys) {
            find(address)?.let {
                alarms.cancel(it)
                it.cancel()
            }
        }
        for ((address, ring) in after) {
            if (startsOver || address !in before || find(address) == null) set(address, ring)
        }
        if (before != after.keys) kept.edit().putStringSet(SET, HashSet(after.keys)).commit()
    }

    /** The times the system has in its hands. Those of an app that was stopped by force are gone. */
    fun timesSet(now: Long = System.currentTimeMillis()): List<Long> =
        book.ringsAfter(now).filter { find(address(it)) != null }.map(WakeRing::at)

    private fun set(address: String, ring: WakeRing) {
        val operation = PendingIntent.getBroadcast(
            context, 0, ringIntent(address, ring),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (!isExact) {
            return alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ring.at, operation)
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        try {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(ring.at, open), operation)
        } catch (_: SecurityException) {
            // The leave was taken away this very moment.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ring.at, operation)
        }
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

        /** The system takes five hundred of one app. */
        const val MOST_RINGS = 400
    }
}
