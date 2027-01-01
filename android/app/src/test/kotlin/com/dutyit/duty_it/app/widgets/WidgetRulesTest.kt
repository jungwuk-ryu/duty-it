package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/**
 * The home-screen widgets must read titles, dates and postings as the app does.
 * `test/fixtures/home_widgets.json` holds Dart, Swift and Kotlin to the same answers.
 */
class WidgetRulesTest {
    @get:Rule val folder = TemporaryFolder()

    private val fixture = JSONObject(File("../../test/fixtures/home_widgets.json").readText())

    private fun cases(name: String): List<JSONObject> =
        fixture.children(name).also { assertTrue(name, it.isNotEmpty()) }

    private fun at(text: String): Long = SeoulTime.parse(text)!!

    /** `yyyy-MM-ddTHH:mm` in Korea. */
    private fun wall(at: Long?): String? = at?.let { "${SeoulTime.isoDate(it)}T${SeoulTime.clock(it)}" }

    private fun JSONObject.string(key: String): String = optString(key)

    // The shared cases.

    @Test fun facilities() = cases("facilities").forEach {
        val facility = Facility.of(it.string("company"), it.string("title"), it.string("industry"))
        assertEquals(it.string("company"), it.string("expected"), facility.code)
    }

    @Test fun titlesAndNames() {
        cases("titles").forEach {
            assertEquals(it.string("expected"), WidgetText.cleanTitle(it.string("title"), it.string("owner")))
        }
        cases("eventTitles").forEach {
            assertEquals(it.string("expected"), WidgetText.eventTitle(it.string("title"), it.string("host")))
        }
        cases("organizations").forEach {
            assertEquals(it.string("expected"), WidgetText.organization(it.string("name")))
        }
    }

    @Test fun regions() {
        cases("regions").forEach {
            assertEquals(it.string("expected"), Regions.label(Regions.parse(it.string("codes"))))
        }
        assertEquals(Regions.choices.size, Regions.choices.toSet().size)
        assertEquals(setOf("SEOUL"), Regions.parse("SEOUL,MARS"))
    }

    @Test fun nextDates() = cases("nextDates").forEach {
        val name = it.string("name")
        val dates = it.children("dates").mapNotNull(ScheduleDate::of)
        val next = ScheduleItem(isEvent = true, id = 1, title = "", dates = dates).next(at(it.string("now")))
        val expected = it.child("expected")
        if (expected == null) return@forEach assertNull(name, next)
        assertEquals(name, expected.string("kind"), next?.date?.kind?.code)
        assertEquals(name, expected.getInt("days"), next?.daysLeft)
        assertEquals(name, expected.getBoolean("ongoing"), next?.isOngoing)
        assertEquals(name, expected.string("day"), next?.dayText)
        assertEquals(name, expected.string("time"), next?.timeText)
    }

    @Test fun order() {
        val order = fixture.getJSONObject("order")
        val schedule = Schedule.of(
            JSONObject().put("savedAt", order.string("now")).put("items", order.get("items")),
        )!!
        val expected = order.getJSONArray("expected")
        assertEquals(
            List(expected.length()) { expected.getLong(it) },
            schedule.dated(at(order.string("now"))).map { it.item.id } + schedule.undated.map { it.id },
        )
    }

    @Test fun postings() = cases("postings").forEach {
        val expected = it.getJSONObject("expected")
        val posting = Posting.fromServer(it.getJSONObject("json"), at("2026-12-16T10:00"))!!
        // As it is kept between loads, too.
        for (read in listOf(posting, Posting.of(JSONObject(posting.toJson().toString()))!!)) {
            assertEquals(expected.getLong("id"), read.id)
            assertEquals(expected.string("title"), read.title)
            assertEquals(expected.string("organization"), read.organization)
            assertEquals(expected.string("facility"), read.facility.code)
            assertEquals(expected.string("region"), read.place)
            assertEquals(expected.text("deadline"), wall(read.deadline))
            assertEquals(expected.text("openEnd"), read.openEnd)
            assertEquals(expected.text("postedAt"), wall(read.postedAt))
            assertEquals(expected.text("createdAt"), wall(read.createdAt))
        }
    }

