package com.dutyit.app.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.dutyit.app.R

/**
 * Draws the roster. What a widget shows follows from the room it has, whichever of the three it was
 * added as: the next duty, seven days, a few weeks or a month.
 *
 * The colours of the days are left to the launcher to look up, which turns dark without the app.
 */
internal class DutyViews(
    context: Context,
    /** Null until the app has left one. */
    private val file: DutyFile?,
    /** What stands under the duties where there are weeks of them. */
    private val under: UnderDuties,
    private val hidesNames: Boolean,
    private val now: Long,
    /** False on a phone that may not draw a widget again when its time has come. */
    private val isTimely: Boolean,
) : WidgetDrawing(context) {
    /** Widget [id], turned to the month [page] months from now. */
    fun draw(id: Int, page: Int, options: Bundle, unplaced: Pair<Int, Int>): RemoteViews {
        val draw = { width: Int, height: Int ->
            when {
                width < WIDE -> next(width, height)
                height < WEEKS_HEIGHT -> weeks(width, height, count = 0)
                height < MONTH_HEIGHT -> weeks(width, height, count = (height / WEEK_HEIGHT).coerceIn(2, 4))
                else -> month(id, page, width, height)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                .orEmpty().filter { it.width > 0 && it.height > 0 }.sortedWith(compareBy({ it.width }, { it.height }))
                // All days of a month, once for each size, are a lot to send. What is drawn for one
                // is good for another that is hardly larger.
                .fold(emptyList<SizeF>()) { kept, size ->
                    val isKept = kept.any { size.width - it.width in 0f..4f && size.height - it.height in 0f..4f }
                    if (isKept) kept else kept + size
                }.take(MAX_SIZES)
            if (sizes.isNotEmpty()) {
                return RemoteViews(sizes.associateWith { draw(it.width.toInt(), it.height.toInt()) })
            }
        }
        return turned(options, unplaced, draw)
    }

    // The next duty.

    private fun next(width: Int, height: Int): RemoteViews {
        val duty = file?.next(now, isTimely) ?: NextDuty.of(DutyCard.unopened)
        val sky = DutySky.at(now)
        // From the least to the most there is to see: the last that has room is drawn.
        val faces = listOfNotNull(
            line(duty, sky, width, hasFigure = false),
            line(duty, sky, width, hasFigure = true).takeIf { width(it) <= width },
            face(duty, sky, width).apply { setViewVisibility(R.id.text, View.GONE) },
            face(duty, sky, width),
            face(duty, sky, width).apply {
                setImageViewResource(R.id.orb, if (sky.isLight) R.drawable.duty_sun else R.drawable.duty_moon)
                // Only where it does not get behind the words.
                setViewPadding(R.id.words, px(16f), px(14f), px(16f), px(39f))
            },
        )
        return faces.lastOrNull { height(it, width) <= height } ?: faces.first()
    }

    /** Two lines. Without [hasFigure] the second has the hours of the duty, which take less room. */
    private fun line(duty: NextDuty, sky: DutySky, width: Int, hasFigure: Boolean): RemoteViews =
        words(R.layout.widget_duty_short, duty, sky).apply {
            val isNotice = duty.state.isEmpty()
            val room = width - 28 - 7 - width(duty.title, 14f, TypedValue.COMPLEX_UNIT_SP)
            // Far ahead the date is the figure. It also says that it is not now.
            val date = duty.date.ifEmpty { if (hasFigure || duty.caption.isNotEmpty()) "" else duty.figure }
            // What has no room is left out, not cut off.
            val day = listOf(date.ifEmpty { duty.state }, date.substringBefore(' ')).firstOrNull {
                it.isNotEmpty() && width(it, 12f, TypedValue.COMPLEX_UNIT_SP, isBold = false) <= room
            }
            setTextViewText(R.id.state, day.orEmpty())
            setViewVisibility(R.id.state, visible(day != null))
            setInt(R.id.title, "setMaxLines", if (isNotice && !hasFigure) 2 else 1)

            if (!hasFigure) {
                setViewVisibility(R.id.clock, View.GONE)
                setViewVisibility(R.id.figure, View.GONE)
            }
            val caption = if (hasFigure) duty.caption.ifEmpty { duty.text } else if (isNotice) "" else duty.text
            setTextViewText(R.id.caption, caption)
            setViewVisibility(R.id.caption, visible(caption.isNotEmpty()))
            val stands = hasFigure && (duty.to != null || duty.figure.isNotEmpty())
            setViewPadding(R.id.caption, if (stands) px(7f) else 0, 0, 0, 0)
        }

    private fun face(duty: NextDuty, sky: DutySky, width: Int): RemoteViews =
        words(R.layout.widget_duty_next, duty, sky).apply {
            val isNotice = duty.state.isEmpty()
            val state = listOf(duty.state, duty.date).filter(String::isNotEmpty).joinToString(" · ")
            val fits = width(state, 12f, TypedValue.COMPLEX_UNIT_SP) <= width - 32
            setTextViewText(R.id.state, if (fits) state else duty.date.ifEmpty { duty.state })
            setViewVisibility(R.id.state, visible(!isNotice))
            setInt(R.id.title, "setMaxLines", if (isNotice) 2 else 1)
            setTextViewTextSize(R.id.title, TypedValue.COMPLEX_UNIT_SP, if (isNotice) 17f else 20f)
            setTextColor(R.id.text, (if (sky.isLight) DARK_INK else LIGHT_INK) and MUTED)
            val textSize = if (isNotice) 13f
            else listOf(13f, 12f, 11f).find { width(duty.text, it, TypedValue.COMPLEX_UNIT_SP, false) <= width - 32 }
            setTextViewText(R.id.text, whole(duty.text))
            setTextViewTextSize(R.id.text, TypedValue.COMPLEX_UNIT_SP, textSize ?: 13f)
            setInt(R.id.text, "setMaxLines", if (isNotice) 3 else 1)
            setViewVisibility(R.id.text, visible(textSize != null))

            setImageViewResource(
                R.id.orb, if (sky.isLight) R.drawable.duty_sun_small else R.drawable.duty_moon_small,
            )
            setViewPadding(R.id.words, px(16f), px(14f), px(16f), px(13f))
            // "23:59:59" and "12.28 월" are about four times as wide as they are high.
            val figure = ((width - 32) / 4f).coerceIn(16f, 28f)
            for (id in listOf(R.id.clock, R.id.figure)) {
                setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, figure)
            }
            setTextViewText(R.id.caption, duty.caption)
            setViewVisibility(R.id.caption, visible(duty.caption.isNotEmpty() && !isNotice))
        }

    /** What both have in common: the sky, the duty, and how long it is until then. */
    private fun words(layout: Int, duty: NextDuty, sky: DutySky): RemoteViews = views(layout).apply {
        setInt(android.R.id.background, "setBackgroundResource", background(sky))
        val ink = if (sky.isLight) DARK_INK else LIGHT_INK
        for (id in listOf(R.id.title, R.id.clock, R.id.figure)) setTextColor(id, ink)
        for (id in listOf(R.id.state, R.id.caption)) setTextColor(id, ink and MUTED)
        setTextViewText(R.id.title, whole(duty.title))

        countDown(duty.to)
        setTextViewText(R.id.figure, duty.figure)
        setViewVisibility(R.id.figure, visible(duty.figure.isNotEmpty()))
        opens(android.R.id.background, duty.link, SMALL)
    }

    /** The clock runs by itself down [to] then, and is gone where there is nothing to count. */
    private fun RemoteViews.countDown(to: Long?) {
        val base = to?.let { SystemClock.elapsedRealtime() + it - now }
        setChronometerCountDown(R.id.clock, true)
        setChronometer(R.id.clock, base ?: SystemClock.elapsedRealtime(), null, base != null)
        setViewVisibility(R.id.clock, visible(base != null))
    }

    private fun background(sky: DutySky): Int = when (sky) {
        DutySky.NIGHT -> R.drawable.duty_sky_night
        DutySky.DAWN -> R.drawable.duty_sky_dawn
        DutySky.DAY -> R.drawable.duty_sky_day
        DutySky.AFTERNOON -> R.drawable.duty_sky_afternoon
        DutySky.DUSK -> R.drawable.duty_sky_dusk
    }

    // Weeks and months.

    /** [count] weeks from this one's Sunday, or without any the seven days from today. */
    private fun weeks(width: Int, height: Int, count: Int): RemoteViews {
        val isStrip = count == 0
        val weeks = if (isStrip) file?.let { listOf(it.week(now)) } else file?.weeks(now, count)
        if (file == null || weeks == null || weeks.flatten().none { it.duty != null }) {
            val card = file?.card(now) ?: DutyCard.unopened
            return best(notices(MEDIUM, "내 근무", card.title, card.detail, card.link, WIDE), width, height)
        }
        val under = if (isStrip) UnderDuties.Nothing else under(weeks.flatten())
        return views(R.layout.widget_duty_weeks).apply {
            setViewVisibility(R.id.header, visible(!isStrip))
            if (!isStrip) {
                val title = file.weeksTitle(now, count)
                setTextViewText(R.id.title, title)
                val room = width - 40 - width(title, 15f, TypedValue.COMPLEX_UNIT_DIP)
                setTextViewText(R.id.note, titleOf(under, room) ?: file.nextFree(now))
            }
            val namesDays = isStrip && height >= NAMED_HEIGHT
            weekdays(if (namesDays) weeks.single() else emptyList())
            val rest = if (!isStrip) (height - 45) / count else height - (if (namesDays) 35 else 21)
            grid(weeks, (width - 24) / 7f, rest, MEDIUM, under)
            opens(android.R.id.background, DutyFile.LINK, MEDIUM)
        }
    }

    /**
     * What [notice] says, over the seven days from today. It lies in the notification shade, whose
     * ground it takes. Null while nothing is entered for these days.
     */
    fun week(notice: DutyNotice): RemoteViews? {
        val week = file?.week(now)?.takeIf { days -> days.any { it.duty != null } } ?: return null
        return views(R.layout.notice_duty).apply {
            setTextViewText(R.id.title, notice.title)
            setTextViewText(R.id.text, notice.text)
            setViewVisibility(R.id.left, visible(notice.label.isNotEmpty()))
            setTextViewText(R.id.caption, notice.label)
            countDown(notice.to)
            weekdays(week)
            grid(listOf(week), NOTICE_DAY, NOTICE_HEIGHT, DutyNotices.FROM, UnderDuties.Nothing)
        }
    }

    /** What stands under the duties of these [days]: they get the room of what is not there. */
    private fun under(days: List<DutyCell>): UnderDuties =
        if (under.isOn(days.map { it.day })) under else UnderDuties.Nothing

    /** Whose duties stand under mine, said in so much [room]. */
    private fun titleOf(under: UnderDuties, room: Int): String? {
        val friend = (under as? UnderDuties.Friend)?.friend ?: return null
        val fits = !hidesNames && width(friend.title, 13f, TypedValue.COMPLEX_UNIT_DIP) <= room
        return if (fits) friend.title else friend.plainTitle
    }

    private fun RemoteViews.weekdays(days: List<DutyCell>) {
        removeAllViews(R.id.weekdays)
        for (day in days) {
            val layout = when (SeoulTime.weekday(day.day)) {
                0 -> R.layout.widget_duty_weekday_sunday
                6 -> R.layout.widget_duty_weekday_saturday
                else -> R.layout.widget_duty_weekday
            }
            val name = views(layout).apply { setTextViewText(R.id.weekday, SeoulTime.weekdayName(day.day)) }
            addView(R.id.weekdays, name)
        }
        setViewVisibility(R.id.weekdays, visible(days.isNotEmpty()))
    }

    private fun month(id: Int, page: Int, width: Int, height: Int): RemoteViews {
        if (file == null) {
            val card = DutyCard.unopened
            return best(notices(LARGE, "내 근무", card.title, card.detail, card.link, WIDE), width, height)
        }
        val month = file.month(now, page)
        return views(R.layout.widget_duty_month).apply {
            setTextViewText(R.id.title, month.title)
            val room = width - 114 - width(month.title, 20f, TypedValue.COMPLEX_UNIT_DIP)
            val fits = width(month.note, 13f, TypedValue.COMPLEX_UNIT_DIP) <= room
            setTextViewText(R.id.note, if (fits) month.note else month.note.substringAfterLast(" · "))
            turns(R.id.previous, id, month.offset, if (month.hasPrevious) -1 else 0)
            turns(R.id.next, id, month.offset, if (month.hasNext) 1 else 0)
            grid(
                if (month.isEmpty) month.weeks.map { week -> week.map { it.copy(isFaded = true) } } else month.weeks,
                (width - 26) / 7f, (height - 85) / month.weeks.size, LARGE,
                // Its dates give way to the words in the middle of them.
                if (month.isEmpty) UnderDuties.Nothing else under(month.weeks.flatten().filter { !it.isFaded }),
                isMonth = true, isOpen = month.isEmpty,
            )
            setViewVisibility(R.id.empty, visible(month.isEmpty))
            setTextViewText(R.id.empty_title, "${month.title} 근무표가 아직 없어요")
            opens(R.id.add, DutyFile.link(month.first, adds = true), LARGE)
            opens(android.R.id.background, DutyFile.LINK, LARGE)
        }
    }

    /** Where there is no month to turn to, the button is pale and changes nothing. */
    private fun RemoteViews.turns(button: Int, id: Int, offset: Int, by: Int) {
        setInt(button, "setImageAlpha", if (by == 0) 80 else 255)
        setOnClickPendingIntent(button, DutyMonthTurned.intent(context, id, button, offset + by))
    }

    /**
     * Days [width] dp wide in weeks [height] dp high. In a month, only its own have names [under]
     * them, not those beside it. With [isOpen], only the first and the last week show, and there is
     * room between them.
     */
    private fun RemoteViews.grid(
        weeks: List<List<DutyCell>>, width: Float, height: Int, from: String, under: UnderDuties,
        isMonth: Boolean = false, isOpen: Boolean = false,
    ) {
        val room = DutyRoom(
            height, isUnder = under != UnderDuties.Nothing,
            isFree = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S,
        )
        val lines = UnderDutiesViews(context, under, hidesNames, now)
        // The launcher draws this over the last one, days and all.
        removeAllViews(R.id.weeks)
        weeks.forEachIndexed { index, week ->
            val row = views(R.layout.widget_duty_week)
            if (isOpen && index in 1 until weeks.lastIndex) {
                row.setViewVisibility(R.id.week, View.INVISIBLE)
            } else {
                val own = week.indices.filter { !isMonth || !week[it].isFaded }
                week.forEachIndexed { column, cell ->
                    val more = if (column in own) under.spoken(cell.day, hidesNames) else ""
                    row.addView(R.id.week, day(cell, room, more, from))
                }
                if (own.isNotEmpty()) lines.draw(row, week, own.first()..own.last(), room, width)
            }
            addView(R.id.weeks, row)
        }
    }

    /** With [more] for a screen reader to say of what stands under it. */
    private fun day(cell: DutyCell, room: DutyRoom, more: String, from: String): RemoteViews = views(
        when {
            cell.isToday -> R.layout.widget_duty_day_today
            cell.isRed -> R.layout.widget_duty_day_red
            cell.isSaturday -> R.layout.widget_duty_day_saturday
            else -> R.layout.widget_duty_day
        },
    ).apply {
        setTextViewText(R.id.date, "${cell.number}")
        setTextViewTextSize(R.id.date, TypedValue.COMPLEX_UNIT_DIP, room.dateText)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setViewLayoutHeight(R.id.date, room.date, TypedValue.COMPLEX_UNIT_DIP)
            setViewLayoutHeight(R.id.bar, room.bar, TypedValue.COMPLEX_UNIT_DIP)
        }
        if (room.lines > 0) setViewPadding(R.id.duty, 0, 0, 0, px(room.under))
        cell.duty?.let { addView(R.id.bar, bar(it, cell, room)) }
        setViewVisibility(R.id.veil, visible(cell.isFaded))
        opens(R.id.duty_day, DutyFile.link(cell.day), from)
        setContentDescription(R.id.duty_day, spoken(cell.spoken, more))
    }

    private fun bar(duty: DutyDay, cell: DutyCell, room: DutyRoom): RemoteViews = views(
        when (duty.kind) {
            DutyKind.DAY -> R.layout.widget_duty_bar_day
            DutyKind.EVENING -> R.layout.widget_duty_bar_evening
            DutyKind.NIGHT -> R.layout.widget_duty_bar_night
            DutyKind.OFF -> R.layout.widget_duty_bar_off
            DutyKind.LEAVE -> R.layout.widget_duty_bar_leave
            DutyKind.EDUCATION, DutyKind.CALL -> R.layout.widget_duty_bar_education
            DutyKind.UNKNOWN -> R.layout.widget_duty_bar_unknown
        },
    ).apply {
        // Where it goes on, the bar is drawn past the edge of its day and cut off there.
        fun side(joins: Boolean) = px(if (joins) -20f else 1.5f)
        setViewPadding(R.id.fill, side(cell.joinsPrevious), 0, side(cell.joinsNext), 0)
        setTextViewText(R.id.letter, duty.letter)
        setTextViewTextSize(R.id.letter, TypedValue.COMPLEX_UNIT_DIP, room.letter(duty.letter))
    }

    companion object {
        private const val SMALL = "duty_small"
        private const val MEDIUM = "duty_medium"
        private const val LARGE = "duty_large"

        /** From here on, in dp, there is room for two weeks, and for the six of a long month. */
        private const val WEEKS_HEIGHT = 116
        private const val MONTH_HEIGHT = 296

        /** And above the next seven days, for the names of the days. */
        private const val NAMED_HEIGHT = 74

        /** A day in the notification shade, about as wide as it gets there and as high as notice_duty has it. */
        private const val NOTICE_DAY = 44f
        private const val NOTICE_HEIGHT = 46

        /** Two weeks share what is less than three times this. */
        private const val WEEK_HEIGHT = 74

        /** As many as the system takes at once. */
        private const val MAX_SIZES = 16

        private const val LIGHT_INK = 0xFFFFFFFF.toInt()
        private const val DARK_INK = 0xFF0F1A33.toInt()
        private const val MUTED = 0xDBFFFFFF.toInt()

        /** Which of the app's three sizes a widget has, by what it shows. */
        fun size(width: Int, height: Int): String =
            if (width < WIDE) "small" else if (height < MONTH_HEIGHT) "medium" else "large"
    }
}
