package com.dutyit.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.FrameLayout
import android.widget.RemoteViews
import com.dutyit.app.MainActivity
import com.dutyit.app.R

/**
 * Draws the widgets. Each size has a layout of its own, as many rows as fit with the person's
 * text size included, and the launcher picks among them as the widget is resized.
 *
 * The launcher may draw a layout over the last one of its kind, so whatever can differ between
 * two of them is set every time.
 */
internal class WidgetViews(private val context: Context) {
    /** One way to draw a widget, for a widget at least [width] dp wide. */
    private class Layout(val width: Int, val views: RemoteViews)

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
        } ?: notices("schedule", "small", face.header, notice!!.title, notice.text, face.link)
        val medium = when {
            lines.isEmpty() ->
                notices("schedule", "medium", face.header, notice!!.title, notice.text, face.link, WIDE)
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
                notices("new_jobs", "small", face.shortHeader, notice.title, notice.text, face.link) +
                    notices("new_jobs", "medium", face.header, notice.title, notice.text, face.link, WIDE),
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

    /** One with the app's mark, and one without for where there is less room. */
    private fun notices(
        kind: String, size: String, header: String, title: String, text: String, link: String,
        width: Int = NARROW,
    ): List<Layout> = listOf(false to false, true to false, true to true).map { (hasText, hasMark) ->
        Layout(
            width,
            views(R.layout.widget_notice).apply {
                header(header)
                setViewVisibility(R.id.header, visible(hasText))
                setViewVisibility(R.id.mark, visible(hasMark))
                setTextViewText(R.id.title, title)
                setTextViewText(R.id.caption, text)
                setViewVisibility(R.id.caption, visible(hasText && text.isNotEmpty()))
                opens(android.R.id.background, link, "${kind}_$size")
                setContentDescription(android.R.id.background, spoken(header, title, text))
            },
        )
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

    /** What a screen reader says. */
    private fun spoken(vararg parts: String) = parts.filter(String::isNotEmpty).joinToString(", ")

    private fun views(layout: Int) = RemoteViews(context.packageName, layout)

    private fun visible(shows: Boolean) = if (shows) View.VISIBLE else View.GONE

    private fun RemoteViews.header(title: String, count: String = "", note: String = "") {
        setTextViewText(R.id.header_title, title)
        setTextViewText(R.id.header_count, count)
        setViewVisibility(R.id.header_count, visible(count.isNotEmpty()))
        setTextViewText(R.id.header_note, note)
        setViewVisibility(R.id.header_note, visible(note.isNotEmpty()))
    }

    /** A tap opens [link] in the app; [from] says which widget, at which size, it came from. */
    private fun RemoteViews.opens(id: Int, link: String, from: String) {
        val uri = Uri.parse("$link${if ('?' in link) '&' else '?'}from=$from")
        val intent = Intent(Intent.ACTION_VIEW, uri, context, MainActivity::class.java)
        setOnClickPendingIntent(
            id,
            PendingIntent.getActivity(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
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
        fun best(width: Int, height: Int): RemoteViews =
            (layouts.filter { it.width <= width && height(it.views, width) <= height }
                .maxWithOrNull(compareBy({ it.width }, { height(it.views, width) }))
                ?: layouts.first()).views

        // Upright, a widget is as narrow and as tall as it gets. Zero until it is placed.
        fun side(name: String) = options.getInt(name).takeIf { it > 0 } ?: UNPLACED
        val width = side(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val height = side(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        val wide = side(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)
        val low = side(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
        return RemoteViews(best(wide, low), best(width, height))
    }

    /** How tall, in dp, [views] are at [width]: their text grows with the person's text size. */
    private fun height(views: RemoteViews, width: Int): Int {
        val density = context.resources.displayMetrics.density
        val view = views.apply(context, FrameLayout(context))
        view.measure(
            View.MeasureSpec.makeMeasureSpec((width * density).toInt(), View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        return Math.ceil(view.measuredHeight / density.toDouble()).toInt()
    }

    companion object {
        /** Two cells of a narrow grid, two of most, and what rows need. */
        private const val NARROW = 100
        private const val REGULAR = 136
        const val WIDE = 240
        private const val UNPLACED = 110
        private const val MAX_ROWS = 6
    }
}
