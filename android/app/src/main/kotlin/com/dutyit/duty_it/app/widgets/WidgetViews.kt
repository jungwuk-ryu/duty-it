package com.dutyit.app.widgets

import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.widget.RemoteViews
import com.dutyit.app.R

/**
 * Draws the schedule and the new postings. Each size has a layout of its own, as many rows as fit
 * with the person's text size included, and the launcher picks among them as the widget is resized.
 *
 * The launcher may draw a layout over the last one of its kind, so whatever can differ between
 * two of them is set every time.
 */
internal class WidgetViews(context: Context) : WidgetDrawing(context) {
    private class Line(
        val day: String = "",
        val isSoon: Boolean = false,
        val title: String,
        val text: String,
        val link: String,
        val spoken: String,
    )

    /** The smaller sizes: one large figure, what it is of, and whose. */
    private class Figure(
        val header: String,
        val note: String = "",
        val figure: String,
        val unit: String = "",
        val isSoon: Boolean,
        val caption: String,
        val title: String,
        val isDue: Boolean = false,
        val link: String,
        val spoken: String,
    )

    // What each widget draws.

    fun schedule(face: ScheduleFace, options: Bundle): RemoteViews {
        val lines = face.rows.map {
            Line(it.day, it.isSoon, it.title, it.text, it.link, spoken(it.title, it.text))
        }
        val notice = face.lead as? ScheduleFace.Lead.Notice
        // A notice about postings without a deadline stands alone; any other gives way to the
        // event it goes with.
        val first = face.rows.firstOrNull().takeUnless { notice != null && face.undated > 0 }
        val isBookmark = face.lead == ScheduleFace.Lead.Bookmarks
        val small = first?.let {
            val header = if (isBookmark) face.header else face.eventHeader
            val note = if (isBookmark) face.note else ""
            figures(
                "schedule",
                Figure(
                    header = header, note = note,
                    figure = it.largeDay, isSoon = it.isSoon, caption = it.shortText, title = it.title,
                    isDue = isBookmark && it.isDueToday, link = it.link,
                    spoken = spoken(header, note, it.title, it.text),
                ),
            )
        } ?: notices("schedule_small", face.header, notice!!.title, notice.text, face.link)
        val medium = when {
            lines.isEmpty() ->
                notices("schedule_medium", face.header, notice!!.title, notice.text, face.link, WIDE)
            notice != null -> rows(
                "schedule", face.header, note = face.note, link = face.link,
                lines = listOf(
                    Line(
                        title = notice.title, text = notice.text, link = face.link,
                        spoken = spoken(notice.title, notice.text),
                    ),
                ) + lines,
            )
            else -> rows(
                "schedule", face.header, note = face.note, link = face.link,
                // Postings without a deadline take a row only where one is free.
                lines = if (face.undated == 0) lines else lines + Line(
                    title = "마감일 없는 공고 ${face.undated}건", text = "아직 열려 있는지 확인하기",
                    link = ScheduleFace.UNDATED_LINK,
                    spoken = spoken("마감일 없는 공고 ${face.undated}건", "아직 열려 있는지 확인하기"),
                ),
            )
        }
        return fitted(small + medium, options)
    }

    fun newJobs(face: PostingsFace, options: Bundle): RemoteViews {
        val count = (face.lead as? PostingsFace.Lead.New)?.count.orEmpty()
        val notice = face.lead as? PostingsFace.Lead.Notice
        if (notice != null) {
            return fitted(
                notices("new_jobs_small", face.shortHeader, notice.title, notice.text, face.link) +
                    notices("new_jobs_medium", face.header, notice.title, notice.text, face.link, WIDE),
                options,
            )
        }
        val first = face.rows.first()
        val small = if (count.isNotEmpty()) {
            Figure(
                header = face.shortHeader, figure = count, unit = "건", isSoon = true,
                caption = "${face.region} · ${face.note}", title = face.nearest, link = face.link,
                spoken = spoken("${face.region} ${face.shortHeader} ${count}건", face.note, face.nearest),
            )
        } else {
            Figure(
                header = face.shortHeader, figure = first.largeDay, isSoon = first.isSoon,
                caption = first.caption, title = first.name, link = first.link,
                spoken = spoken("${face.region} ${face.shortHeader}", first.name, first.until),
            )
        }
        val lines = face.rows.map {
            val showsDay = count.isEmpty() && it.day.isNotEmpty()
            Line(
                day = if (showsDay) it.day else "", isSoon = it.isSoon, title = it.title,
                text = if (showsDay && it.place.isNotEmpty()) it.place
                else listOf(it.place, it.until).filter(String::isNotEmpty).joinToString(" · "),
                link = it.link, spoken = spoken(it.title, it.place, it.until),
            )
        }
        return fitted(
            figures("new_jobs", small) +
                rows("new_jobs", face.header, count, face.note, face.link, lines),
            options,
        )
    }

