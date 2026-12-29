package com.dutyit.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DataPushTest {
    private val travel = mapOf(
        "google.message_id" to "0:1",
        "google.sent_time" to null,
        "from" to "123",
        "collapse_key" to "com.dutyit.app",
    )

    @Test
    fun showsWhatComesAsDataAlone() {
        val push = DataPush.read(
            travel + mapOf(
                "title" to "서류 발표",
                "body" to "오늘 서류 결과가 나와요",
                "type" to "job_document_result",
                "jobPostingId" to "12",
                "alarmId" to "7",
            ),
        )!!
        assertEquals("서류 발표", push.title)
        assertEquals("오늘 서류 결과가 나와요", push.body)
        assertEquals(
            mapOf("type" to "job_document_result", "jobPostingId" to "12", "alarmId" to "7"),
            push.data,
        )
        assertEquals("alarm-7", push.tag)
    }

    @Test
    fun leavesTheRestAlone() {
        // The system shows this one.
        assertNull(DataPush.read(travel + mapOf("gcm.n.e" to "1", "title" to "행사")))
        // These only wake the app.
        assertNull(DataPush.read(travel + ("type" to "sync")))
        assertNull(DataPush.read(travel + mapOf("title" to " ", "body" to "")))
    }

    @Test
    fun addsTheNumberToWhatIsAboutAnApplication() {
        fun push(link: String?) = DataPush.read(
            travel + mapOf("title" to "서류 발표 날", "body" to "오늘 결과가 나와요", "link" to link),
        )!!
        assertEquals("77", push("/job-applications/77").application)
        for (other in listOf(null, "/friends/77", "/job-applications/", "/job-applications/77/x")) {
            assertNull(push(other).application)
        }
        val push = push("/job-applications/77")
        assertEquals("오늘 결과가 나와요 · 수험번호 2027-0381", push.withExamNumber("2027-0381").body)
        assertEquals(push, push.withExamNumber(null))
    }

    @Test
    fun readsTheNumberAsTheAppKeepsIt() {
        val box = DutyBox(
            """{"owner":"A","dutyDays/2026-12-01":{"v":{}},
            "local/examNumber/77":{"n":"2027-0381","o":"A"},
            "local/examNumber/78":{"n":"9","o":"B"},
            "local/examNumber/79":{"n":"5","o":null}}""",
        )
        assertEquals("2027-0381", box.examNumber("77"))
        // Written down by whoever was signed in before.
        assertNull(box.examNumber("78"))
        assertEquals("5", box.examNumber("79"))
        assertNull(box.examNumber("80"))
    }

    @Test
    fun knowsWhetherThisPhoneRings() {
        assertEquals(true, DutyBox("""{"local/alarms":{"isOn":true,"isSettled":true}}""").ringsHere)
        assertEquals(false, DutyBox("""{"local/alarms":{"isOn":false}}""").ringsHere)
        assertEquals(false, DutyBox("{}").ringsHere)
    }

    @Test
    fun knowsWhomToCall() {
        fun push(type: String) = DataPush.read(
            travel + mapOf(
                "title" to "김가나님이 아직 답이 없어요", "type" to type, "requestId" to "7",
                "ringsAt" to "1798402800000", "link" to "/wake/requests", "alarmId" to "3",
            ),
        )!!
        assertEquals("7", push("wake_no_answer").request)
        assertNull(push("wake_help_request").request)

        fun box(owner: String?) = DutyBox(
            """{"owner":"B","local/wakePeople":{"owner":$owner,"requests":[]},
            "local/wakeContact/7":{"n":"가나","p":"010-0000-0000","t":"01000000000","o":"A"}}""",
        )
        assertEquals("01000000000", box("\"A\"").phoneNumber("7"))
        assertNull(box("\"A\"").phoneNumber("8"))
        // Somebody else is signed in now, or nobody.
        assertNull(box("\"B\"").phoneNumber("7"))
        assertNull(box("null").phoneNumber("7"))
    }
}
