package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * What stands under the duties must be what the app would show there.
 * `test/fixtures/home_widgets.json` holds the file the app writes for it, and what becomes of it.
 */
class UnderDutiesTest {
    private val cases = JSONObject(File("../../test/fixtures/home_widgets.json").readText())
        .getJSONObject("underDuties")
    private val friends = cases.getJSONObject("friend")

    private fun under(json: JSONObject?): UnderDuties = UnderDuties.of(json)

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    private fun JSONObject.numbers(key: String): List<Int> =
        getJSONArray(key).let { list -> (0 until list.length()).map(list::getInt) }

    private fun JSONArray.strings(): List<String> = (0 until length()).map(::getString)

    /** Seven days from [sunday] on, some of them faded. */
    private fun days(sunday: String, faded: List<Int> = emptyList()): List<DutyCell> = (0..6).map {
        DutyCell(
            day = SeoulTime.midnight(at(sunday), it), number = 0, duty = null, isRed = false,
            isSaturday = false, isToday = false, isFaded = it in faded,
        )
    }

    @Test fun namesFindTheirLines() {
        val entries = (under(cases.getJSONObject("file")) as UnderDuties.Entries).entries
        val weeks = cases.children("weeks")
        assertTrue(weeks.isNotEmpty())
        for (item in weeks) {
            val lines = item.getJSONArray("lines").let { all -> (0 until all.length()).map { all.getJSONArray(it).strings() } }
            val week = UnderWeek.of(
                entries, days(item.getString("week")).map { it.day }, lines.size,
                item.getInt("first")..item.getInt("last"),
            )
            val drawn = week.lines.map { line ->
                line.map {
                    val (before, after) = (if (it.fromBefore) "<" else "") to (if (it.goesOn) ">" else "")
                    "$before${it.entry.names.first()} ${it.first}-${it.last}$after"
                }
            }
            assertEquals("$item", lines, drawn)
            assertEquals("$item", item.numbers("left"), week.left)
        }
    }

    @Test fun aFriendsDutiesRunTogether() {
        val file = under(friends.getJSONObject("file"))
        val friend = (file as UnderDuties.Friend).friend
        assertEquals("아래는 김서연님 근무", friend.title)
        assertEquals("아래는 친구 근무", friend.plainTitle)
        assertEquals(0x8971BA to 0x654B9E, friend.colors)
        val weeks = friends.children("runs")
        assertTrue(weeks.isNotEmpty())
        for (item in weeks) {
            val cells = days(item.getString("week"), item.numbers("faded"))
            val runs = friend.runs(cells).map { "${it.duty.letter} ${it.columns.first}-${it.columns.last}" }
            assertEquals("$item", item.getJSONArray("runs").strings(), runs)
            assertEquals(runs.isNotEmpty(), file.isOn(cells.map { it.day }))
        }
    }

    @Test fun aScreenReaderHearsWhatIsOn() {
        for (json in listOf(cases, friends)) {
            val file = under(json.getJSONObject("file"))
            val spoken = json.children("spoken")
            assertTrue(spoken.isNotEmpty())
            for (item in spoken) {
                val day = at(item.getString("day"))
                assertEquals(item.getString("text"), file.spoken(day, hidesNames = false))
                assertEquals(item.getString("hidden"), file.spoken(day, hidesNames = true))
            }
        }
    }

    @Test fun whatItCannotUseLeavesTheDutiesAlone() {
        val days = days("2026-12-27").map { it.day }
        val entry = """{"from":"2026-12-28","to":"2026-12-28","names":["치과"]}"""
        val broken = listOf(
            """{"from":"2026-12-28","to":"2026-12-27","names":["거꾸로"]}""",
            """{"from":"2026-12-28","to":"2026-12-28","names":[]}""",
            """{"from":"언젠가","to":"2026-12-28","names":["치과"]}""",
        )
        val files = listOf(
            null, """{"version":1}""", """{"version":2,"entries":[$entry]}""", """{"version":1,"friend":{}}""",
            """{"version":1,"friend":{"title":"아래는","name":"김서연님"}}""",
            """{"version":1,"entries":$broken}""",
        )
        for (json in files) {
            val under = under(json?.let(::JSONObject))
            assertFalse("$json", under.isOn(days))
            assertEquals("", under.spoken(days[1], hidesNames = true))
        }
        // A kind newer than this widget has no colour of its own.
        val newer = JSONObject(entry).put("tone", "party")
        val read = under(JSONObject().put("version", 1).put("entries", JSONArray(listOf(newer))))
        val only = (read as UnderDuties.Entries).entries.single()
        assertEquals(UnderTone.NEUTRAL, only.tone)
        assertEquals("치과", only.spoken)
        assertEquals(1, only.count)
    }

    @Test fun theBarsGiveWayToALine() {
        // With nothing under them they have the room to themselves.
        for ((height, bar) in listOf(35 to 17f, 63 to 27.09f, 90 to 34f)) {
            val room = DutyRoom(height, isUnder = false, isFree = true)
            assertEquals(bar, room.bar, .01f)
            assertEquals(0, room.lines)
            assertEquals(0f, room.under, 0f)
        }
        for (height in 32..240) {
            val room = DutyRoom(height, isUnder = true, isFree = true)
            assertTrue("$height", room.lines in 1..2)
            assertEquals("$height", height >= 43, room.hasLetters)
            assertTrue("$height", room.bar >= 14)
            if (height > 36) assertTrue("$height", room.top + room.under <= height)
        }
        assertEquals(2, DutyRoom(120, isUnder = true, isFree = true).lines)
    }

    @Test fun beforeAndroid12ThePartsKeepTheirHeight() {
        for (height in 32..240) {
            val room = DutyRoom(height, isUnder = true, isFree = false)
            assertEquals(35f, room.top, 0f)
            assertEquals(if (room.hasLetters) 13f else 4f, room.line, 0f)
            assertEquals("$height", height >= 50, room.hasLetters)
        }
    }
}