    @Test fun newPostings() {
        val group = fixture.getJSONObject("newPostings")
        group.children("cases").forEachIndexed { index, it ->
            val posting = posting(index + 1L, created = it.string("createdAt"), posted = it.text("postedAt"))
            assertEquals("$it", it.getBoolean("expected"), posting!!.isNew(at(group.string("since"))))
        }
    }

    // The schedule.

    private val closesThursday =
        """{"kind":"job","id":7,"title":"서울적십자병원 정규직 간호사","dates":[{"kind":"closes","at":"2026-12-17T00:00"}]}"""
    private val undated = """{"kind":"job","id":8,"title":"채용 시까지","dates":[]}"""

    private fun schedule(
        vararg items: String, savedAt: String = "2026-12-16T10:00", past: Boolean = false,
    ): Schedule = Schedule.of(
        JSONObject().put("savedAt", savedAt).put("isSignedIn", true).put("hasPast", past)
            .put("items", JSONArray("[${items.joinToString(",")}]")),
    )!!

    private fun face(
        schedule: Schedule, now: String = "2026-12-16T10:00", events: WeekEvents? = null,
        hidesNames: Boolean = false,
    ) = ScheduleFace.of(schedule, events, hidesNames, at(now))

    private fun week(now: String) = WeekEvents(
        at(now),
        listOf(
            """{"id":21,"title":"행사 21","startAt":"2026-12-18T16:30:00"}""",
            """{"id":22,"title":"행사 22","startAt":"2026-12-19T09:30:00","recruitmentEndAt":"2026-12-15T23:59:00"}""",
            """{"id":23,"title":"행사 23","startAt":"2026-12-22T13:20:00"}""",
            """{"id":24,"title":"행사 24","startAt":"2026-12-16T09:00:00"}""",
        ).mapNotNull { WeekEvent.fromServer(JSONObject(it)) },
    )

    @Test fun theDaysLeftFollowTheClockWithoutTheApp() {
        val schedule = schedule(closesThursday)
        fun row(now: String) = face(schedule, now).rows.firstOrNull()
        assertEquals("D-3", row("2026-12-14T23:59")?.day)
        assertEquals("D-2", row("2026-12-15T00:00")?.largeDay)
        assertEquals("채용 마감 · 12.17 목", row("2026-12-15T00:00")?.shortText)
        // Drawn late, "내일" would be wrong; the date is not.
        assertEquals("17일", row("2026-12-16T10:00")?.day)
        assertEquals("17일 목", row("2026-12-16T10:00")?.largeDay)
        assertEquals("채용 마감", row("2026-12-16T10:00")?.shortText)
        assertEquals("채용 마감 · 12.17 목", row("2026-12-16T10:00")?.text)
        assertFalse(row("2026-12-16T23:59")!!.isDueToday)
        assertTrue(row("2026-12-17T23:59")!!.isDueToday)
        assertNull(row("2026-12-18T00:00"))
        assertEquals(listOf("2026-12-18T00:00"), schedule.changes.map(::wall))
    }

    @Test fun hiddenNamesSayNothingOfLookingForAJob() {
        val row = face(schedule(closesThursday), hidesNames = true).rows.single()
        assertEquals("이름을 가린 마감", row.title)
        assertEquals("마감 · 12.17 목", row.text)
        assertEquals("마감", row.shortText)
    }

    @Test fun anEventUnderWayNamesItsEnd() {
        val running =
            """{"kind":"event","id":9,"title":"특강","dates":[{"kind":"starts","at":"2026-12-10T09:00","until":"2026-12-17T18:00"}]}"""
        val row = face(schedule(running)).rows.single()
        assertEquals("진행 중", row.day)
        assertEquals("행사 · 12.17 목까지", row.text)
        assertEquals("행사 · 12.17 목까지", row.shortText)
        assertFalse(row.isSoon)
    }

