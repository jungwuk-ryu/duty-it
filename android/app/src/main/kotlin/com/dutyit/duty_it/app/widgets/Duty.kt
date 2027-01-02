package com.dutyit.app.widgets

import org.json.JSONObject
import java.util.Locale

/** What a duty is, as the app's `DutyKind` has it. */
internal enum class DutyKind {
    DAY, EVENING, NIGHT, EDUCATION, OFF, LEAVE, CALL,

    /** A letter nobody explained, or a kind newer than this widget. */
    UNKNOWN;

    companion object {
        fun of(code: String?): DutyKind =
            entries.find { it.name.lowercase(Locale.ROOT) == code } ?: UNKNOWN
    }
}

/** A day of the roster, or a holiday with nothing entered. */
internal data class DutyDay(
    val day: Long,
    /** What the ward writes for the duty; empty when nothing is entered. */
    val letter: String,
    val name: String,
    val kind: DutyKind,
    /** The hours of a shift that has set ones. */
    val shift: Shift?,
    /** A day off to oneself: not one a night is slept away on. */
    val isFree: Boolean,
    val isHoliday: Boolean,
    /**
     * The colours somebody gave it: its top, its bottom and its letter, each in the light and in the
     * dark. Null for those of its kind.
     */
    val tone: List<Int>? = null,
) {
    class Shift(
        val name: String,
        val start: Long,
        val end: Long,
        /** When to set out for it, where the app knows how long the way takes. */
        val leave: Long?,
    )

    val isEntered: Boolean get() = letter.isNotEmpty()

    companion object {
        fun of(json: JSONObject): DutyDay? {
            val letter = json.text("letter").orEmpty()
            val name = json.text("name") ?: letter
            val start = json.time("start")
            val end = json.time("end")
            return DutyDay(
                day = json.time("day") ?: return null,
                letter = letter,
                name = name,
                kind = DutyKind.of(json.text("kind")),
                shift = if (start != null && end != null && start < end) {
                    Shift(name, start, end, leave = json.time("leave")?.takeIf { it < start })
                } else {
                    null
                },
                isFree = json.flag("isFree") ?: false,
                isHoliday = json.flag("isHoliday") ?: false,
                tone = tone(json),
            )
        }

        private fun tone(json: JSONObject): List<Int>? {
            val colors = json.optJSONArray("tone")?.takeIf { it.length() == 6 } ?: return null
            return List(6) { OPAQUE or colors.optInt(it) }
        }

        private const val OPAQUE = 0xFF shl 24
    }
}

/** What the app's own card says from [from] on. */
internal data class DutyCard(
    val from: Long,
    val title: String,
    val detail: String,
    /** "출발까지", with [to] to count down to. */
    val label: String,
    val to: Long?,
    /** Nothing is entered from here on: a tap leads to putting it in. */
    val isEmpty: Boolean,
) {
    val link: String get() = if (isEmpty) DutyFile.ADD_LINK else DutyFile.LINK

    companion object {
        /** Nothing has come from the app yet. */
        val unopened = DutyCard(
            from = 0, title = "앱을 한 번 열면 표시", detail = "내 근무",
            label = "", to = null, isEmpty = false,
        )

        fun of(json: JSONObject): DutyCard? {
            return DutyCard(
                from = json.time("from") ?: return null,
                title = json.text("title") ?: return null,
                detail = json.text("detail").orEmpty(),
                label = json.text("label").orEmpty(),
                to = json.time("to"),
                isEmpty = json.flag("isEmpty") ?: false,
            )
        }
    }
}

/**
 * The next duty, in the smaller sizes.
 *
 * A phone that saves its battery may draw a widget late. So none of this says "today": it gives the
 * date, which stays right, and leaves what is left of the time to a clock that runs by itself. Where
 * the app may not even be woken, it says the time of day, and nothing about now.
 */
