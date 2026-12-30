package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/** What kind of entry it is, by which it has its colours: the app's `CalendarTone`. */
internal enum class UnderTone {
    APPLICATION, DEADLINE, EVENT, OPENING, NEUTRAL;

    companion object {
        /** One newer than this widget has no colours of its own. */
        fun of(code: String?): UnderTone =
            entries.find { it.name.lowercase(Locale.ROOT) == code } ?: NEUTRAL
    }
}

/** An appointment, an application or a bookmark over its days. */
internal class UnderEntry(
    val first: Long,
    val last: Long,
    val tone: UnderTone,
    /**
     * What may stand for it by the room there is, the best first. Where not even the last fits,
     * letters leave its end.
     */
    val names: List<String>,
    /** "채용 마감 이음병원". */
    val spoken: String,
    /** How many entries it stands for. */
    val count: Int,
) {
    fun isOn(day: Long): Boolean = day in first..last

    companion object {
        fun of(json: JSONObject): UnderEntry? {
            val names = json.opt("names") as? JSONArray ?: return null
            val shown = (0 until names.length()).mapNotNull { (names.opt(it) as? String)?.trim()?.ifEmpty { null } }
            return UnderEntry(
                first = json.time("from") ?: return null,
                last = json.time("to") ?: return null,
                tone = UnderTone.of(json.text("tone")),
                names = shown.ifEmpty { return null },
                spoken = json.text("spoken") ?: shown.first(),
                count = json.number("count")?.toInt()?.coerceAtLeast(1) ?: 1,
            ).takeIf { it.first <= it.last }
        }
    }
}

/** A name in a line of a week. */
internal class UnderMark(
    val entry: UnderEntry,
    /** The columns it covers, from Sunday at 0. */
    val first: Int,
    val last: Int,
    /** Whether it goes on from the week before, or into the one after. */
    val fromBefore: Boolean,
    val goesOn: Boolean,
)

/**
 * The names a week has room for under its duties, and how many entries each day leaves out: the
 * app's `DutyWeekMarks`.
 */
internal class UnderWeek private constructor(val lines: List<List<UnderMark>>, val left: List<Int>) {
    companion object {
        /**
         * Sets the [entries] of the seven [days] into so many [lines], in the order they come in.
         * Only the [columns] have anything under them.
         */
        fun of(entries: List<UnderEntry>, days: List<Long>, lines: Int, columns: IntRange = 0..6): UnderWeek {
            val grid = List(lines) { arrayOfNulls<UnderEntry>(days.size) }
            val left = IntArray(days.size)
            for (entry in entries) {
                val covered = columns.filter { entry.isOn(days[it]) }.ifEmpty { continue }
                val line = grid.find { cells -> covered.all { cells[it] == null } }
                for (column in covered) if (line == null) left[column] += entry.count else line[column] = entry
            }
            return UnderWeek(grid.map { marks(it, days) }, left.toList())
        }

        private fun marks(cells: Array<UnderEntry?>, days: List<Long>): List<UnderMark> =
            cells.indices.mapNotNull { column ->
                val entry = cells[column] ?: return@mapNotNull null
                if (column > 0 && cells[column - 1] === entry) return@mapNotNull null
                var last = column
                while (last < cells.lastIndex && cells[last + 1] === entry) last++
                UnderMark(entry, column, last, entry.first < days[column], entry.last > days[last])
            }
    }
}

/** A day of a friend's roster, as far as they show it. */
internal data class UnderFriendDay(
    val letter: String,
    val name: String,
    val isOff: Boolean,
    /** I have it off as well. */
    val isShared: Boolean,
)

/** What stands together on a friend's line. */
internal class UnderRun(val duty: UnderFriendDay, val columns: IntRange)