    @Test fun countsAndAge() {
        assertEquals("2건", face(schedule(closesThursday, undated)).note)
        assertEquals(1, face(schedule(closesThursday, undated)).undated)
        assertEquals("1건", face(schedule(closesThursday, savedAt = "2026-12-14T10:00")).note)
        assertEquals("3일 전 기준", face(schedule(closesThursday, savedAt = "2026-12-13T23:00")).note)
        val many = (1..30).map {
            """{"kind":"job","id":$it,"title":"","dates":[{"kind":"closes","at":"2026-12-20"}]}"""
        }.toTypedArray()
        assertEquals("30건", face(schedule(*many)).note)
        assertEquals("30+", face(schedule(*many).copy(isCut = true)).note)
    }

    @Test fun withoutADateOfTheirOwnTheWeekShows() {
        val now = "2026-12-16T10:00"
        val none = face(schedule(), events = week(now), hidesNames = true)
        assertEquals(ScheduleFace.Lead.Events, none.lead)
        assertEquals("이번 주 간호 행사", none.header)
        // Not the one that began, whose sign-up closed, or that is next week.
        assertEquals(listOf(21L), none.rows.map { it.id })
        assertEquals("행사 21", none.rows.single().title)

        val friday = face(schedule(), "2026-12-18T10:00", week(now))
        assertEquals("다가오는 간호 행사", friday.header)
        assertEquals(listOf(21L, 23L), friday.rows.map { it.id })
        // On Sunday, to the next one.
        assertEquals(listOf(23L), face(schedule(), "2026-12-20T10:00", week(now)).rows.map { it.id })

        val onlyUndated = face(schedule(undated), events = week(now))
        assertEquals(ScheduleFace.Lead.Notice("마감일 없는 공고 1건", "아직 열려 있는지 확인하기"), onlyUndated.lead)
        assertEquals("이번 주 행사 · 12.18 금 16:30", onlyUndated.rows.single().text)

        // The last date passes while the app stays closed.
        assertEquals(
            ScheduleFace.Lead.Notice("지난 일정만 남았어요", "다가오는 행사에서 많이 본 것을 골라 봤어요"),
            face(schedule(closesThursday), "2026-12-18T10:00", week(now)).lead,
        )
        assertEquals(
            ScheduleFace.Lead.Notice("북마크한 일정이 여기에 보여요", "행사와 공고의 날짜를 세어 드려요"),
            face(schedule()).lead,
        )
    }

    // New postings.

    private val seoul = JobConditions(setOf("SEOUL"), setOf(Facility.HOSPITAL))

    private fun server(
        id: Long, company: String = "한빛병원", created: String = "2026-12-16T03:00", posted: String? = null,
        closes: String? = "20261231",
    ) = JSONObject().put("id", id).put("isActive", true).put("wantedTitle", "간호사 $id")
        .put("company", JSONObject().put("corpNm", company)).put("workRegion", "서울특별시 종로구 1")
        .put("createdAt", created).put("postedAt", posted).put("receiptCloseDt", closes ?: "채용시까지")

    private fun posting(
        id: Long, company: String = "한빛병원", created: String = "2026-12-16T03:00", posted: String? = null,
        closes: String? = "20261231", now: String = "2026-12-16T10:00",
    ): Posting? = Posting.fromServer(server(id, company, created, posted, closes), at(now))

    private fun result(latest: List<Posting?>, closing: List<Posting?>? = null) = PostingsResult(
        at("2026-12-16T09:00"), at("2026-12-13T09:00"), latest.filterNotNull(), closing?.filterNotNull(),
    )

    private fun face(
        result: PostingsResult, seen: List<JobsSeen> = emptyList(), hidesNames: Boolean = false,
    ) = PostingsFace.of(result, seoul, seen, hidesNames, at("2026-12-16T10:00"))

