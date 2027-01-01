package com.dutyit.app.wake

import android.app.Activity
import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

internal enum class WakePhase {
    SOUNDING,

    /** Hardly to be heard, while someone does what turns it off. */
    HUSHED,

    /** Quiet until it rings again. */
    WAITING,

    /** The same, because someone asked for some minutes more. */
    SNOOZED;

    val isQuiet: Boolean get() = this == WAITING || this == SNOOZED
}

internal data class Ringing(val ring: WakeRing, val phase: WakePhase)

/**
 * Rings: the sound, the buzzing and the page over the lock screen. It is there from the first ring
 * until someone answers, or the last backup has rung for long enough.
 */
class WakeService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val clock by lazy { WakeClock(this) }
    private val notices by lazy { WakeNotices(this) }
    private val sound by lazy { WakeSound(this) }
    private var lock: PowerManager.WakeLock? = null

    private var notice = NOTICE

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        current = this
        when (intent?.action) {
            WakeReceiver.RING -> {
                ring(intent.getStringExtra(WakeReceiver.KEY), intent.getIntExtra(WakeReceiver.INDEX, 0))
                // Should the system end the app in the middle of it.
                return START_REDELIVER_INTENT
            }
            OFF -> ringing?.let { off(this, it.ring.alarm.key) }
            SNOOZE -> snooze()
        }
        if (ringing == null && !WakeCourier.isOnItsWay) stopSelf()
        return START_NOT_STICKY
    }

    private fun ring(key: String?, index: Int) {
        val now = System.currentTimeMillis()
        val book = clock.book
        val alarm = book.find(key)?.takeUnless(book::isAnswered)
        val ring = alarm?.takeIf { index in it.rings.indices }?.let { WakeRing(it, index) }
        if (ring == null || ring.isStale(now)) {
            // The system insists on a notice from what it was asked to start in the foreground.
            if (ringing == null && showInFront(notices.off())) end()
            return
        }
        // Another one has the word now. What it has left to ring comes by itself.
        val next = Ringing(ring, WakePhase.SOUNDING)
        ringing = next
        clock.change(now) { it.rang(alarm, now) }
        if (!show(next)) {
            notices.ringOnce(alarm)
            return end()
        }
        stayAwake()
        sound.start(if (index == 0) alarm.softMillis else 0)
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed(::fallSilent, ring.soundsUntil - now)
        tell()
    }

    private fun show(ringing: Ringing): Boolean {
        // Where a page of the app is to be seen it would only lie over it.
        val calls = ringing.phase == WakePhase.SOUNDING && pages.isEmpty()
        // The system brings up the page of a new notice, not that of a changed one.
        if (calls) notice = if (notice == NOTICE) NOTICE + 1 else NOTICE
        return showInFront(notices.ringing(ringing, calls))
    }

    private fun showInFront(words: Notification): Boolean = try {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) startForeground(notice, words)
        else startForeground(notice, words, ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
        true
    } catch (_: SecurityException) {
        // This kind is for apps with leave to ring on the minute, which was taken away.
        false
    } catch (_: IllegalStateException) {
        false
    }

    private fun stayAwake() {
        if (lock?.isHeld == true) return
        lock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "duit:wake").apply { acquire(LONGEST) }
    }

    private fun fallSilent() {
        val ring = ringing?.ring ?: return
        if (ring.next != null) return pause(WakePhase.WAITING)
        notices.missed(ring, System.currentTimeMillis())
        end()
    }

    private fun snooze() {
        if (ringing?.ring?.snooze != null) pause(WakePhase.SNOOZED)
    }

    private fun pause(phase: WakePhase) {
        sound.stop()
        become(phase)
    }

    private fun become(phase: WakePhase) {
        val next = ringing?.copy(phase = phase) ?: return
        ringing = next
        show(next)
        tell()
    }

    /** A page of the app came to the front, or the last one of them went. */
    private fun followPages() {
        val now = ringing ?: return
        when (now.phase) {
            // Whoever turned the display off does not want it on again right away.
            WakePhase.SOUNDING ->
                if (pages.isNotEmpty() || getSystemService(PowerManager::class.java).isInteractive) show(now)
            // It was low for as long as someone was at it.
            WakePhase.HUSHED -> if (pages.isEmpty()) {
                if (sound.isOn) sound.start(0)
                become(if (sound.isOn) WakePhase.SOUNDING else WakePhase.WAITING)
            }
            WakePhase.WAITING, WakePhase.SNOOZED -> Unit
        }
    }

    private fun hush() {
        if (ringing?.phase == WakePhase.SOUNDING) sound.hush()
        become(WakePhase.HUSHED)
    }

    /** Stays for as long as it takes to [tells] the account, which nobody else does. */
    private fun end(tells: Boolean = false) {
        handler.removeCallbacksAndMessages(null)
        sound.stop()
        ringing = null
        tell()
        if (tells && WakeCourier.send(applicationContext, onBack = ::leave)) showInFront(notices.off()) else leave()
    }

    private fun leave() {
        if (ringing != null) return
        lock?.takeIf(PowerManager.WakeLock::isHeld)?.release()
        lock = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        sound.stop()
        lock?.takeIf(PowerManager.WakeLock::isHeld)?.release()
        ringing = null
        current = null
        super.onDestroy()
    }

    companion object {
        const val OFF = "com.dutyit.app.wake.OFF"
        const val SNOOZE = "com.dutyit.app.wake.SNOOZE"
        private const val NOTICE = 0x0AC1
        private const val LONGEST = 30 * 60_000L

        private var current: WakeService? = null

        /** What rings right now. All of this happens on the main thread. */
        internal var ringing: Ringing? = null
            private set

        /** Those that show it. */
        internal val watchers = mutableSetOf<() -> Unit>()

        /** What is on the display of the app, which shows by itself what rings. */
        private val pages = mutableSetOf<Activity>()

        internal fun onShown(page: Activity) {
            if (pages.add(page) && pages.size == 1) current?.followPages()
        }

        internal fun onHidden(page: Activity) {
            if (pages.remove(page) && pages.isEmpty()) current?.followPages()
        }

        internal fun tell() = watchers.toList().forEach { it() }

        internal fun hush() = current?.hush() ?: Unit

        internal fun snooze() = current?.snooze() ?: Unit

        /**
         * They are up: nothing of this alarm rings any more. [question] is there to ask once more
         * in a while. One tried out may be turned off for not being heard, and what the account
         * said [isKnown] to it.
         */
        internal fun off(
            context: Context,
            key: String,
            question: WakeAlarm? = null,
            isHeard: Boolean = true,
            isKnown: Boolean = false,
        ) {
            val now = System.currentTimeMillis()
            val clock = WakeClock(context)
            // One that rings can be turned off even if the roster has lost it since.
            val alarm = clock.book.find(key) ?: ringing?.ring?.alarm?.takeIf { it.key == key } ?: return
            clock.change(now) { book ->
                val off = if (isHeard) book.off(alarm, now, isKnown) else book.forget(key)
                if (question == null) off else off.add(question, now)
            }
            val owes = clock.book.owesAnswer(now)
            if (owes) WakeJob.plan(context)
            if (ringing?.ring?.alarm?.key == key) current?.end(tells = owes)
        }
    }
}
