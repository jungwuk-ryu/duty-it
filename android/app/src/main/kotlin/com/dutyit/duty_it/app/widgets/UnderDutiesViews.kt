package com.dutyit.app.widgets

import android.content.Context
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.dutyit.app.R
import java.text.BreakIterator

/** Draws what stands under the duties: names over their days, or a friend's duties. */
internal class UnderDutiesViews(
    context: Context, private val under: UnderDuties, private val hidesNames: Boolean, now: Long,
    private val sheet: PaperViews?,
) : WidgetDrawing(context) {
    private val today = SeoulTime.midnight(now)

    /**
     * Puts it under the [cells] of a [week], each [width] dp wide. Only the [columns] have names under
     * them.
     */
    fun draw(week: RemoteViews, cells: List<DutyCell>, columns: IntRange, room: DutyRoom, width: Float) {
        if (room.lines == 0) return
        week.setViewPadding(R.id.lines, 0, px(room.top), 0, 0)
        when (under) {
            is UnderDuties.Nothing -> return
            is UnderDuties.Entries -> {
                val names = UnderWeek.of(under.entries, cells.map { it.day }, room.lines, columns)
                names.lines.forEachIndexed { index, line ->
                    val left = if (index == names.lines.lastIndex) names.left else emptyList()
                    week.addView(R.id.lines, names(line, left, room, width))
                }
            }
            is UnderDuties.Friend -> {
                // A line without letters could not tell a day off from one nobody knows of.
                if (room.hasLetters) week.addView(R.id.lines, duties(under.friend, cells, room))
                rings(week, under.friend, cells)
            }
        }
    }

    private fun line(room: DutyRoom): RemoteViews =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views(R.layout.widget_duty_line).apply {
                setViewLayoutHeight(R.id.line, room.line, TypedValue.COMPLEX_UNIT_DIP)
            }
        } else views(if (room.hasLetters) R.layout.widget_duty_line else R.layout.widget_duty_line_low)

    /** The room of so many [days], with [content] in it. */
    private fun span(days: Int, content: RemoteViews? = null): RemoteViews =
        views(SPANS[days - 1]).apply { if (content != null) addView(R.id.span, content) }

    // Names.

    /** A line of [marks]. In the last one, days say how many entries they have [left] out. */
    private fun names(marks: List<UnderMark>, left: List<Int>, room: DutyRoom, width: Float): RemoteViews {
        val shows = room.hasLetters && !hidesNames
        // Days that leave something out which no name of theirs counts: a day with something on is
        // never to look like one without. Where a band has no name, it says no more.
        val uncounted = left.indices.filter { column ->
            val above = marks.find { column in it.first..it.last }
            left[column] > 0 && (above == null || (shows && above.first != above.last))
        }
        return line(room).apply {
            var column = 0
            for (mark in marks) {
                if (mark.first > column) addView(R.id.names, span(mark.first - column))
                val more = if (mark.first == mark.last) left.getOrElse(mark.first) { 0 } else 0
                val days = mark.last - mark.first + 1
                // The first count that lies on a name would cut it off in the middle of a letter.
                val clear = uncounted.find { it in mark.first..mark.last }?.let {
                    (it - mark.first + 1) * width - 2 - 3 - extent("+${left[it]}", COUNT) - 1
                }
                val size = (room.line - 3).coerceAtMost(if (width < 46) 10f else 11.5f)
                val content = name(mark, if (shows) more else null, size, days * width, clear)
                addView(R.id.names, span(days, content).apply {
                    if (sheet != null && mark.entry.last < today) setFloat(R.id.span, "setAlpha", PAST)
                })
                column = mark.last + 1
            }
            if (column < DAYS) addView(R.id.names, span(DAYS - column))

            if (uncounted.isEmpty()) return@apply
            for (day in 0 until DAYS) {
                val count = when {
                    day !in uncounted -> span(1)
                    room.hasLetters -> views(R.layout.widget_duty_count).apply {
                        setTextViewText(R.id.count, "+${left[day]}")
                        sheet?.count(this, R.id.count)
                    }
                    else -> span(1, band(UnderTone.NEUTRAL, fromBefore = false, goesOn = false))
                }
                addView(R.id.counts, count)
            }
        }
    }

    /** The colour of a kind of entry. */
    private fun band(tone: UnderTone, fromBefore: Boolean, goesOn: Boolean): RemoteViews = views(
        when (tone) {
            UnderTone.APPLICATION -> R.layout.widget_duty_name_application
            UnderTone.DEADLINE -> R.layout.widget_duty_name_deadline
            UnderTone.EVENT -> R.layout.widget_duty_name_event
            UnderTone.OPENING -> R.layout.widget_duty_name_opening
            UnderTone.NEUTRAL -> R.layout.widget_duty_name_neutral
        },
    ).apply {
        // Where it goes on, it is drawn past the edge of the week and cut off there.
        fun side(isOpen: Boolean) = px(if (isOpen) -9f else GAP)
        setViewPadding(R.id.fill, side(fromBefore), 0, side(goesOn), 0)
        setViewVisibility(R.id.words, View.GONE)
    }

    /**
     * A name over its days, [width] dp wide and as far as [clear] with nothing on it, in letters of
     * about this [size]. It stands in front of so many [more] of the same day; null leaves the letters
     * out.
     */
    private fun name(mark: UnderMark, more: Int?, size: Float, width: Float, clear: Float?): RemoteViews {
        // Who knows the colours would learn from this one that they apply for a job.
        val isHidden = hidesNames && mark.entry.tone == UnderTone.APPLICATION
        val tone = if (isHidden) UnderTone.NEUTRAL else mark.entry.tone
        return band(tone, mark.fromBefore, mark.goesOn).apply {
            setViewVisibility(R.id.veil, visible(sheet == null && mark.entry.last < today))
            if (more == null) return@apply
            val start = if (mark.fromBefore) 2f else GAP + 2.5f + 2f
            val end = if (mark.goesOn) 1f else GAP + 1f
            val count = if (more > 0) "+$more" else ""
            val taken = start + (if (tone == UnderTone.DEADLINE) FLAG else 0f) +
                (if (count.isEmpty()) 0f else extent(count, COUNT) + 2)
            setViewPadding(R.id.words, px(start), 0, px(end), 0)
            val (name, textSize) = fitting(mark.entry.names, size, (clear ?: (width - end)) - taken)
            setTextViewText(R.id.name, name)
            setTextViewTextSize(R.id.name, TypedValue.COMPLEX_UNIT_DIP, textSize)
            setTextViewText(R.id.count, count)
            setViewVisibility(R.id.count, visible(count.isNotEmpty()))
            setViewVisibility(R.id.words, View.VISIBLE)
        }
    }

    /**
     * The first of the [names] that fits, and at which size: at [size], unless a little less makes room
     * for one. Of the last one as many letters as there is room for if none does.
     */
    private fun fitting(names: List<String>, size: Float, room: Float): Pair<String, Float> {
        for (smaller in listOf(size, size - 1)) {
            names.find { extent(it, smaller) <= room }?.let { return it to smaller }
        }
        val name = names.last()
        val letters = BreakIterator.getCharacterInstance().apply { setText(name) }
        var end = name.length
        while (end > 0 && extent(name.substring(0, end), size) > room) end = letters.preceding(end)
        return name.substring(0, end) to size
    }

    private val paint = Paint().apply {
        typeface = Typeface.DEFAULT_BOLD
        letterSpacing = -.04f  // As DuitDuty.Name has it.
    }

    /** How wide, in dp, [text] is. */
    private fun extent(text: String, size: Float): Float {
        val density = context.resources.displayMetrics.density
        paint.textSize = size * density
        return paint.measureText(text) / density
    }

    // A friend's duties.

    private fun duties(friend: UnderFriend, cells: List<DutyCell>, room: DutyRoom): RemoteViews {
        val runs = friend.runs(cells)
        return line(room).apply {
            cells.forEachIndexed { column, cell ->
                val run = runs.find { column in it.columns }
                addView(R.id.names, if (run == null) span(1) else duty(friend, run, column, cell, room))
            }
        }
    }

    private fun duty(
        friend: UnderFriend, run: UnderRun, column: Int, cell: DutyCell, room: DutyRoom,
    ): RemoteViews = views(R.layout.widget_duty_friend).apply {
        val duty = run.duty
        fun side(joins: Boolean) = px(if (joins) -20f else 4f)
        setViewPadding(R.id.fill, side(column > run.columns.first), 0, side(column < run.columns.last), 0)
        setViewVisibility(R.id.fill, if (duty.isOff) View.INVISIBLE else View.VISIBLE)
        setTextViewText(R.id.letter, duty.letter)
        setTextViewTextSize(
            R.id.letter, TypedValue.COMPLEX_UNIT_DIP, (room.line - 2.5f) * DutyRoom.letterShare(duty.letter),
        )
        if (sheet != null) {
            if (duty.isOff) sheet.write(this, R.id.letter) { it.muted }
            else sheet.friend(this, R.id.fill, R.id.letter, friend.colors)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !duty.isOff) {
            val (light, dark) = friend.colors
            setColorInt(
                R.id.fill, "setColorFilter", opaque(mixed(0xFFFFFF, light, .2f)), opaque(mixed(0x1C1C1E, light, .38f)),
            )
            setColorInt(R.id.letter, "setTextColor", opaque(dark), opaque(mixed(light, 0xFFFFFF, .62f)))
        }
        fade(cell.isFaded, R.id.friend, R.id.veil, sheet)
    }

    private fun rings(week: RemoteViews, friend: UnderFriend, cells: List<DutyCell>) {
        val shared = cells.map { friend.days[it.day]?.isShared == true }
        if (true !in shared) return
        cells.forEachIndexed { column, cell ->
            val day = span(1)
            if (shared[column]) {
                day.setInt(
                    R.id.span, "setBackgroundResource",
                    if (cell.isFaded) R.drawable.duty_shared_faded else R.drawable.duty_shared,
                )
                sheet?.ring(day, R.id.span)
            }
            week.addView(R.id.rings, day)
        }
    }

    private companion object {
        const val DAYS = 7

        /** Beside a name, in dp, and what the flag before a deadline takes. */
        const val GAP = 2f
        const val FLAG = 9f

        /** The size of the letters of a count, as widget_duty_count has it. */
        const val COUNT = 9f

        /** What is left of a name of days gone by on a paper, as under duty_name_veil on the card. */
        const val PAST = .72f

        /** So many days share a line by their weight, which only a layout can give. */
        val SPANS = intArrayOf(
            R.layout.widget_duty_span_1, R.layout.widget_duty_span_2, R.layout.widget_duty_span_3,
            R.layout.widget_duty_span_4, R.layout.widget_duty_span_5, R.layout.widget_duty_span_6,
            R.layout.widget_duty_span_7,
        )
    }
}