    @Test fun countsWhatCameAfterTheListWasSeen() {
        val postings = result(
            listOf(
                posting(1, closes = null),
                posting(2, "가온병원", created = "2026-12-15T18:01", closes = "20261220"),
                posting(3, created = "2026-12-14T09:00"),
                posting(4, created = "2026-12-13T08:00"),
                posting(5, closes = "20261215"),
            ),
        )
        val first = face(postings)
        assertEquals(PostingsFace.Lead.New("3"), first.lead)
        assertEquals("서울 병원·의원 새 공고", first.header)
        assertEquals("12.13부터", first.note)
        assertEquals("가온병원 외 2건", first.nearest)
        assertEquals(listOf("채용 시까지", "12.20까지", "12.31까지"), first.rows.map { it.until })
        assertEquals("한빛병원 · 서울 종로구", first.rows.first().place)

        val seen = JobsSeen(setOf("SEOUL", "BUSAN"), emptySet(), at("2026-12-15T09:00"))
        assertEquals(PostingsFace.Lead.New("2"), face(postings, listOf(seen)).lead)
        assertEquals("어제 본 뒤", face(postings, listOf(seen)).note)
        // A list of other places, or of other employers, showed none of these.
        val elsewhere = listOf(
            JobsSeen(setOf("BUSAN"), emptySet(), at("2026-12-16T09:00")),
            JobsSeen(emptySet(), setOf(Facility.CARE_HOSPITAL), at("2026-12-16T09:00")),
        )
        assertEquals(PostingsFace.Lead.New("3"), face(postings, elsewhere).lead)
    }

    /** What an older version kept does not say how an undated posting closes. */
    @Test fun keptPostingsWithoutAnOpenEndSayNothingOfIt() {
        val kept = posting(1, closes = null)!!.toJson()
        assertEquals("채용 시까지", kept.remove("openEnd"))
        assertEquals(listOf(""), face(result(listOf(Posting.of(kept)))).rows.map { it.until })
    }

    @Test fun withNothingNewTheNextToCloseShow() {
        val seen = listOf(JobsSeen(emptySet(), emptySet(), at("2026-12-16T09:30")))
        val closing = listOf(
            posting(2, created = "2026-12-01T03:00", closes = "20261217"),
            posting(3, created = "2026-12-01T03:00", closes = "20261219"),
        )
        val shown = face(result(listOf(posting(1)), closing), seen)
        assertEquals(PostingsFace.Lead.Closing, shown.lead)
        assertEquals("마감이 가까운 서울 병원·의원", shown.header)
        assertEquals("새 공고 없음", shown.note)
        assertEquals(listOf("17일", "D-3"), shown.rows.map { it.day })
        assertEquals(listOf("17일 목", "D-3"), shown.rows.map { it.largeDay })
        assertEquals(listOf("채용 마감", "채용 마감 · 12.19 토"), shown.rows.map { it.caption })
        assertEquals("dutyit://jobs?region=SEOUL&facility=HOSPITAL&sort=closing", shown.link)
        assertEquals(
            PostingsFace.Lead.Notice("이 조건에 열린 공고가 없어요", "위젯을 길게 눌러 지역을 바꿔 보세요"),
            face(result(emptyList())).lead,
        )
    }

    @Test fun hiddenNamesLeaveThePlaceAndKind() {
        val shown = face(result(listOf(posting(1))), hidesNames = true)
        assertEquals("서울 종로구 병원·의원", shown.rows.single().title)
        assertEquals("", shown.rows.single().place)
        assertEquals("서울 종로구 병원·의원", shown.nearest)
    }

    @Test fun pastThirtyIsThirtyPlus() {
        val many = (1L..31L).map { posting(it) }
        assertEquals(PostingsFace.Lead.New("30+"), face(result(many)).lead)
        assertEquals("한빛병원 등", face(result(many)).nearest)
        assertEquals(PostingsFace.Lead.New("30"), face(result(many.take(30))).lead)
        assertEquals("한빛병원 외 29건", face(result(many.take(30))).nearest)
    }

    @Test fun sinceWhen() {
        val now = at("2026-12-16T10:00")
        fun text(since: String, wasSeen: Boolean = true) = PostingsFace.sinceText(at(since), wasSeen, now)
        assertEquals("오늘 본 뒤", text("2026-12-16T00:00"))
        assertEquals("어제 본 뒤", text("2026-12-15T23:00"))
        assertEquals("일요일에 본 뒤", text("2026-12-13T20:00"))
        assertEquals("목요일에 본 뒤", text("2026-12-10T20:00"))
        assertEquals("12.9 이후", text("2026-12-09T20:00"))
        assertEquals("12.13부터", text("2026-12-13T09:00", wasSeen = false))
    }

