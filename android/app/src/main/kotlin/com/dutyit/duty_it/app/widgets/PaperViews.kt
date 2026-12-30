package com.dutyit.app.widgets

import android.content.Context
import android.content.res.ColorStateList
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import com.dutyit.app.R

/** [color], `0xC63C33`, with nothing shining through. */
internal fun opaque(color: Int): Int = color or 0xFF000000.toInt()

/**
 * Lays the roster on the calendar's paper, and writes on it in inks that can be read there. Between its
 * [looks] on a light phone and on a dark one the launcher chooses, as for all colours.
 */
@RequiresApi(Build.VERSION_CODES.S)
internal class PaperViews(
    private val context: Context, looks: Pair<PaperLook, PaperLook>, private val art: PaperArt,
) {
    private val light = looks.first
    private val dark = looks.second

    /** What shows of a scene under so many [weeks] that begin [height] dp above the edge of a widget. */
    fun ground(weeks: Int, width: Int, height: Int): PaperGround? =
        if (light.picture == null) null else PaperGround.under(weeks, width.toFloat(), height.toFloat())

    fun height(ground: PaperGround, width: Int): Int = art.height(ground, width)

    /** The [page] of a widget [width] dp wide on the paper, over the [ground] of its scene. */
    fun lay(page: RemoteViews, width: Int, ground: PaperGround? = null): RemoteViews =
        RemoteViews(context.packageName, R.layout.widget_paper).apply {
            setIcon(R.id.ground, "setImageIcon", art.ground(light), art.ground(dark))

            val pattern = light.pattern
            setImageViewBitmap(R.id.print, pattern?.let(art::print))
            setColorInt(R.id.print, "setColorFilter", opaque(light.ink ?: 0xFFFFFF), opaque(dark.ink ?: 0xFFFFFF))
            setViewVisibility(R.id.print, visible(pattern != null))
            val isStarry = pattern == PaperPattern.NIGHT
            setImageViewBitmap(R.id.gold, if (isStarry) art.gold else null)
            setInt(R.id.gold, "setColorFilter", opaque(GOLD))
            setViewVisibility(R.id.gold, visible(isStarry))

            val dot = art.dot(width)
            val scenes = ground?.let { art.scene(light, it, dot) to art.scene(dark, it, dot) }
            setIcon(R.id.scene, "setImageIcon", scenes?.first, scenes?.second)
            setViewVisibility(R.id.scene, visible(scenes?.first != null))

            // The paper takes the place of its own ground.
            page.setInt(android.R.id.background, "setBackgroundResource", 0)
            removeAllViews(R.id.page)
            addView(R.id.page, page)
        }

    private fun visible(shows: Boolean) = if (shows) View.VISIBLE else View.GONE

    private fun colors(views: RemoteViews, id: Int, method: String, of: (PaperLook) -> Int) =
        views.setColorInt(id, method, opaque(of(light)), opaque(of(dark)))

    private fun tint(views: RemoteViews, id: Int, of: (PaperLook) -> Int) = views.setColorStateList(
        id, "setBackgroundTintList", ColorStateList.valueOf(of(light)), ColorStateList.valueOf(of(dark)),
    )

    /** Has the text [id] in the [ink] of the paper. */
    fun write(views: RemoteViews, id: Int, ink: (PaperLook) -> Int) = colors(views, id, "setTextColor", ink)

    /** Something to press, with a picture on it. */
    fun button(views: RemoteViews, id: Int) {
        colors(views, id, "setColorFilter") { it.text }
        tint(views, id) { it.text or ((if (it.isNight) 0x14 else 0x0D) shl 24) }
    }

    /** A number that may lie on a name. */
    fun count(views: RemoteViews, id: Int) {
        write(views, id) { it.muted }
        tint(views, id) { opaque(it.card) }
    }

    /** The duty of a friend with the [colors]: the [fill] behind it, and its letter. */
    fun friend(views: RemoteViews, fill: Int, letter: Int, colors: Pair<Int, Int>) {
        colors(views, fill, "setColorFilter") { mixed(it.ground.first(), colors.first, if (it.isNight) .38f else .2f) }
        write(views, letter) { if (it.isNight) mixed(colors.first, 0xFFFFFF, .62f) else colors.second }
    }

    /** The ring around a day off that a friend has as well. */
    fun ring(views: RemoteViews, id: Int) = tint(views, id) { opaque(if (it.isNight) 0x4FD8B3 else 0x0A765C) }

    private companion object {
        const val GOLD = 0xFFE7A0
    }
}
