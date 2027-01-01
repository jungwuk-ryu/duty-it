package com.dutyit.app.wake

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager

/** All the phone tells about whether an alarm can be heard. */
internal data class WakeState(
    /** Whether it may ring on the minute. */
    val isExact: Boolean = true,
    val notifies: Boolean = true,
    val isOverLock: Boolean = true,
    /** Whether the phone lets the app be, where others are put to sleep to save the battery. */
    val isLeftAlone: Boolean = true,
    val volume: Int = 5,
    val maxVolume: Int = 7,
    val blocksAlarms: Boolean = false,
    /** In percent, or null where the phone does not say. */
    val battery: Int? = null,
    val isCharging: Boolean = false,
) {
    /**
     * What may keep the next alarm from being heard, the worst of it first. It goes by the same
     * limits as `wake_check.dart`, where people see the whole of it.
     */
    val worries: List<WakeWorry>
        get() = listOfNotNull(
            WakeWorry.EMPTY.takeIf { battery != null && battery < 20 && !isCharging },
            WakeWorry.BLOCKED.takeIf { blocksAlarms },
            WakeWorry.MUTE.takeIf { volume == 0 },
            WakeWorry.FAINT.takeIf { volume > 0 && volume * 3 < maxVolume },
            WakeWorry.LATE.takeIf { !isExact },
        )

    fun words(worry: WakeWorry): String = when (worry) {
        WakeWorry.EMPTY -> "배터리가 $battery%예요. 자기 전에 충전기에 꽂아 주세요"
        WakeWorry.BLOCKED -> "방해금지가 알람까지 막고 있어요"
        WakeWorry.MUTE -> "알람 소리가 꺼져 있어요"
        WakeWorry.FAINT -> "알람 소리가 작아요"
        WakeWorry.LATE -> "정확한 알람 권한이 꺼져 있어서 늦게 울릴 수 있어요"
    }

    companion object {
        fun of(context: Context): WakeState {
            val audio = context.getSystemService(AudioManager::class.java)
            val notices = context.getSystemService(NotificationManager::class.java)
            // Nobody is registered: it is told at once how the battery is.
            val battery = context.applicationContext
                .registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val charge = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
            val full = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
            return WakeState(
                isExact = WakeClock(context).isExact,
                notifies = notices.areNotificationsEnabled() && WakeNotices(context).mayCall,
                isOverLock = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                    notices.canUseFullScreenIntent(),
                isLeftAlone = isLeftAlone(context),
                volume = audio.getStreamVolume(AudioManager.STREAM_ALARM),
                maxVolume = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM),
                blocksAlarms = blocksAlarms(notices),
                battery = if (charge < 0 || full <= 0) null else charge * 100 / full,
                isCharging = (battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0,
            )
        }

        private fun isLeftAlone(context: Context): Boolean {
            val isRestricted = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
                context.getSystemService(ActivityManager::class.java).isBackgroundRestricted
            return !isRestricted &&
                context.getSystemService(PowerManager::class.java)
                    .isIgnoringBatteryOptimizations(context.packageName)
        }

        private fun blocksAlarms(notices: NotificationManager): Boolean =
            when (notices.currentInterruptionFilter) {
                NotificationManager.INTERRUPTION_FILTER_NONE -> true
                NotificationManager.INTERRUPTION_FILTER_PRIORITY -> try {
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                        notices.consolidatedNotificationPolicy.priorityCategories and
                        NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS == 0
                } catch (_: SecurityException) {
                    false
                }
                else -> false
            }
    }
}

/** Something that may keep an alarm from being heard. */
internal enum class WakeWorry(
    /** Stays as it is until somebody sees to it. The battery is another one every evening. */
    val lasts: Boolean = true,
) {
    EMPTY(lasts = false),
    BLOCKED,
    MUTE,
    FAINT,
    LATE,
}
