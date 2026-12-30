package com.dutyit.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.graphics.Typeface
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

/** What drawing any of the widgets takes. */
internal abstract class WidgetDrawing(protected val context: Context) {
    /** One way to draw a widget, for a widget at least [width] dp wide. */
    protected class Layout(val width: Int, val views: RemoteViews)

    protected fun views(layout: Int) = RemoteViews(context.packageName, layout)

    protected fun visible(shows: Boolean) = if (shows) View.VISIBLE else View.GONE

    /**
     * Sets a day gone by or of another month back: under the [veil], which has the colour of the card,
     * or on a [sheet] by letting that shine through its [day].
     */
    protected fun RemoteViews.fade(isFaded: Boolean, day: Int, veil: Int, sheet: PaperViews?) {
        setViewVisibility(veil, visible(isFaded && sheet == null))
        if (isFaded && sheet != null) setFloat(day, "setAlpha", .4f)
    }

    /** What a screen reader says. */
    protected fun spoken(vararg parts: String) = parts.filter(String::isNotEmpty).joinToString(", ")

    /** [text] as a view is to show it that may break it: at its spaces, not in the middle of a word. */
    protected fun whole(text: String) = text.replace(IN_WORD, "\u2060")

    protected fun RemoteViews.header(title: String, count: String = "", note: String = "") {
        setTextViewText(R.id.header_title, title)
        setTextViewText(R.id.header_count, count)
        setViewVisibility(R.id.header_count, visible(count.isNotEmpty()))
        setTextViewText(R.id.header_note, note)
        setViewVisibility(R.id.header_note, visible(note.isNotEmpty()))
    }

    private val taps = mutableMapOf<String, PendingIntent>()

    /** A tap opens [link] in the app; [from] says which widget, at which size, it came from. */
    protected fun RemoteViews.opens(id: Int, link: String, from: String) =
        setOnClickPendingIntent(id, tap(link, from))

    protected fun tap(link: String, from: String): PendingIntent {
        val address = "$link${if ('?' in link) '&' else '?'}from=$from"
        // The same day is drawn at several sizes, and the system is asked for each of these.
        return taps.getOrPut(address) {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(address), context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            PendingIntent.getActivity(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }

    /**
     * A sentence in place of a widget's content: with the app's mark, and without it for where there
     * is less room. It is there for each of the [widths], as its words take fewer lines, and so less
     * height, where it is wider.
     */
    protected fun notices(
        from: String, header: String, title: String, text: String, link: String,
        vararg widths: Int = intArrayOf(NARROW, REGULAR, BROAD),
    ): List<Layout> = widths.flatMap { width ->
        listOf(false to false, true to false, true to true).map { (hasText, hasMark) ->
            val notice = notice(header, title, text, hasText, hasMark)
            notice.opens(android.R.id.background, link, from)
            Layout(width, notice)
        }
    }

    private fun notice(
        header: String, title: String, text: String, hasText: Boolean, hasMark: Boolean,
    ): RemoteViews = views(R.layout.widget_notice).apply {
        header(header)
        setViewVisibility(R.id.header, visible(hasText))
        setViewVisibility(R.id.mark, visible(hasMark))
        setTextViewText(R.id.title, whole(title))
        setTextViewText(R.id.caption, whole(text))
        setViewVisibility(R.id.caption, visible(hasText && text.isNotEmpty()))
        setContentDescription(android.R.id.background, spoken(header, title, text))
    }

    // Which layout fits.

    /**
     * The launcher picks among [layouts] as the widget is resized. It may draw one over the last of
     * its kind, so whatever can differ between two of them is set every time.
     */
    protected fun fitted(layouts: List<Layout>, options: Bundle): RemoteViews {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                layouts.associate {
                    SizeF(it.width.toFloat(), height(it.views, it.width).toFloat()) to it.views
                },
            )
        }
        return turned(options) { width, height -> best(layouts, width, height) }
    }

    protected fun best(layouts: List<Layout>, width: Int, height: Int): RemoteViews =
        (layouts.filter { it.width <= width }.map { it to height(it.views, width) }.filter { it.second <= height }
            .maxWithOrNull(compareBy({ it.first.width }, { it.second }))?.first
            ?: layouts.first()).views

    /**
     * What [draw] makes of the widget lying down, and upright: then it is as narrow and as tall as it
     * gets. Until it is placed, it has the size of [unplaced].
     */
    protected fun turned(
        options: Bundle, unplaced: Pair<Int, Int> = UNPLACED to UNPLACED, draw: (Int, Int) -> RemoteViews,
    ): RemoteViews {
        fun side(name: String, unplaced: Int) = options.getInt(name).takeIf { it > 0 } ?: unplaced
        val width = side(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, unplaced.first)
        val height = side(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, unplaced.second)
        val wide = side(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, unplaced.first)
        val low = side(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, unplaced.second)
        return RemoteViews(draw(wide, low), draw(width, height))
    }

    /** How tall, in dp, [views] are at [width]: their text grows with the person's text size. */
    protected fun height(views: RemoteViews, width: Int): Int = dp(measured(views, width).measuredHeight)

    /** How wide, in dp, [views] are with nothing cut off. */
    protected fun width(views: RemoteViews): Int = dp(measured(views, null).measuredWidth)

    private fun measured(views: RemoteViews, width: Int?): View {
        val open = View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED)
        val given = width?.let { View.MeasureSpec.makeMeasureSpec(px(it.toFloat()), View.MeasureSpec.EXACTLY) }
        return views.apply(context, FrameLayout(context)).apply { measure(given ?: open, open) }
    }

    /** How wide, in dp, a line of [text] is. The [unit] of its [size] is that of its view. */
    protected fun width(text: String, size: Float, unit: Int, isBold: Boolean = true): Int {
        val paint = Paint().apply {
            textSize = TypedValue.applyDimension(unit, size, context.resources.displayMetrics)
            typeface = if (isBold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        }
        return dp(Math.ceil(paint.measureText(text).toDouble()).toInt())
    }

    protected fun px(dp: Float): Int = Math.round(dp * context.resources.displayMetrics.density)

    private fun dp(px: Int): Int = Math.ceil(px / context.resources.displayMetrics.density.toDouble()).toInt()

    companion object {
        private val IN_WORD = Regex("""(?<=\S)(?=[가-힣])|(?<=[가-힣])(?=\S)""")

        /** Two cells of a narrow grid, two of most, three of these, and what rows need. */
        const val NARROW = 100
        const val REGULAR = 136
        const val BROAD = 190
        const val WIDE = 240
        const val UNPLACED = 110
    }
}
