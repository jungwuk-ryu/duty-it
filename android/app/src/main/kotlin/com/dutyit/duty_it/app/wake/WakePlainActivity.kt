package com.dutyit.app.wake

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextClock
import android.widget.TextView
import kotlin.math.roundToInt

/**
 * Turns an alarm off where the app's own page cannot be drawn: on a phone that restarted at night
 * and was not unlocked since, everything the app has is still locked away.
 */
class WakePlainActivity : Activity() {
    private val watcher = ::show

    override fun onCreate(savedInstanceState: Bundle?) {
        showOverLock()
        super.onCreate(savedInstanceState)
        WakeService.watchers += watcher
        show()
    }

    override fun onStart() {
        super.onStart()
        WakeService.onShown(this)
    }

    override fun onStop() {
        super.onStop()
        WakeService.onHidden(this)
    }

    override fun onDestroy() {
        WakeService.watchers -= watcher
        super.onDestroy()
    }

    private fun show() {
        keepDisplayOn()
        val (ring, phase) = WakeService.ringing ?: return finishAndRemoveTask()
        val alarm = ring.alarm
        val next = ring.next
        val isWaiting = phase.isQuiet && next != null
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(72), dp(24), dp(24))
            addView(text(alarm.title, 18f))
            addView(
                TextClock(context).apply {
                    format12Hour = "HH:mm"
                    format24Hour = "HH:mm"
                    textSize = 88f
                    gravity = Gravity.CENTER
                    setTextColor(Color.WHITE)
                },
            )
            addView(text(if (isWaiting) "${WakeNotices.clockOf(next!!)}에 다시 울려요" else alarm.text, 16f))
            addView(View(context), LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(button("끄기", isMain = true) { WakeService.off(context, alarm.key) })
            ring.snooze?.takeUnless { isWaiting }?.let {
                addView(button(it, isMain = false) { WakeService.snooze() })
            }
        }
        setContentView(
            FrameLayout(this).apply {
                // Clear of the bars of the system, which would otherwise take the place of the padding.
                fitsSystemWindows = true
                addView(page)
            },
        )
    }

    private fun text(words: String, size: Float) = TextView(this).apply {
        text = words
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.WHITE)
    }

    private fun button(words: String, isMain: Boolean, onTap: () -> Unit) = Button(this).apply {
        text = words
        textSize = 18f
        isAllCaps = false
        typeface = Typeface.DEFAULT_BOLD
        stateListAnimator = null
        setTextColor(if (isMain) Color.rgb(0x14, 0x1A, 0x33) else Color.WHITE)
        background = GradientDrawable().apply {
            cornerRadius = dp(20).toFloat()
            setColor(if (isMain) Color.WHITE else Color.TRANSPARENT)
        }
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(10) }
        minHeight = dp(60)
        setOnClickListener { onTap() }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).roundToInt()
}