internal data class NextDuty(
    /** "다음 근무" or "근무 중"; empty where there is only a sentence to say. */
    val state: String = "",
    /** "12.28 월", unless that is the [figure]. */
    val date: String = "",
    val title: String,
    /** "23:00 – 07:00". */
    val text: String,
    /** What the clock runs down to. */
    val to: Long? = null,
    /** What stands large in place of the clock. */
    val figure: String = "",
    /** What the clock or the figure is of: "출발까지". */
    val caption: String = "",
    val link: String = DutyFile.LINK,
) {
    /** Whether the clock has given way to a word. */
    val isSoon: Boolean get() = figure == SOON_WORD

    /** What there is time left until. */
    private enum class Goal(val label: String, val soon: String) {
        END("퇴근까지", "퇴근"), LEAVE("출발까지", "출발"), START("시작까지", "시작")
    }

    companion object {
        /** So long before the end the clock gives way to a word: it must not run below zero. */
        const val SOON = 10 * SeoulTime.MINUTE
        private const val SOON_WORD = "곧"

        fun of(card: DutyCard) = NextDuty(title = card.title, text = card.detail, link = card.link)

        /** [isTimely] is false on a phone that may not draw it again when its time has come. */
        fun of(shift: DutyDay.Shift, card: DutyCard, now: Long, isTimely: Boolean): NextDuty {
            val isOn = shift.start <= now
            val (goal, to) = when {
                isOn -> Goal.END to shift.end
                // The way there comes first, once the app counts down to it.
                card.to != null && card.to > now && card.to < shift.start -> Goal.LEAVE to card.to
                else -> Goal.START to shift.start
            }
            val date = SeoulTime.dayAndWeekday(shift.start)
            val isFar = to - now > SeoulTime.DAY
            val duty = NextDuty(
                state = if (!isOn) "다음 근무" else if (isTimely) "근무 중" else "근무",
                date = if ((isOn && isTimely) || isFar) "" else date,
                title = shift.name,
                text = "${SeoulTime.clock(shift.start)} – ${SeoulTime.clock(shift.end)}",
            )
            return when {
                isFar && !isOn -> duty.copy(figure = date)
                !isTimely -> duty.copy(figure = SeoulTime.clock(to), caption = goal.label.removeSuffix("까지"))
                to - now <= SOON -> duty.copy(figure = SOON_WORD, caption = goal.soon)
                else -> duty.copy(to = to, caption = goal.label)
            }
        }
    }
}

/**
 * The next duty in the notification shade, for who keeps it there. It says what the smallest widget
 * does, and no more than that about today.
 */
internal data class DutyNotice(
    /** Which duty it is about; 0 for a sentence. One swiped away does not come back until the next. */
    val about: Long,
    /** "나이트 23:00–07:00". */
    val title: String,
    /** "12.28 월 · 22:20 출발". */
    val text: String,
    /** What [to] is counted down to, "출발까지", or what it is time for. */
    val label: String = "",
    val to: Long? = null,
    /** The day it is about, null beside a sentence. */
    val day: DutyDay? = null,
    val link: String,
) {
    companion object {
        fun of(next: NextDuty) = DutyNotice(about = 0, title = next.title, text = next.text, link = next.link)

        /** [next] is what a widget says of the [shift] on [day]. */
        fun of(day: DutyDay, shift: DutyDay.Shift, next: NextDuty, now: Long, isTimely: Boolean): DutyNotice {
            val hours = "${SeoulTime.clock(shift.start)}–${SeoulTime.clock(shift.end)}"
            val isOn = shift.start <= now && isTimely
            // Told late, it is still when to leave.
            val leave = shift.leave?.takeIf { it > now || !isTimely }?.let { "${SeoulTime.clock(it)} 출발" }
            return DutyNotice(
                about = shift.start,
                title = if (isOn) "${shift.name} 근무 중" else "${shift.name} $hours",
                text = if (isOn) hours
                else listOfNotNull(SeoulTime.dayAndWeekday(shift.start), leave).joinToString(" · "),
                label = when {
                    next.isSoon -> "${next.figure} ${next.caption}"
                    next.to != null -> next.caption
                    else -> ""
                },
                to = next.to, day = day, link = next.link,
            )
        }
    }
}

