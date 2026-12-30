package com.dutyit.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Bundle
import android.widget.RemoteViews
import com.dutyit.app.R

/** Draws the next day off with friends. */
internal class TogetherViews(context: Context) : WidgetDrawing(context) {
    fun draw(face: TogetherFace, options: Bundle): RemoteViews {
        val colors = face.colors
            ?: return fitted(notices(SMALL, HEADER, face.title, face.text, TogetherFile.LINK), options)
        val balls = balls(colors, face.number)
        // The same words take fewer lines, and so less height, where it is wider.
        val narrow = listOf(NARROW, REGULAR).flatMap { width ->
            listOf(
                Layout(width, words(R.layout.widget_together_line, face, null, lines = 1)),
                Layout(width, words(R.layout.widget_together_line, face, null)),
                Layout(width, words(R.layout.widget_together_low, face, balls)),
            )
        }
        // The launcher is sent the picture once, however many layouts have it.
        return fitted(
            narrow + listOf(
                Layout(REGULAR, words(R.layout.widget_together, face, balls)),
                Layout(BESIDE, words(R.layout.widget_together_line, face, balls)),
                Layout(WIDE, words(R.layout.widget_together_wide, face, balls)),
            ),
            options,
        )
    }

    private fun words(
        layout: Int, face: TogetherFace, balls: Bitmap?, lines: Int = 2,
    ): RemoteViews = views(layout).apply {
        if (balls != null) setImageViewBitmap(R.id.balls, balls)
        setViewVisibility(R.id.balls, visible(balls != null))
        setTextViewText(R.id.title, whole(face.title))
        setTextViewText(R.id.caption, whole(face.text))
        setInt(R.id.caption, "setMaxLines", lines)
        opens(android.R.id.background, TogetherFile.LINK, SMALL)
        setContentDescription(android.R.id.background, spoken(HEADER, face.date, face.title, face.text))
    }

    /** Mine over theirs, with the day where they meet left white. */
    private fun balls(colors: TogetherColors, number: String): Bitmap {
        val scale = px(WIDTH) / WIDTH
        val picture = Bitmap.createBitmap(px(WIDTH), px(2 * RADIUS), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(picture).apply { scale(scale, scale) }
        val centers = listOf((WIDTH - APART) / 2, (WIDTH + APART) / 2)
        for ((x, tone) in centers.zip(listOf(colors.mine, colors.theirs))) {
            canvas.drawCircle(x, RADIUS, RADIUS, ball(x - RADIUS, tone))
        }
        val (left, right) = centers.map { Path().apply { addCircle(it, RADIUS, RADIUS, Path.Direction.CW) } }
        left.op(right, Path.Op.INTERSECT)
        canvas.drawPath(left, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = LENS })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = INK
            textAlign = Paint.Align.CENTER
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            letterSpacing = -.03f
        }
        canvas.drawText(number, WIDTH / 2, RADIUS - (text.ascent() + text.descent()) / 2, text)
        return picture
    }

    /** Lit from the upper left. */
    private fun ball(left: Float, tone: Pair<Int, Int>) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        val (light, dark) = tone
        shader = RadialGradient(
            left + .68f * RADIUS, .48f * RADIUS, 1.8f * RADIUS,
            intArrayOf(whitened(light), OPAQUE or light, OPAQUE or dark), floatArrayOf(0f, .45f, 1f),
            Shader.TileMode.CLAMP,
        )
    }

    private fun whitened(color: Int): Int {
        fun part(value: Int) = Math.round(value + (255 - value) * .42f)
        return Color.rgb(part(Color.red(color)), part(Color.green(color)), part(Color.blue(color)))
    }

    private companion object {
        const val SMALL = "together_small"
        const val HEADER = "같이 쉬는 날"

        /** From here on two words fit beside the balls. */
        const val BESIDE = 190

        // The drawing, in dp.
        const val WIDTH = 118f
        const val RADIUS = 38f
        const val APART = 40f

        const val OPAQUE = 0xFF shl 24
        const val LENS = 0xF0FFFFFF.toInt()
        const val INK = 0xFF1A1C22.toInt()
    }
}
