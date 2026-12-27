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
}