/** One day in a grid. */
internal data class DutyCell(
    val day: Long,
    val number: Int,
    /** Null when nothing is entered. */
    val duty: DutyDay?,
    /** A Sunday or a holiday. */
    val isRed: Boolean,
    val isSaturday: Boolean,
    val isToday: Boolean,
    /** Over already, or of another month. */
    val isFaded: Boolean,
    /** The same duty goes on from the day before, or to the day after: they share one bar. */
    val joinsPrevious: Boolean = false,
    val joinsNext: Boolean = false,
) {
    fun goesOnTo(next: DutyCell): Boolean = duty != null && next.duty != null &&
        duty.letter == next.duty.letter && duty.kind == next.duty.kind

    /** What a screen reader says. */
    val spoken: String
        get() = listOfNotNull(
            "${SeoulTime.dayAndWeekday(day)}요일", "오늘".takeIf { isToday }, duty?.name ?: "근무 없음",
        ).joinToString(", ")
}

/** A month, where there is room for one. */
internal class DutyMonth(
    val first: Long,
    /** "12월". */
    val title: String,
    /** "나이트 5 · 쉬는 날 9", once all of it is entered. */
    val note: String,
    val weeks: List<List<DutyCell>>,
    val isEmpty: Boolean,
    /** How many months from this one it is, and whether there are any beside it. */
    val offset: Int,
    val hasPrevious: Boolean,
    val hasNext: Boolean,
)

/** Which month a widget was turned to, on that day only. */
internal data class DutyPage(val offset: Int, val day: Long) {
    fun offset(now: Long): Int = if (SeoulTime.daysUntil(day, now) == 0) offset else 0
}