    @Test fun loadsFourTimesOnWeekdaysAndOnceOnWeekends() {
        fun next(now: String) = wall(PostingSlots.next(at(now), 0))
        assertEquals("2026-12-16T07:10", next("2026-12-16T00:00"))
        assertEquals("2026-12-16T12:05", next("2026-12-16T07:10"))
        assertEquals("2026-12-16T15:05", next("2026-12-16T15:00"))
        assertEquals("2026-12-19T08:00", next("2026-12-18T19:00"))
        assertEquals("2026-12-20T08:00", next("2026-12-19T09:00"))
        assertEquals("2026-12-15T18:05", wall(PostingSlots.last(at("2026-12-16T06:00"), 0)))
        assertTrue(PostingSlots.next(at("2026-12-16T12:00"), PostingSlots.SPREAD - 1) < at("2026-12-16T12:26"))
    }

    // Loading.

    private val store by lazy { WidgetStore(folder.root) }
    private val asked = mutableListOf<String>()

    private fun save(name: String, json: JSONObject) = File(folder.root, "$name.json").writeText("$json")

    private fun page(vararg items: JSONObject, next: String? = null) = JSONObject()
        .put("content", JSONArray(items.toList()))
        .put("pageInfo", JSONObject().put("hasNext", next != null).put("nextCursor", next)).toString()

    private fun loader(answer: (String) -> String?) = WidgetLoader(store) { asked += it; answer(it) }

    @Test fun loadsEachConditionAtItsTimesAndOnlyOnce() {
        save("settings", JSONObject().put("server", "https://api.example.com/"))
        val now = at("2026-12-16T10:00")
        val loader = loader {
            page(server(1), server(2, "온요양병원"), server(3, created = "2026-12-01T03:00", posted = "2026-12-01"))
        }
        assertTrue(loader.needsPostings(seoul, now))
        assertTrue(loader.loadPostings(seoul, now))
        assertEquals(
            listOf(
                "https://api.example.com/v1/job-postings?bookmarked=false&size=100&field=CREATED_AT&workRegions=SEOUL",
            ),
            asked,
        )
        assertEquals(listOf(1L, 3L), store.postings(seoul)?.latest?.map { it.id })
        assertFalse(loader.needsPostings(seoul, now))
        assertFalse(loader.needsPostings(seoul, at("2026-12-16T12:04")))
        assertTrue(loader.needsPostings(seoul, at("2026-12-16T12:26")))
        assertTrue(loader.needsPostings(seoul.copy(regions = setOf("BUSAN")), now))

        // Once the list has been seen, what closes next is asked for, once.
        store.noteSeen(JobsSeen(emptySet(), emptySet(), now))
        assertTrue(loader.needsPostings(seoul, now))
        assertTrue(loader.loadPostings(seoul, now))
        assertEquals(2, asked.size)
        assertTrue("field=EXPIRES_AT" in asked.last())
        assertFalse(loader.needsPostings(seoul, now))
    }

    @Test fun keepsWhatItHasWhenTheServerDoesNotAnswer() {
        save("settings", JSONObject().put("server", "https://api.example.com"))
        val now = at("2026-12-16T10:00")
        assertTrue(loader { page(server(1)) }.loadPostings(seoul, now))
        val later = at("2026-12-16T13:00")
        val failing = loader { null }
        assertFalse(failing.loadPostings(seoul, later))
        assertEquals(now, store.postings(seoul)?.loadedAt)
        assertTrue(failing.needsPostings(seoul, later))
        // Nothing is new, and what closes next did not come: that is still to load.
        store.noteSeen(JobsSeen(emptySet(), emptySet(), later))
        assertFalse(loader { if ("EXPIRES_AT" in it) null else page(server(1)) }.loadPostings(seoul, later))
        assertEquals(now, store.postings(seoul)?.loadedAt)
        assertTrue(failing.needsPostings(seoul, later))
    }

