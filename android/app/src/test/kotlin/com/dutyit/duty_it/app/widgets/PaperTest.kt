package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.Locale

/**
 * A widget lies on the paper the app's calendar has. `test/fixtures/home_widgets.json` holds the file
 * the app writes for it, and what becomes of it.
 */
class PaperTest {
    private val cases = JSONObject(File("../../test/fixtures/home_widgets.json").readText())
        .getJSONObject("paper")

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    /** Its light, its ground, what is printed or drawn on it, and its inks. */
    private fun text(look: PaperLook): String {
        fun hex(color: Int) = String.format(Locale.ROOT, "%06X", color)
        val parts = mutableListOf(if (look.isNight) "night" else "day", look.ground.joinToString("-", transform = ::hex))
        look.pattern?.let { parts += listOf(it.name.lowercase(Locale.ROOT), look.ink?.let(::hex) ?: "-") }
        look.picture?.let { parts += listOf(File(it).nameWithoutExtension, "${look.underfoot}") }
        return (parts + listOf(look.text, look.muted, look.sunday, look.saturday).map(::hex)).joinToString(" ")
    }

    @Test fun eachMonthHasItsPaper() {
        val all = cases.children("cases")
        assertTrue(all.isNotEmpty())
        for (item in all) {
            val paper = WidgetPaper.of(item.getJSONObject("file"))
            val shown = item.children("shown")
            assertTrue(shown.isNotEmpty())
            for (month in shown) {
                val start = String.format(Locale.ROOT, "2027-%02d-", month.getInt("month"))
                for (day in listOf("01T00:00", "28T23:59")) {
                    val looks = paper?.looks(at(start + day))
                    assertEquals("$start light", month.text("light"), looks?.first?.let(::text))
                    assertEquals("$start dark", month.text("dark"), looks?.second?.let(::text))
                    // The picture is among the app's assets, and as large as the widget takes it for.
                    for (look in listOfNotNull(looks?.first, looks?.second)) {
                        val picture = File("../../${look.picture ?: continue}").readBytes()
                        assertEquals(PaperGround.WIDTH to PaperGround.HEIGHT, size(picture))
                    }
                }
            }
        }
    }

    /** How large a lossless WebP picture is, by its first bytes. */
    private fun size(webp: ByteArray): Pair<Int, Int> {
        val bits = (0..3).sumOf { (webp[21 + it].toInt() and 0xFF) shl (8 * it) }
        return (bits and 0x3FFF) + 1 to (bits shr 14 and 0x3FFF) + 1
    }

    @Test fun theWeeksLeaveRoomForTheGround() {
        val all = cases.children("grounds")
        assertTrue(all.isNotEmpty())
        for (item in all) {
            val (width, height) = item.getDouble("width").toFloat() to item.getDouble("height").toFloat()
            val ground = PaperGround.under(item.getInt("weeks"), width, height)
            assertEquals("$item", item.text("ground"), ground?.name?.lowercase(Locale.ROOT))
            assertEquals("$item", item.getDouble("leaves").toFloat(), ground?.height(width) ?: 0f, 0f)
        }
    }

    private val look = """{"isNight":false,"ground":[16513780],"text":1382172,"muted":6117714,
        "sunday":12593449,"saturday":2580680}"""

    private fun paper(
        light: JSONObject, dark: JSONObject? = JSONObject(look), months: List<Int> = List(12) { 0 }, version: Int = 1,
    ): WidgetPaper? = WidgetPaper.of(
        JSONObject().put("version", version).put("months", JSONArray(months))
            .put("looks", JSONArray(listOf(JSONObject().put("light", light).put("dark", dark)))),
    )

    @Test fun aPaperItCannotUseLeavesTheWidgetPlain() {
        assertNotNull(paper(JSONObject(look)))
        assertNull(WidgetPaper.of(null))
        assertNull(WidgetPaper.of(JSONObject("""{"version":1}""")))
        assertNull(paper(JSONObject(look), dark = null))
        assertNull(paper(JSONObject(look), version = 2))
        assertNull(paper(JSONObject(look), months = listOf(0, 0, 0)))
        assertNull(paper(JSONObject(look), months = List(11) { 0 } + 1))
        for (key in listOf("ground", "text", "muted", "sunday", "saturday")) {
            for (broken in listOf(null, 0x1000000, -1, "하양", JSONArray())) {
                assertNull("$key $broken", paper(JSONObject(look).put(key, broken)))
            }
        }
        // What is printed on a paper newer than this widget is left out.
        val newer = paper(JSONObject(look).put("pattern", "waves"))!!.looks(at("2026-12-30")).first
        assertNull(newer.pattern)
        assertEquals(listOf(0xFBFAF4), newer.ground)
    }
}