/** The roster as the app leaves it: the Dart `WidgetDuty`. */
internal class DutyFile(
    days: List<DutyDay>,
    cards: List<DutyCard>,
    /** What a month adds up to, by its first day. */
    private val notes: Map<Long, String>,
) {
    private val days = days.associateBy { it.day }

    /** The first is of the day the app wrote them. */
    private val cards = cards.sortedBy { it.from }
    private val shifts = days.mapNotNull { it.shift }.sortedBy { it.start }

    fun card(now: Long): DutyCard = cards.lastOrNull { it.from <= now } ?: cards.first()

    fun next(now: Long, isTimely: Boolean = true): NextDuty {
        val card = card(now)
        val shift = shifts.firstOrNull { it.end > now }
        return when {
            shift != null -> NextDuty.of(shift, card, now, isTimely)
            // What the app says last is a sentence that stays right.
            card.isEmpty || card == cards.last() -> NextDuty.of(card)
            else -> NextDuty(title = "다음 근무 미정", text = "근무표가 나왔으면 눌러서 넣기", link = ADD_LINK)
        }
    }

    fun notice(now: Long, isTimely: Boolean = true): DutyNotice {
        val next = next(now, isTimely)
        val shift = shifts.firstOrNull { it.end > now } ?: return DutyNotice.of(next)
        val day = days.values.first { it.shift == shift }
        return DutyNotice.of(day, shift, next, now, isTimely)
    }

    /** When [next] says something else. */
    val changes: List<Long> by lazy {
        cards.flatMap { listOfNotNull(it.from, it.to?.minus(NextDuty.SOON)) } + shifts.flatMap {
            listOf(it.start - SeoulTime.DAY, it.start - NextDuty.SOON, it.start, it.end - NextDuty.SOON, it.end)
        }
    }

    // Days.

    /** The next day off to oneself: "다음 쉬는 날 31일". */
    fun nextFree(now: Long): String {
        val day = (1..14).map { SeoulTime.midnight(now, it) }.find { days[it]?.isFree == true } ?: return ""
        val month = SeoulTime.month(day)
        val isThisMonth = month == SeoulTime.month(now)
        return "다음 쉬는 날 ${if (isThisMonth) "" else "${month}월 "}${SeoulTime.dayOfMonth(day)}일"
    }

    /** Seven days from today. */
    fun week(now: Long): List<DutyCell> = row(SeoulTime.midnight(now), now) { false }

    /** This week, from its Sunday, and those after it. */
    fun weeks(now: Long, count: Int): List<List<DutyCell>> {
        val today = SeoulTime.midnight(now)
        return (0 until count).map { week ->
            row(SeoulTime.midnight(sunday(today), week * 7), now) { it < today }
        }
    }

    /** "12월", or "12월–1월" where the weeks reach into the next. */
    fun weeksTitle(now: Long, count: Int): String {
        val month = SeoulTime.month(now)
        val last = SeoulTime.month(SeoulTime.midnight(sunday(now), count * 7 - 1))
        return if (month == last) "${month}월" else "${month}월–${last}월"
    }

    /**
     * The month [offset] months from now, as far as there is any to turn to: from the one before
     * this to the first with nothing in it.
     */
    fun month(now: Long, offset: Int = 0): DutyMonth {
        val lastDuty = days.values.filter { it.isEntered }.maxOfOrNull { it.day } ?: now
        val furthest = maxOf(0, SeoulTime.monthsUntil(lastDuty, now) + 1)
        val shown = offset.coerceIn(-1, furthest)
        val first = SeoulTime.monthStart(now, shown)
        val next = SeoulTime.monthStart(now, shown + 1)
        val weeks = generateSequence(sunday(first)) { SeoulTime.midnight(it, 7) }.takeWhile { it < next }
            .map { sunday -> row(sunday, now) { it < first || it >= next } }.toList()
        return DutyMonth(
            first = first, title = "${SeoulTime.month(first)}월", note = notes[first].orEmpty(),
            weeks = weeks, isEmpty = weeks.flatten().none { !it.isFaded && it.duty != null },
            offset = shown, hasPrevious = shown > -1, hasNext = shown < furthest,
        )
    }

    private fun sunday(at: Long): Long = SeoulTime.midnight(at, -SeoulTime.weekday(at))

    private fun row(from: Long, now: Long, isFaded: (Long) -> Boolean): List<DutyCell> {
        val cells = (0..6).map { cell(SeoulTime.midnight(from, it), now, isFaded) }
        return cells.mapIndexed { index, cell ->
            cell.copy(
                joinsPrevious = index > 0 && cells[index - 1].goesOnTo(cell),
                joinsNext = index < 6 && cell.goesOnTo(cells[index + 1]),
            )
        }
    }

    private fun cell(day: Long, now: Long, isFaded: (Long) -> Boolean): DutyCell {
        val entry = days[day]
        val weekday = SeoulTime.weekday(day)
        val isRed = weekday == 0 || entry?.isHoliday == true
        return DutyCell(
            day = day, number = SeoulTime.dayOfMonth(day), duty = entry?.takeIf { it.isEntered },
            isRed = isRed, isSaturday = weekday == 6 && !isRed,
            isToday = day == SeoulTime.midnight(now), isFaded = isFaded(day),
        )
    }

    companion object {
        const val LINK = "dutyit://duty"

        /** To put duties in, from the first day without one on. */
        const val ADD_LINK = "$LINK?add=1"

        fun link(day: Long, adds: Boolean = false): String =
            "$LINK?date=${SeoulTime.isoDate(day)}${if (adds) "&add=1" else ""}"

        fun of(json: JSONObject?): DutyFile? {
            if (json == null || !json.supportedWidgetFormat()) return null
            val cards = json.children("moments").mapNotNull(DutyCard::of).ifEmpty { return null }
            val notes = json.children("months").mapNotNull {
                val first = SeoulTime.parse("${it.text("month")}-01") ?: return@mapNotNull null
                first to it.text("note").orEmpty()
            }
            return DutyFile(json.children("days").mapNotNull(DutyDay::of), cards, notes.toMap())
        }
    }
}

/** The sky behind the next duty through the day, as the app's own card has it. */
internal enum class DutySky(private val startMinute: Int, /** Letters on it are dark. */ val isLight: Boolean) {
    NIGHT(19 * 60, false), DAWN(6 * 60, false), DAY(7 * 60 + 43, true),
    AFTERNOON(15 * 60, true), DUSK(17 * 60 + 20, false);

    companion object {
        fun at(now: Long): DutySky {
            val minute = SeoulTime.minuteOfDay(now)
            return entries.filter { it.startMinute <= minute }.maxByOrNull { it.startMinute } ?: NIGHT
        }

        /** The moment after [now] it changes at, unless midnight comes first. */
        fun nextChange(now: Long): Long? = entries
            .map { SeoulTime.midnight(now) + it.startMinute * SeoulTime.MINUTE }.filter { it > now }.minOrNull()
    }
}
