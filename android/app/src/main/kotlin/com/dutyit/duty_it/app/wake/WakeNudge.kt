package com.dutyit.app.wake

import android.content.Context
import com.dutyit.app.DataPush
import org.json.JSONObject

/**
 * An alarm that rings once more for who has not answered: somebody who gets up at the same time asks
 * for it, or the account has a tablet ring because the phone got no answer.
 */
internal data class WakeNudge(
    val day: String,
    val kind: String,
    /** The time of the alarm, not of the push. */
    val at: Long,
    /** Why it rings. */
    val words: String,
    /** Whether this device is not the one that rang. */
    val isForTablet: Boolean,
) {
    val key: String get() = "$day:$kind"

    /** What a tablet knows of an alarm of the phone. */
    private val alarm
        get() = WakeAlarm(
            key = key,
            rings = listOf(at),
            title = when (kind) {
                "NAP" -> "낮잠 기상"
                "AFTER_NIGHT" -> "나이트 뒤 기상"
                else -> "기상 알람"
            },
            text = words,
            page = JSONObject().put("kind", kind).put("day", "${day}T00:00:00.000Z").toString(),
        )

    /** False where there is no such alarm to ring, and the words of the push have to do. */
    fun ring(context: Context, now: Long = System.currentTimeMillis()): Boolean {
        val clock = WakeClock(context)
        val book = clock.book
        val alarm = book.find(key)?.takeIf { it.rings.first() == at }
            ?: if (isForTablet) alarm else return false
        if (book.isAnswered(alarm)) {
            // That has not got through to whoever asks.
            if (book.owesAnswer(now)) WakeCourier.tell(context)
            return true
        }
        clock.change(now) { it.again(alarm, words, now) }
        val index = clock.book.find(key)?.rings.orEmpty().indexOf(now)
        return WakeReceiver.ring(context, key, index)
    }

    companion object {
        /** Null for any other push. */
        fun of(push: DataPush): WakeNudge? {
            val isForTablet = when (push.data["type"]) {
                "wake_nudge" -> false
                "wake_ring" -> true
                else -> return null
            }
            return WakeNudge(
                day = push.data["dutyDate"] ?: return null,
                kind = push.data["kind"] ?: return null,
                at = push.data["ringsAt"]?.toLongOrNull() ?: return null,
                words = (if (isForTablet) push.body else push.title).orEmpty(),
                isForTablet = isForTablet,
            )
        }
    }
}