/** A friend whose duties stand under mine. */
internal class UnderFriend(
    /** "아래는 김서연님 근무". */
    val title: String,
    val plainTitle: String,
    /** "김서연님". */
    val name: String,
    val plainName: String,
    /** The light and the dark one of the friend's own colour. */
    val colors: Pair<Int, Int>,
    val days: Map<Long, UnderFriendDay>,
) {
    /** Work of one kind runs together, days off stand alone. A day nobody knows of has nothing. */
    fun runs(cells: List<DutyCell>): List<UnderRun> {
        val runs = mutableListOf<UnderRun>()
        cells.forEachIndexed { column, cell ->
            val duty = days[cell.day] ?: return@forEachIndexed
            val run = runs.lastOrNull()
            val joins = run != null && run.columns.last == column - 1 && !duty.isOff && !run.duty.isOff &&
                run.duty.letter == duty.letter && run.duty.name == duty.name &&
                cells[run.columns.first].isFaded == cell.isFaded
            if (joins) runs[runs.lastIndex] = UnderRun(run!!.duty, run.columns.first..column)
            else runs += UnderRun(duty, column..column)
        }
        return runs
    }

    companion object {
        /** For a file whose colours the widget cannot read. */
        private val usual = 0x8971BA to 0x654B9E

        fun of(json: JSONObject): UnderFriend? {
            val codes = (json.opt("colors") as? JSONArray)?.let { all ->
                (0 until all.length()).map { all.optInt(it, -1) }.filter { it in 0..0xFFFFFF }
            }.orEmpty()
            val days = json.children("days").mapNotNull {
                val day = it.time("day") ?: return@mapNotNull null
                val letter = it.text("letter") ?: return@mapNotNull null
                day to UnderFriendDay(
                    letter = letter, name = it.text("name") ?: letter,
                    isOff = it.flag("isOff") ?: false, isShared = it.flag("isShared") ?: false,
                )
            }
            return UnderFriend(
                title = json.text("title") ?: return null,
                plainTitle = json.text("hiddenTitle") ?: "아래는 친구 근무",
                name = json.text("name") ?: return null,
                plainName = json.text("hiddenName") ?: "친구",
                colors = if (codes.size == 2) codes[0] to codes[1] else usual,
                days = days.toMap(),
            )
        }
    }
}

/**
 * What stands under the duties where there are weeks of them: the Dart `WidgetUnderDuties`. Without
 * it, or with one it cannot use, the duties stand alone.
 */
internal sealed class UnderDuties {
    /** Whether there is anything on the [days]. */
    abstract fun isOn(days: List<Long>): Boolean

    /** What a [day] adds for a screen reader. */
    abstract fun spoken(day: Long, hidesNames: Boolean): String

    object Nothing : UnderDuties() {
        override fun isOn(days: List<Long>) = false

        override fun spoken(day: Long, hidesNames: Boolean) = ""
    }

    /** In the order they get their room. */
    class Entries(val entries: List<UnderEntry>) : UnderDuties() {
        override fun isOn(days: List<Long>) = entries.any { days.any(it::isOn) }

        override fun spoken(day: Long, hidesNames: Boolean): String {
            val found = entries.filter { it.isOn(day) }
            return if (hidesNames && found.isNotEmpty()) "일정 ${found.sumOf { it.count }}개"
            else found.joinToString(", ") { it.spoken }
        }
    }

    class Friend(val friend: UnderFriend) : UnderDuties() {
        override fun isOn(days: List<Long>) = days.any { it in friend.days }

        override fun spoken(day: Long, hidesNames: Boolean): String {
            val duty = friend.days[day] ?: return ""
            val name = if (hidesNames) friend.plainName else friend.name
            return "$name ${duty.name}${if (duty.isShared) ", 같이 쉬는 날" else ""}"
        }
    }

    companion object {
        fun of(json: JSONObject?): UnderDuties {
            if (json == null || !json.supportedWidgetFormat()) return Nothing
            json.child("friend")?.let(UnderFriend::of)?.let { return Friend(it) }
            return Entries(json.children("entries").mapNotNull(UnderEntry::of))
        }
    }
}
