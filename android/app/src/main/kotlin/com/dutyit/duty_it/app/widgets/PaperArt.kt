package com.dutyit.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.drawable.Icon
import android.os.Build
import androidx.annotation.RequiresApi
import java.io.IOException
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Draws papers for a widget up to [width] by [height] dp large, as the app's `PaperPainter` and its
 * scenes have them. It has several sizes at once, which share one picture.
 */
@RequiresApi(Build.VERSION_CODES.S)
internal class PaperArt(private val context: Context, private val width: Float, private val height: Float) {
    private val density = context.resources.displayMetrics.density
    private val prints = mutableMapOf<Any, Bitmap>()
    private val icons = mutableMapOf<Any, Icon?>()

    /** The colours of [look] from top to foot, to be stretched. */
    fun ground(look: PaperLook): Icon? = icons.getOrPut(look.ground) {
        val colors = look.ground.map(::opaque).let { if (it.size == 1) it + it else it }.toIntArray()
        icon(1, GROUND) { canvas ->
            val paint = Paint().apply {
                shader = LinearGradient(0f, 0f, 0f, GROUND.toFloat(), colors, null, Shader.TileMode.CLAMP)
            }
            canvas.drawPaint(paint)
        }
    }

    /** What is printed on a paper but its golden stars, for the launcher to give it a colour. */
    fun print(pattern: PaperPattern): Bitmap = prints.getOrPut(pattern) {
        printed {
            when (pattern) {
                PaperPattern.GRID -> {
                    lines(first = 13, every = 14, isUpright = true)
                    lines(first = 13, every = 14)
                }
                PaperPattern.LINE -> lines(first = 23, every = 24)
                PaperPattern.DOT -> specks(12f, 12f, 0f, 0f, 1.3f)
                PaperPattern.KRAFT -> {
                    specks(23f, 17f, 6.9f, 6.8f, .65f, half = 1.95f)
                    specks(31f, 29f, 21.7f, 20.3f, .55f, half = 1.3f)
                    specks(11f, 13f, 5.5f, 6.5f, .85f)
                }
                PaperPattern.NIGHT -> {
                    star(.12f, .18f, 1.3f, .9f)
                    star(.63f, .09f, 1f, .7f)
                    star(.33f, .67f, 1f, .6f)
                    star(.51f, .88f, 1.3f, .8f)
                }
                PaperPattern.SNOW -> {
                    specks(52f, 56f, 14f, 18f, 2.3f)
                    specks(52f, 56f, 40f, 44f, 1.7f)
                    specks(52f, 56f, 30f, 8f, 1.2f)
                }
            }
        }
    }

    val gold: Bitmap get() = prints.getOrPut("gold") { printed { star(.82f, .41f, 1.6f, 1f) } }

    /**
     * How large a dot of a picture is in a widget [width] dp wide: whole pixels, or some would be larger
     * than others.
     */
    fun dot(width: Int): Int =
        max((2 * density).roundToInt(), ceil(width * density / PaperGround.WIDTH).toInt())

    /** What the weeks leave free for [ground] in such a widget, in dp. */
    fun height(ground: PaperGround, width: Int): Int = ceil(ground.leaves * dot(width) / density).toInt()

    /** The [ground] of a scene in dots of so many pixels. Null for a picture that is not there. */
    fun scene(look: PaperLook, ground: PaperGround, dot: Int): Icon? = icons.getOrPut(Triple(look, ground, dot)) {
        val picture = look.picture?.let(::picture) ?: return@getOrPut null
        // 콩이 stands on the edge where not all of it shows.
        val foot = PaperGround.HEIGHT - if (ground == PaperGround.WHOLE) 0 else look.underfoot
        val rows = ground.gone.coerceAtMost(foot)
        val (width, height) = PaperGround.WIDTH * dot to rows * dot
        icon(width, height) { canvas ->
            val all = RectF(0f, 0f, width.toFloat(), height.toFloat())
            val rough = Paint().apply { isFilterBitmap = false }
            canvas.drawBitmap(picture, Rect(0, foot - rows, PaperGround.WIDTH, foot), all, rough)
            val fade = Paint().apply {
                xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
                shader = LinearGradient(
                    0f, height - ground.gone * dot.toFloat(), 0f, height - ground.solid * dot, 0, opaque(0),
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRect(all, fade)
        }
    }

    private fun picture(name: String): Bitmap? = try {
        val options = BitmapFactory.Options().apply { inScaled = false }
        context.assets.open("flutter_assets/$name").use { BitmapFactory.decodeStream(it, null, options) }
            ?.takeIf { it.width == PaperGround.WIDTH && it.height == PaperGround.HEIGHT }
    } catch (_: IOException) {
        null
    }

    private fun icon(width: Int, height: Int, draw: (Canvas) -> Unit): Icon =
        Icon.createWithBitmap(drawn(width, height, Bitmap.Config.ARGB_8888, draw))

    /** A launcher that has just resized the widget shows this one until there is another. */
    private fun printed(draw: Press.() -> Unit): Bitmap = drawn(
        ((width + SPARE) * density).toInt(), ((height + SPARE) * density).toInt(), Bitmap.Config.ALPHA_8,
    ) { Press(it).draw() }

    private fun drawn(width: Int, height: Int, config: Bitmap.Config, draw: (Canvas) -> Unit): Bitmap =
        Bitmap.createBitmap(width, height, config).apply {
            density = context.resources.displayMetrics.densityDpi
            draw(Canvas(this))
        }.asShared()

    /** Prints on a canvas, measured in dp. */
    private inner class Press(private val canvas: Canvas) {
        private val ink = Paint(Paint.ANTI_ALIAS_FLAG)

        fun lines(first: Int, every: Int, isUpright: Boolean = false) {
            val end = if (isUpright) canvas.width else canvas.height
            val thickness = density.roundToInt().coerceAtLeast(1)
            for (index in 0..end) {
                val at = ((first + index * every) * density).roundToInt()
                if (at >= end) return
                if (isUpright) canvas.drawRect(Rect(at, 0, at + thickness, canvas.height), ink)
                else canvas.drawRect(Rect(0, at, canvas.width, at + thickness), ink)
            }
        }

        /**
         * One speck in each tile of [width] by [height], [x] and [y] from its corner. It is [half] as
         * wide as this on either side.
         */
        fun specks(
            width: Float, height: Float, x: Float, y: Float, radius: Float, half: Float = radius, alpha: Float = 1f,
        ) {
            ink.alpha = (alpha * 255).roundToInt()
            for (column in 0..(canvas.width / density / width).toInt() + 1) {
                for (row in 0..(canvas.height / density / height).toInt() + 1) {
                    val (left, top) = (x + column * width) * density to (y + row * height) * density
                    val (across, down) = half * density to radius * density
                    canvas.drawOval(left - across, top - down, left + across, top + down, ink)
                }
            }
        }

        fun star(x: Float, y: Float, radius: Float, alpha: Float) =
            specks(140f, 120f, x * 140, y * 120, radius, alpha = alpha)
    }

    private companion object {
        /** So many steps from the first colour to the last. */
        const val GROUND = 256

        const val SPARE = 24
    }
}
