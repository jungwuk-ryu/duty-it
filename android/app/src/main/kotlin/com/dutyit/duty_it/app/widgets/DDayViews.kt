package com.dutyit.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.os.Bundle
import android.widget.RemoteViews
import com.dutyit.app.R

/** Draws the day that is counted down to. */
internal class DDayViews(context: Context) : WidgetDrawing(context) {
    fun draw(face: DDayFace, options: Bundle): RemoteViews {
        if (face.figure.isEmpty()) {
            return fitted(notices(SMALL, HEADER, face.name, face.line, DDayFile.LINK), options)
        }
        val picture = face.picture?.let(::drawn)
        val marks = face.marks.takeIf(String::isNotEmpty)?.let(::strip)
        // The launcher is sent each picture once, however many layouts have it.
        val narrow = listOf(NARROW, REGULAR).flatMap { width ->
            listOf(
                Layout(width, words(R.layout.widget_d_day_line, face, null, null)),
                Layout(width, words(R.layout.widget_d_day, face, null, null, lines = 1)),
                Layout(width, words(R.layout.widget_d_day, face, picture, marks)),
            )
        }
        return fitted(
            narrow + listOf(
                Layout(BROAD, words(R.layout.widget_d_day_line, face, picture, null)),
                Layout(BROAD, words(R.layout.widget_d_day, face, picture, marks)),
            ),
            options,
        )
    }

    private fun words(
        layout: Int, face: DDayFace, picture: Bitmap?, marks: Bitmap?, lines: Int = 2,
    ): RemoteViews = views(layout).apply {
        if (picture != null) setImageViewBitmap(R.id.picture, picture)
        setViewVisibility(R.id.picture, visible(picture != null))
        if (marks != null) setImageViewBitmap(R.id.marks, marks)
        setViewVisibility(R.id.marks, visible(marks != null))
        setTextViewText(R.id.title, whole(face.name))
        setInt(R.id.title, "setMaxLines", if (layout == R.layout.widget_d_day_line) 1 else lines)
        setTextViewText(R.id.figure, face.figure)
        setTextViewText(R.id.caption, face.line)
        opens(android.R.id.background, DDayFile.LINK, SMALL)
        setContentDescription(
            android.R.id.background,
            spoken(HEADER, face.name, face.figure, face.line, if (face.line.startsWith(face.date)) "" else face.date),
        )
    }

    /** A photo with round corners, or the whole of a sticker. Null for a file that is no picture. */
    private fun drawn(picture: DDayPicture): Bitmap? {
        val side = px(PICTURE)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(picture.file, 0, picture.file.size, bounds)
        val shorter = minOf(bounds.outWidth, bounds.outHeight)
        if (shorter <= 0) return null
        val options = BitmapFactory.Options().apply { inSampleSize = maxOf(1, Integer.highestOneBit(shorter / side)) }
        val source = BitmapFactory.decodeByteArray(picture.file, 0, picture.file.size, options) ?: return null
        val (width, height) = source.width.toFloat() to source.height.toFloat()
        val scale = if (picture.isPhoto) side / minOf(width, height) else side / maxOf(width, height)
        val drawn = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        // One of a few large pixels keeps them.
        val isSmall = maxOf(bounds.outWidth, bounds.outHeight) <= 64
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            isFilterBitmap = !isSmall
            shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(
                    Matrix().apply {
                        setScale(scale, scale)
                        postTranslate((side - width * scale) / 2, (side - height * scale) / 2)
                    },
                )
            }
        }
        val frame =
            if (picture.isPhoto) RectF(0f, 0f, side.toFloat(), side.toFloat())
            else RectF(0f, 0f, width * scale, height * scale).apply {
                offset((side - width()) / 2, (side - height()) / 2)
            }
        val corner = if (picture.isPhoto) px(RADIUS).toFloat() else 0f
        Canvas(drawn).drawRoundRect(frame, corner, corner, paint)
        return drawn
    }

    /** The days until then: a bar for each shift, and a dot for a day off. */
    private fun strip(marks: String): Bitmap {
        val scale = px(STRIP) / STRIP
        val picture = Bitmap.createBitmap(px(STRIP), px(BAR), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(picture).apply { scale(scale, scale) }
        val step = minOf(STRIP / marks.length, WIDEST)
        val width = (step - 1.6f).coerceIn(1.5f, 7f)
        for ((index, mark) in marks.withIndex()) {
            val x = step * (index + .5f)
            val tone = TONES[mark.lowercaseChar()]
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = tone ?: if (mark == 'o') OFF else UNKNOWN
                alpha = if (tone == null) 153 else if (mark.isLowerCase() && mark != 's') 87 else 255
            }
            if (tone == null) canvas.drawCircle(x, BAR / 2, (width / 2).coerceIn(1f, 1.8f), paint)
            else canvas.drawRoundRect(RectF(x - width / 2, 0f, x + width / 2, BAR), width / 2, width / 2, paint)
        }
        return picture
    }

    private companion object {
        const val SMALL = "d_day_small"
        const val HEADER = "디데이"

        // The drawing, in dp.
        const val PICTURE = 52f
        const val RADIUS = 13f
        const val STRIP = 108f
        const val BAR = 7f
        const val WIDEST = 12f

        /** To be seen on a light ground and on a dark one. */
        val TONES = mapOf(
            'd' to 0xFFFFC94F.toInt(), 'e' to 0xFFFF9F86.toInt(), 'n' to 0xFF5A60EE.toInt(),
            'c' to 0xFF98A0AE.toInt(), 's' to 0xFF98A0AE.toInt(),
        )
        const val OFF = 0xFF3FA58B.toInt()
        const val UNKNOWN = 0xFF98A0AE.toInt()
    }
}
