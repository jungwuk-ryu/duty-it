package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject

/** Two balls that overlap, mine and a friend's: each from its light side to its dark one. */
internal data class TogetherColors(val mine: Pair<Int, Int>, val theirs: Pair<Int, Int>) {
    companion object {
        /** For a file whose colours the widget cannot read. */
        private val usual = TogetherColors(0xEE7468 to 0xBE362D, 0x8971BA to 0x654B9E)

        fun of(json: JSONArray): TogetherColors {
            val codes = (0 until json.length()).map { json.optInt(it, -1) }.filter { it in 0..0xFFFFFF }
            if (codes.size != 4) return usual
            return TogetherColors(codes[0] to codes[1], codes[2] to codes[3])
        }
    }
}

/** A day to come that friends and I have all of off: the Dart `WidgetTogetherDay`. */
internal data class TogetherDay(
    val day: Long,
    /** So late on the day itself, little is left of it to spend together. */
    val until: Long,
    /** "김서연님과 같이 쉬어요". */
    val text: String,
    val plainText: String,
    val colors: TogetherColors,
) {
    companion object {
        fun of(json: JSONObject): TogetherDay? {
            return TogetherDay(
                day = json.time("day") ?: return null,
                until = json.time("until") ?: return null,
                text = json.text("text") ?: return null,
                plainText = json.text("hiddenText") ?: "친구와 같이 쉬어요",
                colors = TogetherColors.of(json.optJSONArray("colors") ?: JSONArray()),
            )
        }
    }
}

/** What the widget says at a moment. */
internal data class TogetherFace(
    /** "내일 · 목요일", "D-4 · 월요일". */
    val title: String,
    val text: String,
    /** The day of the month, where the balls meet. Empty while there is none. */
    val number: String = "",
    /** Null while there is nobody to have a day off with. */
    val colors: TogetherColors? = null,
    /** "12월 31일", to be read out. */
    val date: String = "",
) {
    companion object {
        /** Nothing has come from the app yet. */
        val unopened = TogetherFace("앱을 한 번 열면 보여요", "같이 쉬는 날을 찾아 드려요")
    }
}

/** The days off with friends as the app leaves them: the Dart `WidgetTogether`. */
internal class TogetherFile(
    days: List<TogetherDay>,
    /** What it says once there is no day left. */
    private val last: TogetherFace,
) {
    private val days = days.sortedBy { it.day }

    /** When a day gives way to the next one, besides at midnight. */
    val changes: List<Long> get() = days.map { it.until }

    /**
     * [isTimely] is false on a phone that may not draw it again at midnight. There it gives the date,
     * which stays right.
     */
    fun face(now: Long, hidesNames: Boolean, isTimely: Boolean = true): TogetherFace {
        val next = days.find { now < it.until } ?: return last
        val daysLeft = SeoulTime.daysUntil(next.day, now)
        val day = when {
            !isTimely -> SeoulTime.shortDay(next.day)
            daysLeft <= 0 -> "오늘"
            daysLeft == 1 -> "내일"
            else -> "D-$daysLeft"
        }
        val number = SeoulTime.dayOfMonth(next.day)
        return TogetherFace(
            title = "$day · ${SeoulTime.weekdayName(next.day)}요일",
            text = if (hidesNames) next.plainText else next.text,
            number = "$number",
            colors = next.colors,
            date = "${SeoulTime.month(next.day)}월 ${number}일",
        )
    }

    companion object {
        const val LINK = "dutyit://together"

        fun of(json: JSONObject?): TogetherFile? {
            if (json == null || !json.supportedWidgetFormat()) return null
            return TogetherFile(
                json.children("days").mapNotNull(TogetherDay::of),
                TogetherFace(
                    title = json.text("title") ?: return null,
                    text = json.text("text").orEmpty(),
                    colors = json.optJSONArray("colors")?.let(TogetherColors::of),
                ),
            )
        }
    }
}
