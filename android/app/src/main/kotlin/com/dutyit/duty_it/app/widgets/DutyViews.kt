package com.dutyit.app.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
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
    /** What these weeks lie on, if on more than the plain card. */
    private val paper: WidgetPaper?,
    private val hidesNames: Boolean,
    private val now: Long,
    /** False on a phone that may not draw a widget again when its time has come. */
    private val isTimely: Boolean,
) : WidgetDrawing(context) {
    /** Draws the paper for the widget at hand. Null where there is none. */
    private var art: PaperArt? = null

    /** The paper in the month of [day]. */
    private fun sheet(day: Long): PaperViews? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        return PaperViews(context, paper?.looks(day) ?: return null, art ?: return null)
    }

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
            fun most(name: String, unplaced: Int) = options.getInt(name).takeIf { it > 0 } ?: unplaced
            art = PaperArt(
                context,
                sizes.maxOfOrNull { it.width }
                    ?: most(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, unplaced.first).toFloat(),
                sizes.maxOfOrNull { it.height }
                    ?: most(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, unplaced.second).toFloat(),
            )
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
            return notice(file?.card(now) ?: DutyCard.unopened, MEDIUM, width, height)
        }
        val under = if (isStrip) UnderDuties.Nothing else under(weeks.flatten())
        val sheet = sheet(now)
        val page = views(R.layout.widget_duty_weeks).apply {
            setViewVisibility(R.id.header, visible(!isStrip))
            if (!isStrip) {
                val title = file.weeksTitle(now, count)
                setTextViewText(R.id.title, title)
                val room = width - 40 - width(title, 15f, TypedValue.COMPLEX_UNIT_DIP)
                setTextViewText(R.id.note, titleOf(under, room) ?: file.nextFree(now))
            }
            sheet?.write(this, R.id.title) { it.text }
            sheet?.write(this, R.id.note) { it.muted }
            val namesDays = isStrip && height >= NAMED_HEIGHT
            weekdays(if (namesDays) weeks.single() else emptyList(), sheet)
            val rest = if (!isStrip) (height - 45) / count else height - (if (namesDays) 35 else 21)
            grid(weeks, (width - 24) / 7f, rest, MEDIUM, under, sheet)
            opens(android.R.id.background, DutyFile.LINK, MEDIUM)
        }
        return sheet?.lay(page, width) ?: page
    }

    /** What to say where there are no weeks to show. */
    private fun notice(card: DutyCard, from: String, width: Int, height: Int): RemoteViews {
        val notice = best(notices(from, "내 근무", card.title, card.detail, card.link, WIDE), width, height)
        val sheet = sheet(now) ?: return notice
        sheet.write(notice, R.id.title) { it.text }
        for (id in listOf(R.id.header_title, R.id.caption)) sheet.write(notice, id) { it.muted }
        return sheet.lay(notice, width)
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
            weekdays(week, sheet = null)
            grid(listOf(week), NOTICE_DAY, NOTICE_HEIGHT, DutyNotices.FROM, UnderDuties.Nothing, sheet = null)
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

    private fun RemoteViews.weekdays(days: List<DutyCell>, sheet: PaperViews?) {
        removeAllViews(R.id.weekdays)
        for (day in days) {
            val weekday = SeoulTime.weekday(day.day)
            val layout = when (weekday) {
                0 -> R.layout.widget_duty_weekday_sunday
                6 -> R.layout.widget_duty_weekday_saturday
                else -> R.layout.widget_duty_weekday
            }
            val name = views(layout).apply {
                setTextViewText(R.id.weekday, SeoulTime.weekdayName(day.day))
                weekday(R.id.weekday, weekday, sheet)
            }
            addView(R.id.weekdays, name)
        }
        setViewVisibility(R.id.weekdays, visible(days.isNotEmpty()))
    }

    /** Has the name of a [weekday], from Sunday at 0, in its ink on the paper. */
    private fun RemoteViews.weekday(id: Int, weekday: Int, sheet: PaperViews?) {
        sheet?.write(this, id) { if (weekday == 0) it.sunday else if (weekday == 6) it.saturday else it.muted }
    }

    private fun month(id: Int, page: Int, width: Int, height: Int): RemoteViews {
        if (file == null) return notice(DutyCard.unopened, LARGE, width, height)
        val month = file.month(now, page)
        val sheet = sheet(month.first)
        val below = height - MONTH_TOP
        val ground = sheet?.ground(month.weeks.size, width, below)
        val foot = if (sheet == null || ground == null) MONTH_FOOT else sheet.height(ground, width)
        val content = views(R.layout.widget_duty_month).apply {
            setTextViewText(R.id.title, month.title)
            val room = width - 114 - width(month.title, 20f, TypedValue.COMPLEX_UNIT_DIP)
            val fits = width(month.note, 13f, TypedValue.COMPLEX_UNIT_DIP) <= room
            setTextViewText(R.id.note, if (fits) month.note else month.note.substringAfterLast(" · "))
            turns(R.id.previous, id, month.offset, if (month.hasPrevious) -1 else 0)
            turns(R.id.next, id, month.offset, if (month.hasNext) 1 else 0)
            if (sheet != null) {
                setViewPadding(android.R.id.background, px(13f), px(10f), px(13f), px(foot.toFloat()))
                for (text in listOf(R.id.title, R.id.empty_title)) sheet.write(this, text) { it.text }
                sheet.write(this, R.id.note) { it.muted }
                for (button in listOf(R.id.previous, R.id.next)) sheet.button(this, button)
                WEEKDAYS.forEachIndexed { weekday, name -> weekday(name, weekday, sheet) }
            }
            grid(
                if (month.isEmpty) month.weeks.map { week -> week.map { it.copy(isFaded = true) } } else month.weeks,
                (width - 26) / 7f, (below - foot) / month.weeks.size, LARGE,
                // Its dates give way to the words in the middle of them.
                if (month.isEmpty) UnderDuties.Nothing else under(month.weeks.flatten().filter { !it.isFaded }),
                sheet, isMonth = true, isOpen = month.isEmpty,
            )
            setViewVisibility(R.id.empty, visible(month.isEmpty))
            setTextViewText(R.id.empty_title, "${month.title} 근무표 없음")
            opens(R.id.add, DutyFile.link(month.first, adds = true), LARGE)
            opens(android.R.id.background, DutyFile.LINK, LARGE)
        }
        return sheet?.lay(content, width, ground) ?: content
    }

    /** Where there is no month to turn to, the button is pale and changes nothing. */
    private fun RemoteViews.turns(button: Int, id: Int, offset: Int, by: Int) {
        setInt(button, "setImageAlpha", if (by == 0) 80 else 255)
        setOnClickPendingIntent(button, DutyMonthTurned.intent(context, id, button, offset + by))
    }

    /**
     * Days [width] dp wide in weeks [height] dp high, on the card or on a [sheet]. In a month, only its
     * own have names [under] them, not those beside it. With [isOpen], only the first and the last week
     * show, and there is room between them.
     */
    private fun RemoteViews.grid(
        weeks: List<List<DutyCell>>, width: Float, height: Int, from: String, under: UnderDuties,
        sheet: PaperViews?, isMonth: Boolean = false, isOpen: Boolean = false,
    ) {
        val room = DutyRoom(
            height, isUnder = under != UnderDuties.Nothing,
            isFree = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S,
        )
        val lines = UnderDutiesViews(context, under, hidesNames, now, sheet)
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
                    row.addView(R.id.week, day(cell, room, more, from, sheet))
                }
                if (own.isNotEmpty()) lines.draw(row, week, own.first()..own.last(), room, width)
            }
            addView(R.id.weeks, row)
        }
    }

    /** With [more] for a screen reader to say of what stands under it. */
    private fun day(
        cell: DutyCell, room: DutyRoom, more: String, from: String, sheet: PaperViews?,
    ): RemoteViews = views(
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
        if (!cell.isToday) {
            sheet?.write(this, R.id.date) {
                if (cell.isRed) it.sunday else if (cell.isSaturday) it.saturday else it.text
            }
        }
        fade(cell.isFaded, R.id.duty, R.id.veil, sheet)
        opens(R.id.duty_day, DutyFile.link(cell.day), from)
        setContentDescription(R.id.duty_day, spoken(cell.spoken, more))
    }

    private fun bar(duty: DutyDay, cell: DutyCell, room: DutyRoom): RemoteViews = views(
        if (duty.tone != null) R.layout.widget_duty_bar_own else when (duty.kind) {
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
        duty.tone?.let { (topLight, topDark, bottomLight, bottomDark) ->
            color(R.id.fill, "setColorFilter", between(topLight, bottomLight), between(topDark, bottomDark))
            color(R.id.letter, "setTextColor", duty.tone[4], duty.tone[5])
        }
    }

    /** The launcher chooses between the two where it can, like between those of the resources. */
    private fun RemoteViews.color(id: Int, method: String, light: Int, dark: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) return setColorInt(id, method, light, dark)
        val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        setInt(id, method, if (mode == Configuration.UI_MODE_NIGHT_YES) dark else light)
    }

    private fun between(top: Int, bottom: Int): Int = ColorUtils.blendARGB(top, bottom, 0.5f)

    companion object {
        private const val SMALL = "duty_small"
        private const val MEDIUM = "duty_medium"
        private const val LARGE = "duty_large"

        /** From here on, in dp, there is room for two weeks, and for the six of a long month. */
        private const val WEEKS_HEIGHT = 116
        private const val MONTH_HEIGHT = 296

        /** What stands above the weeks of a month, and under them if there is no ground of a scene. */
        private const val MONTH_TOP = 76
        private const val MONTH_FOOT = 9

        /** The names of the days above a month. */
        private val WEEKDAYS = intArrayOf(
            R.id.sunday, R.id.monday, R.id.tuesday, R.id.wednesday, R.id.thursday, R.id.friday, R.id.saturday,
        )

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
