package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/**
 * The roster widgets must say what the app would. `test/fixtures/home_widgets.json` holds the file
 * the app writes for them, and what they read there.
 */
class DutyRulesTest {
    @get:Rule val folder = TemporaryFolder()

    private val fixture = JSONObject(File("../../test/fixtures/home_widgets.json").readText())
    private val duty = fixture.getJSONObject("duty")
    private val file = DutyFile.of(duty.getJSONObject("file"))!!

    private fun cases(name: String, parent: JSONObject = duty): List<JSONObject> =
        parent.children(name).also { assertTrue(name, it.isNotEmpty()) }

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    /** `yyyy-MM-ddTHH:mm` in Korea. */
    private fun wall(at: Long?): String? = at?.let { "${SeoulTime.isoDate(it)}T${SeoulTime.clock(it)}" }

    private fun JSONObject.string(key: String): String = optString(key)
    private fun JSONObject.strings(key: String): List<String> =
        getJSONArray(key).let { list -> (0 until list.length()).map(list::getString) }

    /** As the fixture writes a week: `(27D) 28N-29N 30O`. */
    private fun drawn(cells: List<DutyCell>): String = cells.joinToString("") {
        val mark = if (it.isRed && SeoulTime.weekday(it.day) != 0) "!" else ""
        val text = "${it.number}${it.duty?.letter.orEmpty()}$mark"
        (if (it.joinsPrevious) "-" else " ") + if (it.isFaded) "($text)" else text
    }.trim()

    @Test fun readsTheDaysTheAppLeft() {
        val night = file.week(at("2026-12-28T10:00")).first().duty!!
        assertEquals("나이트", night.name)
        assertEquals(DutyKind.NIGHT, night.kind)
        assertEquals("2026-12-28T23:00", wall(night.shift?.start))
        assertEquals("2026-12-29T07:00", wall(night.shift?.end))
        val days = JSONArray(
            """[{"day":"2026-12-28","letter":"X","kind":"moonlight","start":"2026-12-28T09:00",
                "end":"2026-12-28T09:00"},{"letter":"D"}]""",
        ).objects().map(DutyDay::of)
        assertEquals(DutyKind.UNKNOWN, days.first()?.kind)
        assertEquals("X", days.first()?.name)
        assertNull(days.first()?.shift)
        assertNull(days.last())
    }

    @Test fun nothingIsReadOfANewerOrBrokenFile() {
        val json = duty.getJSONObject("file")
        assertNull(DutyFile.of(null))
        assertNull(DutyFile.of(JSONObject("$json").put("version", 2)))
        assertNull(DutyFile.of(JSONObject("$json").put("moments", JSONArray())))
    }

    @Test fun cards() = cases("cards").forEach {
        val card = file.card(at(it.string("now")))
        assertEquals(it.string("title"), card.title)
        assertEquals(it.string("detail"), card.detail)
        assertEquals(it.text("to"), wall(card.to))
        assertEquals(it.optBoolean("isEmpty"), card.isEmpty)
    }

    @Test fun nextDuties() = cases("nexts").forEach {
        val now = it.string("now")
        val next = file.next(at(now))
        assertEquals(now, it.string("state"), next.state)
        assertEquals(now, it.string("date"), next.date)
        assertEquals(now, it.string("title"), next.title)
        assertEquals(now, it.string("text"), next.text)
        assertEquals(now, it.string("figure"), next.figure)
        assertEquals(now, it.string("caption"), next.caption)
        assertEquals(now, it.text("to"), wall(next.to))
        assertEquals(now, if (it.optBoolean("adds")) DutyFile.ADD_LINK else DutyFile.LINK, next.link)
    }

    @Test fun aNextDutyIsNeverToldInWordsThatGoStale() {
        var now = at("2026-12-27T00:00")
        while (now < at("2027-01-08T00:00")) {
            for (isTimely in listOf(true, false)) {
                val next = file.next(now, isTimely)
                val words = "${next.state} ${next.date} ${next.title} ${next.text} ${next.figure} ${next.caption}"
                assertFalse(words, Regex("오늘|내일|모레|어제").containsMatchIn(words))
                // Drawn again in time or not, the clock does not run below zero.
                next.to?.let { assertTrue(words, isTimely && it - now > NextDuty.SOON) }

                val notice = file.notice(now, isTimely)
                val told = "${notice.title} ${notice.text} ${notice.label}"
                assertFalse(told, Regex("오늘|내일|모레|어제").containsMatchIn(told))
                assertEquals(told, next.to, notice.to)
                assertEquals(told, next.link, notice.link)
            }
            now += 7 * SeoulTime.MINUTE
        }
    }

    /** Between two of the moments to draw at, nothing of what is drawn changes. */
    @Test fun isDrawnAgainWheneverItChanges() {
        val end = at("2027-01-08T00:00")
        var drawnAt = at("2026-12-28T00:00")
        while (drawnAt < end) {
            val again = (file.changes + SeoulTime.midnight(drawnAt, 1)).filter { it > drawnAt }.min()
            assertEquals(wall(drawnAt), file.next(drawnAt), file.next(again - 1))
            assertEquals(wall(drawnAt), file.notice(drawnAt), file.notice(again - 1))
            drawnAt = again
        }
    }

