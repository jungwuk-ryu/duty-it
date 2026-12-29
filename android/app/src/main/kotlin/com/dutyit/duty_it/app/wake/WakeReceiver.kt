package com.dutyit.app.wake

import android.app.AlarmManager
import android.app.ForegroundServiceStartNotAllowedException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager

/** Hears the system's alarm clock, and what makes it forget. */
class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            RING -> ring(context, intent)
            CHECK -> WakeClock(context).check()
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
            -> WakeClock(context).follow(startsOver = true)
            Intent.ACTION_TIME_CHANGED -> WakeClock(context).follow()
        }
    }

    private fun ring(context: Context, intent: Intent) {
        // The phone may fall asleep again between here and the service.
        context.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "duit:wake").acquire(START)
        val service = Intent(context, WakeService::class.java).setAction(RING).putExtras(intent)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            context.startService(service)
            return
        }
        try {
            context.startForegroundService(service)
        } catch (error: IllegalStateException) {
            // Without leave to ring on the minute, neither may it ring by itself.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                error !is ForegroundServiceStartNotAllowedException
            ) {
                throw error
            }
            val clock = WakeClock(context)
            val alarm = clock.book.find(intent.getStringExtra(KEY)) ?: return
            val now = System.currentTimeMillis()
            clock.change(now) { it.rang(alarm, now) }
            WakeNotices(context).ringOnce(alarm)
        }
    }

    companion object {
        const val RING = "com.dutyit.app.wake.RING"
        const val CHECK = "com.dutyit.app.wake.CHECK"
        const val KEY = "key"
        const val INDEX = "index"
        private const val START = 20_000L
    }
}
