package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The widget of the days off with friends must say what the app would.
 * `test/fixtures/home_widgets.json` holds the file the app writes for it, and what stands there when.
 */
class TogetherRulesTest {
    private val fixture = JSONObject(File("../../test/fixtures/home_widgets.json").readText())
        .getJSONObject("together")
    private val file = TogetherFile.of(fixture.getJSONObject("file"))!!

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    @Test fun saysTheNextDay() {
        val shown = fixture.children("shown")
        assertTrue(shown.isNotEmpty())
        for (item in shown) {
            val now = item.getString("now")
            val face = file.face(at(now), hidesNames = item.optBoolean("hidesNames"))
            assertEquals(now, item.getString("title"), face.title)
            assertEquals(now, item.getString("text"), face.text)
            assertEquals(now, item.getString("number"), face.number)
            assertNotNull(now, face.colors)
        }
    }

    @Test fun givesTheDateWhereItMayBeDrawnLate() {
        val face = file.face(at("2026-12-30T23:59"), hidesNames = false, isTimely = false)
        assertEquals("12.31 · 목요일", face.title)
        assertEquals("12월 31일", face.date)
    }

    @Test fun changesWhenLittleIsLeftOfADay() {
        assertEquals(
            fixture.getJSONObject("file").children("days").map { it.time("until") }, file.changes,
        )
    }

    @Test fun nothingIsReadOfANewerOrBrokenFile() {
        assertNull(TogetherFile.of(null))
        assertNull(TogetherFile.of(JSONObject("""{"version":1,"days":[]}""")))
        assertNull(TogetherFile.of(JSONObject("""{"version":2,"title":"곧"}""")))
        val day = """{"day":"2026-12-31","until":"2026-12-31T17:00","text":"김서연님과 같이 쉬어요"}"""
        val broken = """{"day":"2026-12-30","text":"언제까지인지 몰라요"}"""
        val file = TogetherFile.of(JSONObject("""{"title":"친구를 추가해 주세요","days":[$broken,$day]}"""))!!
        // Nothing tells who it is, so nothing is said of it once names are hidden.
        val face = file.face(at("2026-12-30T09:00"), hidesNames = true)
        assertEquals("내일 · 목요일", face.title)
        assertEquals("친구와 같이 쉬어요", face.text)
        assertEquals(TogetherColors.of(JSONArray()), face.colors)
        // Nobody to have a day off with has no colour either.
        assertNull(file.face(at("2027-01-01"), hidesNames = true).colors)
    }
}