    // The layouts.

    private fun figures(kind: String, content: Figure): List<Layout> {
        val short = if (content.isDue) R.layout.widget_short_due else R.layout.widget_short
        val small = if (content.isDue) R.layout.widget_small_due else R.layout.widget_small
        return listOf(
            Layout(NARROW, figure(kind, content, short)),
            Layout(NARROW, figure(kind, content, small).apply { sized(24f, titleLines = 1) }),
            Layout(REGULAR, figure(kind, content, small).apply { sized(32f, titleLines = 2) }),
        )
    }

    private fun RemoteViews.sized(figure: Float, titleLines: Int) {
        for (id in listOf(R.id.figure, R.id.figure_soon)) {
            setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, figure)
        }
        setInt(R.id.title, "setMaxLines", titleLines)
    }

    // The smallest layout has no header, and those for the day itself only the one figure.
    private fun figure(kind: String, content: Figure, layout: Int) = views(layout).apply {
        header(content.header, note = content.note)
        val isAccent = content.isSoon && !content.isDue
        setTextViewText(R.id.figure, content.figure)
        setTextViewText(R.id.figure_soon, content.figure)
        setViewVisibility(R.id.figure, visible(!isAccent))
        setViewVisibility(R.id.figure_soon, visible(isAccent))
        setTextViewText(R.id.unit, content.unit)
        setViewVisibility(R.id.unit, visible(content.unit.isNotEmpty()))
        setTextViewText(R.id.caption, content.caption)
        setTextViewText(R.id.title, content.title)
        opens(android.R.id.background, content.link, "${kind}_small")
        setContentDescription(android.R.id.background, content.spoken)
    }

    private fun rows(
        kind: String, header: String, count: String = "", note: String, link: String, lines: List<Line>,
    ): List<Layout> = (1..minOf(lines.size, MAX_ROWS)).map { shown ->
        Layout(
            WIDE,
            views(R.layout.widget_medium).apply {
                header(header, count, note)
                opens(android.R.id.background, link, "${kind}_medium")
                opens(R.id.header, link, "${kind}_medium")
                // The launcher draws this over the last one, rows and all.
                removeAllViews(R.id.rows)
                lines.take(shown).forEach { addView(R.id.rows, row(kind, it)) }
            },
        )
    }

    private fun row(kind: String, line: Line) = views(R.layout.widget_row).apply {
        setTextViewText(R.id.day, line.day)
        setTextViewText(R.id.day_soon, line.day)
        setViewVisibility(R.id.day, visible(line.day.isNotEmpty() && !line.isSoon))
        setViewVisibility(R.id.day_soon, visible(line.day.isNotEmpty() && line.isSoon))
        setTextViewText(R.id.title, line.title)
        setTextViewText(R.id.caption, line.text)
        opens(R.id.row, line.link, "${kind}_medium")
        setContentDescription(R.id.row, line.spoken)
    }

    // Which layout fits.

    private fun fitted(layouts: List<Layout>, options: Bundle): RemoteViews {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                layouts.associate {
                    SizeF(it.width.toFloat(), height(it.views, it.width).toFloat()) to it.views
                },
            )
        }
        return turned(options) { width, height -> best(layouts, width, height) }
    }

    companion object {
        private const val MAX_ROWS = 6
    }
}
