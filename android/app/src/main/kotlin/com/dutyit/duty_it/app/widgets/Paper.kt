package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/** [color] with [part] of [other] in it, both `0xC63C33`. */
internal fun mixed(color: Int, other: Int, part: Float): Int = listOf(16, 8, 0).fold(0) { mixed, shift ->
    val (from, to) = (color shr shift and 0xFF) to (other shr shift and 0xFF)
    mixed or (Math.round(from + (to - from) * part) shl shift)
}

/** What is printed on a paper, by the names the app's `PlainPaper` has. */
internal enum class PaperPattern {
    GRID, DOT, LINE, KRAFT, NIGHT, SNOW;

    companion object {
        /** One newer than this widget is left out. */
        fun of(code: String?): PaperPattern? = entries.find { it.name.lowercase(Locale.ROOT) == code }
    }
}

/** How the calendar's paper looks in one light, and the inks that can be read on it. */
internal data class PaperLook(
    val isNight: Boolean,
    /** Its colours from top to foot. */
    val ground: List<Int>,
    val pattern: PaperPattern?,
    /** What it is printed in. Stars have colours of their own. */
    val ink: Int?,
    /** The ground of a scene, by its name among the app's assets. */
    val picture: String?,
    /** So many dots at its foot lie under 콩이's feet. */
    val underfoot: Int,
    val text: Int,
    val muted: Int,
    val sunday: Int,
    val saturday: Int,
) {
    /** Behind what lies over something else. */
    val card: Int get() = mixed(ground.first(), 0xFFFFFF, if (isNight) .07f else .72f)

    companion object {
        fun of(json: JSONObject?): PaperLook? {
            val ground = json?.opt("ground") as? JSONArray ?: return null
            return PaperLook(
                isNight = json.opt("isNight") == true,
                ground = (0 until ground.length()).mapNotNull { color(ground.opt(it)) }.ifEmpty { return null },
                pattern = PaperPattern.of(json.text("pattern")),
                ink = color(json.opt("ink")),
                picture = json.text("picture"),
                underfoot = json.number("underfoot")?.toInt()?.coerceIn(0, PaperGround.HEIGHT) ?: 0,
                text = color(json.opt("text")) ?: return null,
                muted = color(json.opt("muted")) ?: return null,
                sunday = color(json.opt("sunday")) ?: return null,
                saturday = color(json.opt("saturday")) ?: return null,
            )
        }

        private fun color(value: Any?): Int? = (value as? Int)?.takeIf { it in 0..0xFFFFFF }
    }
}

/**
 * The paper somebody laid their calendar on, which the app leaves for the widgets that show weeks: the
 * Dart `WidgetPaper`.
 */
internal class WidgetPaper private constructor(private val months: List<Pair<PaperLook, PaperLook>>) {
    /** In the month of [day], on a light phone and on a dark one. */
    fun looks(day: Long): Pair<PaperLook, PaperLook> = months[SeoulTime.month(day) - 1]

    companion object {
        /** Null for a plain calendar, and for whoever wants plain widgets. */
        fun of(json: JSONObject?): WidgetPaper? {
            if (json == null || !json.supportedWidgetFormat()) return null
            val looks = (json.opt("looks") as? JSONArray ?: return null).objects().map {
                val light = PaperLook.of(it.child("light"))
                val dark = PaperLook.of(it.child("dark"))
                if (light == null || dark == null) null else light to dark
            }
            val months = json.opt("months") as? JSONArray ?: return null
            if (months.length() != 12) return null
            return WidgetPaper(List(12) { looks.getOrNull(months.opt(it) as? Int ?: -1) ?: return null })
        }
    }
}

/** How much of a scene's ground shows under the weeks of a month: the app's `WidgetGround`. */
internal enum class PaperGround(
    /** So many dots the weeks leave free. */
    val leaves: Int,
    /** The lowest a week may get for it. Under any lower one, names would lose their letters. */
    private val least: Int,
    /** From its foot on, it shows up to here, and until [gone] no more. */
    val solid: Float,
    val gone: Int,
) {
    /** All of it, the last week over its hills and roofs. */
    WHOLE(leaves = 46, least = 68, solid = 57f, gone = 84),

    /** What 콩이 stands on, up to a little above the ears. */
    STRIP(leaves = 20, least = 43, solid = 18.5f, gone = 29);

    /** How high the weeks end above the edge of a widget [width] wide. */
    fun height(width: Float): Float = leaves * dot(width)

    companion object {
        /** The dots of the picture. */
        const val WIDTH = 198
        const val HEIGHT = 84

        /**
         * How large one is, in dp. The picture is as wide as a phone's widget at two to the dot, and
         * larger under a wider one.
         */
        fun dot(width: Float): Float = (width / WIDTH).coerceAtLeast(2f)

        /** What there is room for with [weeks] that begin [height] above the edge. */
        fun under(weeks: Int, width: Float, height: Float): PaperGround? =
            entries.find { (height - it.height(width)) / weeks >= it.least }
    }
}
