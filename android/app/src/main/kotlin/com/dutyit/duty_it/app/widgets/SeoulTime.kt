package com.dutyit.app.widgets

import java.util.Calendar
import java.util.GregorianCalendar
import java.util.Locale
import java.util.TimeZone

/** Moments, in epoch milliseconds, read as Korean days and times. Korea keeps one offset all year. */
internal object SeoulTime {
    const val MINUTE = 60_000L
    const val HOUR = 60 * MINUTE
    const val DAY = 24 * HOUR
    private const val OFFSET = 9 * HOUR
    private const val WEEKDAYS = "일월화수목금토"

    private val pattern = Regex(
        """^(\d{4})-(\d{2})-(\d{2})(?:[Tt ](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?)?\s*(Z|z|[+-]\d{2}(?::?\d{2})?)?$""",
    )

    /** A value without an offset is Korean wall time, and a bare date stands for its midnight. */
    fun parse(text: String?): Long? {
        val parts = pattern.find(text?.trim() ?: return null)?.groupValues ?: return null
        fun number(index: Int) = parts[index].toIntOrNull() ?: 0
        val millis = parts[7].padEnd(3, '0').take(3).toInt()
        val offset = when (val zone = parts[8]) {
            "" -> OFFSET
            "Z", "z" -> 0L
            else -> {
                val digits = zone.filter(Char::isDigit)
                val minutes = digits.take(2).toInt() * 60 + (digits.drop(2).toIntOrNull() ?: 0)
                (if (zone[0] == '-') -minutes else minutes) * MINUTE
            }
        }
        return utc(number(1), number(2), number(3)) + number(4) * HOUR + number(5) * MINUTE +
            number(6) * 1000L + millis - offset
    }

    /** A Korean date written with eight digits, such as `20261220`, at its midnight. */
    fun compactDate(text: String): Long? {
        val digits = text.filter { it in '0'..'9' }
        if (digits.length != 8) return null
        val month = digits.substring(4, 6).toInt()
        val day = digits.substring(6).toInt()
        // November 31 does not exist, and must not read as December 1.
        return (utc(digits.take(4).toInt(), month, day) - OFFSET).takeIf {
            field(it, Calendar.MONTH) == month - 1 && field(it, Calendar.DAY_OF_MONTH) == day
        }
    }

    private fun utc(year: Int, month: Int, day: Int): Long =
        GregorianCalendar(TimeZone.getTimeZone("UTC")).run {
            clear()
            set(year, month - 1, day)
            timeInMillis
        }

    private fun day(at: Long): Long = Math.floorDiv(at + OFFSET, DAY)

    private fun field(at: Long, name: Int): Int =
        GregorianCalendar(TimeZone.getTimeZone("UTC")).run {
            timeInMillis = at + OFFSET
            get(name)
        }

    /** The Korean midnight [plus] days after the one [at] began with. */
    fun midnight(at: Long, plus: Int = 0): Long = (day(at) + plus) * DAY - OFFSET

    /** Whole Korean days from the day of [now] to that of [at]. */
    fun daysUntil(at: Long, now: Long): Int = (day(at) - day(now)).toInt()

    /** Sunday is 0. */
    fun weekday(at: Long): Int = Math.floorMod(day(at) + 4, 7L).toInt()

    fun weekdayName(at: Long): String = WEEKDAYS[weekday(at)].toString()

    /** The month, from 1. */
    fun month(at: Long): Int = field(at, Calendar.MONTH) + 1

    /** The midnight that begins the month [plus] months after that of [at]. */
    fun monthStart(at: Long, plus: Int = 0): Long =
        utc(field(at, Calendar.YEAR), month(at) + plus, 1) - OFFSET

    /** Months from that of [now] to that of [at]. */
    fun monthsUntil(at: Long, now: Long): Int =
        (field(at, Calendar.YEAR) - field(now, Calendar.YEAR)) * 12 + month(at) - month(now)

    fun minuteOfDay(at: Long): Int = ((at - midnight(at)) / MINUTE).toInt()

    /** A time at midnight, or the minute before it, stands for the whole day. */
    fun isWholeDay(at: Long): Boolean = minuteOfDay(at).let { it == 0 || it == 24 * 60 - 1 }

    /** "18:00". */
    fun clock(at: Long): String =
        minuteOfDay(at).let { String.format(Locale.ROOT, "%02d:%02d", it / 60, it % 60) }

    fun dayOfMonth(at: Long): Int = field(at, Calendar.DAY_OF_MONTH)

    /** "12.18". */
    fun shortDay(at: Long): String = "${month(at)}.${dayOfMonth(at)}"

    /** "12.18 금". */
    fun dayAndWeekday(at: Long): String = "${shortDay(at)} ${weekdayName(at)}"

    /** "2026-12-18", as the API takes it. */
    fun isoDate(at: Long): String = String.format(
        Locale.ROOT, "%04d-%02d-%02d",
        field(at, Calendar.YEAR), month(at), dayOfMonth(at),
    )
}