    @Test fun withoutAlarmsItGivesTheTimeOfDay() {
        val leaving = file.next(at("2026-12-28T09:00"), isTimely = false)
        assertEquals("22:20" to "출발", leaving.figure to leaving.caption)
        val working = file.next(at("2026-12-29T06:55"), isTimely = false)
        assertEquals("07:00" to "퇴근", working.figure to working.caption)
        // It may still stand there hours after the duty.
        assertEquals("근무" to "12.28 월", working.state to working.date)
        assertEquals("1.1 금", file.next(at("2026-12-30T10:00"), isTimely = false).figure)

        // The same goes for the one in the notification shade.
        val late = file.notice(at("2026-12-29T03:00"), isTimely = false)
        assertEquals("나이트 23:00–07:00" to "12.28 월 · 22:20 출발", late.title to late.text)
        assertEquals("" to null, late.label to late.to)
    }

    @Test fun notices() = cases("notices").forEach {
        val now = it.string("now")
        val notice = file.notice(at(now))
        assertEquals(now, it.string("title"), notice.title)
        assertEquals(now, it.string("text"), notice.text)
        assertEquals(now, it.string("label"), notice.label)
        assertEquals(now, it.text("to"), wall(notice.to))
        assertEquals(now, it.text("letter"), notice.day?.letter)
    }

    @Test fun withoutAWayToWorkANoticeOnlyTellsTheDay() {
        val json = JSONObject("${duty.getJSONObject("file")}")
        json.children("days").forEach { it.remove("leave") }
        assertEquals("12.28 월", DutyFile.of(json)!!.notice(at("2026-12-28T09:00")).text)
    }

    @Test fun aNoticeSwipedAwayIsGoneUntilTheNextDuty() {
        val store = WidgetStore(folder.root)
        assertNull(store.swipedNotice)
        store.swipedNotice = file.notice(at("2026-12-28T09:00")).about
        assertEquals(store.swipedNotice, file.notice(at("2026-12-28T22:15")).about)
        assertEquals(store.swipedNotice, file.notice(at("2026-12-29T03:00")).about)
        assertFalse(store.swipedNotice == file.notice(at("2026-12-29T07:00")).about)
        // A sentence comes back once there is a duty.
        assertEquals(0, file.notice(at("2027-01-04T12:00")).about)
        store.swipedNotice = null
        assertNull(store.swipedNotice)
    }

    @Test fun weeks() = cases("weeks").forEach {
        val now = at(it.string("now"))
        assertEquals(it.string("title"), file.weeksTitle(now, 2))
        assertEquals(it.string("nextFree"), file.nextFree(now))
        assertEquals(it.strings("rows"), file.weeks(now, 2).map(::drawn))
        // Apart from the bars, which the lock screen of an iPhone has none of.
        assertEquals(it.string("week"), drawn(file.week(now)).replace('-', ' '))
        assertEquals(listOf(true) + List(6) { false }, file.week(now).map(DutyCell::isToday))
    }

    @Test fun months() = cases("months").forEach {
        val month = file.month(at(it.string("now")), it.getInt("offset"))
        val name = "${it.string("now")} ${it.getInt("offset")}"
        assertEquals(name, it.getInt("shown"), month.offset)
        assertEquals(name, it.string("title"), month.title)
        assertEquals(name, it.string("note"), month.note)
        assertEquals(name, it.getBoolean("isEmpty"), month.isEmpty)
        assertEquals(name, it.strings("rows"), month.weeks.map(::drawn))
        assertEquals(name, month.offset > -1, month.hasPrevious)
        assertEquals(name, month.offset < 2, month.hasNext)
    }

    @Test fun daysLeadToThemselves() {
        val day = at("2027-01-09")
        assertEquals("dutyit://duty?date=2027-01-09", DutyFile.link(day))
        assertEquals("dutyit://duty?date=2027-01-09&add=1", DutyFile.link(day, adds = true))
        val today = file.week(at("2026-12-28T10:00")).first()
        assertEquals("12.28 월요일, 오늘, 나이트", today.spoken)
        assertEquals("1.7 목요일, 근무 없음", file.week(at("2027-01-07T10:00")).first().copy(isToday = false).spoken)
    }

    @Test fun aMonthTurnedToComesBackAtMidnight() {
        val store = WidgetStore(folder.root)
        val now = at("2026-12-28T23:50")
        assertEquals(0, store.dutyPage(7, now))
        assertTrue(store.turnDutyPage(7, 1, now))
        assertTrue(store.turnDutyPage(8, -1, now))
        assertEquals(1, store.dutyPage(7, now))
        assertEquals(-1, store.dutyPage(8, now))
        val tomorrow = at("2026-12-29T00:00")
        assertEquals(0, store.dutyPage(7, tomorrow))
        // The next turn forgets those of the day before.
        assertTrue(store.turnDutyPage(9, 2, tomorrow))
        val kept = JSONObject(folder.root.resolve("duty_pages.json").readText())
        assertEquals(listOf("9"), kept.keys().asSequence().toList())
    }

    @Test fun skies() {
        for (case in cases("sky", fixture)) {
            val name = case.string("name")
            val sky = DutySky.at(at("2026-12-28T${case.string("sample")}"))
            assertEquals(name, sky.name.lowercase())
            assertEquals(sky, DutySky.at(at("2026-12-28T${case.string("from")}")))
            assertEquals(name, case.getBoolean("isLight"), sky.isLight)
            val drawable = File("src/main/res/drawable/duty_sky_$name.xml").readText()
            val colors = Regex("""android:(?:start|center|end)Color="#(\w{6})"""").findAll(drawable).map { it.groupValues[1] }
            assertEquals(name, case.strings("colors"), colors.toList())
        }
        assertEquals("2026-12-28T06:00", wall(DutySky.nextChange(at("2026-12-28T00:00"))))
        assertEquals("2026-12-28T19:00", wall(DutySky.nextChange(at("2026-12-28T17:20"))))
        assertNull(DutySky.nextChange(at("2026-12-28T19:00")))
    }
}
