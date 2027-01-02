package com.dutyit.app.widgets

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The widget of the D-day must say what the app would. `test/fixtures/home_widgets.json` holds the
 * file the app writes for it, and what stands there when.
 */
class DDayRulesTest {
    private val fixture = JSONObject(File("../../test/fixtures/home_widgets.json").readText())
        .getJSONObject("dDay")
    private val file = DDayFile.of(fixture.getJSONObject("file"))!!

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    @Test fun saysHowFarItIs() {
        val shown = fixture.children("shown")
        assertTrue(shown.isNotEmpty())
        for (item in shown) {
            val now = item.getString("now")
            val face = file.face(at(now), hidesNames = item.optBoolean("hidesNames"))
            assertEquals(now, item.getString("figure"), face.figure)
            if (face.figure.isEmpty()) {
                assertEquals("디데이를 정해 주세요", face.name)
                assertEquals("캘린더에서 날짜 고르기", face.line)
                continue
            }
            assertEquals(now, item.getString("name"), face.name)
            assertEquals(now, item.getString("line"), face.line)
            assertEquals(now, item.getString("marks"), face.marks)
        }
    }

    @Test fun givesTheDateWhereItMayBeDrawnLate() {
        val face = file.face(at("2026-12-28T09:00"), hidesNames = false, isTimely = false)
        assertEquals("1.2", face.figure)
        assertEquals("토요일", face.line)
        assertEquals("", face.marks)
    }

    @Test fun changesWithEveryShiftThatEnds() {
        assertEquals(
            fixture.getJSONObject("file").children("moments").map { it.time("at") }, file.changes,
        )
    }

    @Test fun nothingIsReadOfANewerOrBrokenFile() {
        assertNull(DDayFile.of(null))
        assertNull(DDayFile.of(JSONObject("""{"version":2,"title":"곧"}""")))
        assertNull(DDayFile.of(JSONObject("""{"version":1,"date":"2027-01-02"}""")))
        // Without duties it is the date that stands there.
        val plain = DDayFile.of(JSONObject("""{"title":"정해 주세요","date":"2027-01-02","name":"여행"}"""))!!
        assertEquals("1월 2일 (토)", plain.face(at("2026-12-28T09:00"), hidesNames = false).line)
    }

    @Test fun whatWasWorkedOutLongAgoIsNotSaidAnyMore() {
        val old = """{"title":"정해 주세요","date":"2027-06-01","until":"2027-02-28",
            "moments":[{"at":"2026-12-28T00:00","line":"근무 4번"}]}"""
        val file = DDayFile.of(JSONObject(old))!!
        assertEquals("근무 4번", file.face(at("2027-02-27T09:00"), hidesNames = false).line)
        assertEquals("6월 1일 (화)", file.face(at("2027-02-28T09:00"), hidesNames = false).line)
    }
}
