package com.dutyit.app.widgets

import android.util.Base64
import org.json.JSONObject

/** What there is to do until the D-day from a moment on: the Dart `WidgetDDayMoment`. */
internal data class DDayMoment(
    val at: Long,
    /** "근무 16번". Empty where the date is all there is. */
    val line: String,
    /**
     * A letter for each day until then: a shift by its kind, in capitals until it is over, "s" for
     * standby, "o" for a day off.
     */
    val marks: String,
) {
    companion object {
        fun of(json: JSONObject): DDayMoment? {
            return DDayMoment(
                at = json.time("at") ?: return null,
                line = json.text("line").orEmpty(),
                marks = json.text("marks").orEmpty(),
            )
        }
    }
}

/** What stands beside the day, as its file is. */
internal class DDayPicture(val file: ByteArray, val isPhoto: Boolean)

/** What the widget says at a moment. */
internal data class DDayFace(
    /** "제주 여행", or what there is to do where there is no day. */
    val name: String,
    /** "근무 16번", or the date. */
    val line: String,
    /** "D-25", or "D-DAY" on the day itself. Empty while there is none. */
    val figure: String = "",
    val marks: String = "",
    val picture: DDayPicture? = null,
    /** "1월 27일", to be read out. */
    val date: String = "",
) {
    companion object {
        /** Nothing has come from the app yet. */
        val unopened = DDayFace("앱을 한 번 열면 표시", "디데이")
    }
}

/** The D-day as the app leaves it: the Dart `WidgetDDay`. */
internal class DDayFile private constructor(
    private val day: Long?,
    private val name: String,
    moments: List<DDayMoment>,
    /** What was worked out holds no longer from then on. */
    private val until: Long?,
    private val picture: DDayPicture?,
    /** What it says while there is none. */
    private val none: DDayFace,
) {
    private val moments = moments.sortedBy { it.at }

    /** When something else is to be said, besides at midnight. */
    val changes: List<Long> get() = moments.map { it.at }

    /**
     * [isTimely] is false on a phone that may not draw it again at midnight. There it gives the date,
     * which stays right.
     */
    fun face(now: Long, hidesNames: Boolean, isTimely: Boolean = true): DDayFace {
        val day = day ?: return none
        val left = SeoulTime.daysUntil(day, now)
        if (left < 0) return none
        val date = "${SeoulTime.month(day)}월 ${SeoulTime.dayOfMonth(day)}일"
        val weekday = SeoulTime.weekdayName(day)
        val moment = moments.lastOrNull { it.at <= now }
            ?.takeIf { isTimely && left > 0 && (until == null || now < until) }
        return DDayFace(
            name = if (hidesNames) HIDDEN_NAME else name,
            line = when {
                !isTimely -> "${weekday}요일"
                else -> moment?.line?.takeIf(String::isNotEmpty) ?: "$date ($weekday)"
            },
            figure = when {
                !isTimely -> SeoulTime.shortDay(day)
                left == 0 -> "D-DAY"
                else -> "D-$left"
            },
            marks = moment?.marks.orEmpty(),
            picture = picture?.takeUnless { hidesNames && it.isPhoto },
            date = date,
        )
    }

    companion object {
        const val LINK = "dutyit://d-day"
        private const val HIDDEN_NAME = "디데이"

        fun of(json: JSONObject?): DDayFile? {
            if (json == null || !json.supportedWidgetFormat()) return null
            return DDayFile(
                day = json.time("date"),
                name = json.text("name") ?: HIDDEN_NAME,
                moments = json.children("moments").mapNotNull(DDayMoment::of),
                until = json.time("until"),
                // One that may be a photo is hidden like one.
                picture = json.text("picture")?.let(::decoded)
                    ?.let { DDayPicture(it, isPhoto = json.optBoolean("isPhoto", true)) },
                none = DDayFace(
                    name = json.text("title") ?: return null, line = json.text("text").orEmpty(),
                ),
            )
        }

        private fun decoded(text: String): ByteArray? = try {
            Base64.decode(text, Base64.DEFAULT)
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}