    @Test fun incompleteAndMalformedPagesCannotReplaceTheLastGoodResponse() {
        save("settings", JSONObject().put("server", "https://api.example.com"))
        val now = at("2026-12-16T10:00")
        val later = at("2026-12-16T13:00")
        assertTrue(loader { page(server(1)) }.loadPostings(seoul, now))
        assertTrue(loader { page(JSONObject("""{"id":21,"startAt":"2026-12-18T16:30"}""")) }.loadEvents(now))
        val broken = listOf(
            """{"error":"bad request"}""", """{"content":[null]}""", page() + "invalid",
            page(server(3).put("id", 1.5)), page(server(3).put("wantedTitle", "a".repeat(1025))),
            page(*Array(101) { server(it + 1L) }),
        )
        for (response in broken) {
            val failing = loader { response }
            assertFalse(failing.loadPostings(seoul, later))
            assertFalse(failing.loadEvents(later))
        }
        val partial = loader { if ("cursor=" in it) null else page(server(2, posted = "2026-12-16"), next = "next") }
        assertFalse(partial.loadPostings(seoul, later))
        assertEquals(listOf(1L), store.postings(seoul)?.latest?.map { it.id })
        assertEquals(listOf(21L), store.events?.events?.map { it.id })
        assertTrue(loader { page() }.loadEvents(later))
        assertTrue(store.events!!.events.isEmpty())
        assertNull(ByteArray(MAX_WIDGET_BYTES + 1).inputStream().widgetText())
    }

    @Test fun readsOnToTheNextPageWhileItCanHoldNews() {
        save("settings", JSONObject().put("server", "https://api.example.com"))
        fun load(posted: String): List<String> {
            asked.clear()
            folder.root.resolve("postings.json").delete()
            loader { page(server(1, posted = posted), next = "a b") }.loadPostings(seoul, at("2026-12-16T10:00"))
            return asked.filter { "field=CREATED_AT" in it }
        }
        // New are those from 12.13 on, and none of these went up over a week before.
        assertEquals(2, load("2026-12-16").size)
        assertTrue(load("2026-12-06").last().endsWith("&cursor=a+b"))
        assertEquals(1, load("2026-12-05").size)
    }

    @Test fun eventsLoadOnceADayForThoseWithNoDates() {
        save("settings", JSONObject().put("server", "https://api.example.com"))
        val evening = at("2026-12-16T22:00")
        val loader = loader { page(JSONObject("""{"id":21,"title":"행사","startAt":"2026-12-18T16:30:00"}""")) }
        assertFalse(loader.needsEvents(evening))  // The app has left nothing yet.
        save("schedule", JSONObject("""{"savedAt":"2026-12-16T10:00","items":[$closesThursday]}"""))
        assertFalse(loader.needsEvents(evening))
        save("schedule", JSONObject("""{"savedAt":"2026-12-16T10:00","items":[]}"""))
        assertTrue(loader.needsEvents(evening))
        assertTrue(loader.loadEvents(evening))
        assertTrue("eventDateFrom=2026-12-16&eventDateTo=2027-01-02" in asked.single())
        assertEquals(listOf(21L), store.events?.events?.map { it.id })
        assertFalse(loader.needsEvents(evening))
        assertFalse(loader.needsEvents(at("2026-12-17T05:59")))
        assertTrue(loader.needsEvents(at("2026-12-17T06:20")))
        assertTrue(loader.needsEvents(at("2026-12-18T00:00")))
    }

    // Files.

    @Test fun keepsOneSightPerConditions() {
        fun note(regions: Set<String>, at: String) =
            store.noteSeen(JobsSeen(regions, setOf(Facility.HOSPITAL), at(at)))
        note(setOf("SEOUL"), "2026-12-15")
        note(setOf("SEOUL"), "2026-12-16")
        note(setOf("SEOUL"), "2026-12-14")  // A list that loaded earlier but reports later.
        assertEquals(listOf(at("2026-12-16")), store.seen.map { it.at })
        note(setOf("BUSAN"), "2026-12-13")
        assertEquals(listOf(setOf("SEOUL"), setOf("BUSAN")), store.seen.map { it.regions })
    }

    @Test fun unreadableOrNewerChoicesAreNotOverwrittenOnRefreshOrSave() {
        val file = folder.root.resolve("widgets.json")
        for (original in listOf("{", """{"chosen":[]}""", """{"version":2,"chosen":{"4":{"regions":"BUSAN"}}}""")) {
            file.writeText(original)
            assertEquals(0L, store.offset)
            assertFalse(store.choose(3, seoul))
            assertFalse(store.forget(intArrayOf(4)))
            assertEquals(original, file.readText())
        }
    }

    @Test fun defaultsAndFailedSavesKeepThePreviousChoice() {
        val other = seoul.copy(regions = setOf("BUSAN"))
        assertTrue(store.choose(3, seoul))
        assertFalse(store.choose(3, other, onlyIfMissing = true))
        assertTrue(folder.root.resolve("widgets.json.new").mkdir())
        assertFalse(store.choose(3, other))
        assertEquals(seoul, store.chosen(3))
    }

    @Test fun eachWidgetKeepsWhatWasChosenForIt() {
        assertNull(store.chosen(3))
        store.choose(3, JobConditions(setOf("BUSAN", "ULSAN"), emptySet()))
        store.choose(4, JobConditions(emptySet(), setOf(Facility.CARE_HOSPITAL, Facility.HOSPITAL)))
        assertEquals(JobConditions(setOf("BUSAN", "ULSAN"), setOf(Facility.HOSPITAL)), store.chosen(3))
        assertNull(store.chosen(4)?.facilityLabel)
        val offset = store.offset
        store.forget(intArrayOf(3))
        assertNull(store.chosen(3))
        assertNotNull(store.chosen(4))
        assertEquals(offset, store.offset)
        assertTrue(offset in 0 until PostingSlots.SPREAD)
    }

    @Test fun onlyAnExplicitChoiceShowsNames() {
        assertTrue(WidgetSettings.of(JSONObject())!!.hidesNames)
        assertTrue(WidgetSettings.of(JSONObject().put("hidesNames", "false"))!!.hidesNames)
        assertTrue(WidgetSettings.of(JSONObject().put("hidesNames", 0))!!.hidesNames)
        assertNull(WidgetSettings.of(JSONObject().put("version", 2).put("hidesNames", false)))
        assertFalse(WidgetSettings.of(JSONObject().put("version", 1).put("hidesNames", false))!!.hidesNames)
    }

    @Test fun rejectsStaleOrUnsupportedSchedules() {
        val items = JSONArray().put(JSONObject(undated))
        val schedule = JSONObject().put("savedAt", "2026-12-16T10:00").put("version", 1).put("items", items)
        assertNull(Schedule.of(schedule))
        assertNull(Schedule.of(schedule.put("isSignedIn", false)))
        assertNotNull(Schedule.of(schedule.put("isSignedIn", true)))
        assertNull(Schedule.of(schedule.put("version", 2)))
        repeat(30) { items.put(JSONObject(undated)) }
        assertNull(Schedule.of(schedule.put("version", 1)))
    }

    @Test fun settings() {
        val settings = WidgetSettings.of(
            JSONObject("""{"server":"https://api.example.com/","hidesNames":true,"jobRegions":"SEOUL,GYEONGGI"}"""),
        )!!
        assertEquals("https://api.example.com", settings.server)
        assertTrue(settings.hidesNames)
        assertEquals(setOf("SEOUL", "GYEONGGI"), settings.jobRegions)
        assertNull(WidgetSettings.of(JSONObject("""{"server":"file:///etc"}"""))?.server)
        // Not told, it is left as it is.
        assertNull(settings.pinsDuty)
        assertEquals(false, WidgetSettings.of(JSONObject("""{"pinsDuty":false}"""))?.pinsDuty)
        assertEquals(true, WidgetSettings.of(JSONObject("""{"pinsDuty":true}"""))?.pinsDuty)
    }

    /** A renamed provider takes the widget off every home screen that has it. */
    @Test fun providersKeepTheirNames() {
        assertEquals("com.dutyit.app.widgets.DuitScheduleWidget", DuitScheduleWidget::class.java.name)
        assertEquals("com.dutyit.app.widgets.DuitNewJobsWidget", DuitNewJobsWidget::class.java.name)
    }
}
