package com.dutyit.app.wake

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WakeBookTest {
    private val minute = 60_000L
    private val first = 1_798_400_400_000L

    private fun alarm(key: String = "2026-12-28:WAKE", at: Long = first, vararg backups: Int = intArrayOf(5, 12)) =
        WakeAlarm(key, listOf(at) + backups.map { at + it * minute }, "데이 기상", "06:20 출발 · 07:00 시작")

    private fun WakeBook.times(now: Long) = ringsAfter(now).map { (it.at - first) / minute }

    @Test
    fun ringsForTheAlarmAndItsBackupsUntilItIsAnswered() {
        val book = WakeBook(alarms = listOf(alarm()))
        assertEquals(listOf(0L, 5L, 12L), book.times(first - 1))
        // At the very minute it is ringing already.
        assertEquals(listOf(5L, 12L), book.times(first))
        val rang = book.rang(alarm(), first)
        assertEquals(listOf(5L, 12L), rang.times(first))
        val off = rang.off(alarm(), first + minute)
        assertTrue(off.times(first).isEmpty())
        assertEquals(first, off.records.single().rangAt)
        assertEquals(first + minute, off.records.single().offAt)
    }

    @Test
    fun ringsAgainWhereItsTimeMoved() {
        val off = WakeBook(alarms = listOf(alarm())).off(alarm(), first)
        val same = off.handIn(listOf(alarm()), reports = false, now = first)
        assertTrue(same.times(first - 1).isEmpty())
        val moved = off.handIn(listOf(alarm(at = first + 60 * minute)), reports = false, now = first)
        assertEquals(listOf(60L, 65L, 72L), moved.times(first))
    }

    @Test
    fun goesByTheNewestListButKeepsWhatIsOfNoRoster() {
        val question = alarm("2026-12-28:WAKE:ASK", first + 6 * minute)
        val book = WakeBook(alarms = listOf(alarm(), alarm("2026-12-29:WAKE", first + 24 * 60 * minute)))
            .add(question, first)
            .handIn(emptyList(), reports = true, now = first)
        assertEquals(listOf(6L, 11L, 18L), book.times(first))
        assertTrue(book.reports)
        assertEquals(question, book.find("2026-12-28:WAKE:ASK"))
        // It is gone once it has rung for good.
        val later = book.add(alarm("TEST", first + 90 * minute), first + 80 * minute)
        assertEquals(listOf("TEST"), later.extras.map(WakeAlarm::key))
    }

    @Test
    fun canBeTriedOutMoreThanOnce() {
        val test = alarm("TEST")
        val once = WakeBook().add(test, first - minute).rang(test, first).off(test, first)
        assertTrue(once.times(first - minute).isEmpty())
        assertEquals(listOf(0L, 5L, 12L), once.add(test, first - minute).times(first - minute))
    }

    @Test
    fun isNotHeardJustBecauseItRang() {
        val test = alarm("TEST")
        val book = WakeBook(alarms = listOf(alarm())).rang(alarm(), first)
        val rang = book.add(test, first - minute).rang(test, first)
        assertEquals(book, rang.forget("TEST"))
        assertEquals(listOf(5L, 12L), rang.forget("TEST").times(first))
    }

    @Test
    fun countsTheFirstAnswerAndTellsItOnce() {
        val book = WakeBook(alarms = listOf(alarm()))
            .rang(alarm(), first).rang(alarm(), first + 5 * minute)
            .off(alarm(), first + 6 * minute)
            .off(alarm(), first + 7 * minute)
        val record = book.records.single()
        assertEquals(first, record.rangAt)
        assertEquals(first + 6 * minute, record.offAt)
        assertFalse(record.isSent)
        assertTrue(book.sent(record.key, record.at).records.single().isSent)
        assertFalse(book.sent(record.key, record.at + 1).records.single().isSent)
    }

    @Test
    fun knowsWhatNeverRang() {
        val day = 24 * 60 * minute
        val next = alarm("2026-12-29:WAKE", first + day)
        val handed = WakeBook().handIn(listOf(alarm(), next), reports = false, now = first - 60 * minute)
        // While it may still ring there is nothing to say.
        val early = handed.handIn(listOf(alarm(), next), reports = false, now = first + 12 * minute)
        assertTrue(early.records.isEmpty())
        // A phone that was off that morning.
        val late = handed.handIn(listOf(alarm(), next), reports = false, now = first + 60 * minute)
        assertEquals(WakeRecord("2026-12-28:WAKE", "데이 기상", first), late.records.single())
        // It is told once, and not at all of one that rang.
        assertEquals(late.records, late.handIn(listOf(next), reports = false, now = first + 90 * minute).records)
        val rang = handed.rang(alarm(), first).handIn(listOf(next), reports = false, now = first + 60 * minute)
        assertEquals(first, rang.records.single().rangAt)
        // Who turns alarms on at noon has not missed the one of the morning.
        val noon = WakeBook().handIn(listOf(alarm(), next), reports = false, now = first + 400 * minute)
        assertTrue(noon.handIn(listOf(next), reports = false, now = first + 500 * minute).records.isEmpty())
    }

    @Test
    fun pausesBeforeTheNextRingAndEndsAfterTheLast() {
        val rings = List(3) { WakeRing(alarm(), it) }
        assertEquals(first + 5 * minute - 15_000, rings[0].soundsUntil)
        assertEquals(first + 12 * minute, rings[1].next)
        assertNull(rings[2].next)
        assertEquals(listOf("5분만 더", "7분만 더", null), rings.map(WakeRing::snooze))
        assertEquals(first + 22 * minute, rings[2].soundsUntil)
        assertFalse(rings[0].isStale(first + 9 * minute))
        assertTrue(rings[0].isStale(first + 10 * minute))
    }

    @Test
    fun isReadAgainAsItWasKept() {
        val soft = alarm().copy(task = "근무 고르기", softMillis = 180_000, page = "{\"kind\":\"WAKE\"}")
        val book = WakeBook(alarms = listOf(soft), reports = true, handedAt = first - 1)
            .add(alarm("TEST", first + minute), first)
            .rang(soft, first)
            .off(soft, first + 1)
            .rang(alarm("TEST", first + minute), first + minute)
        assertEquals(book, WakeBook.read(book.toString()))
        assertEquals(WakeBook(), WakeBook.read(null))
        assertEquals(WakeBook(), WakeBook.read("{\"alarms\":[{\"key\":\"a\"}, 3]}"))
        assertEquals(WakeBook(), WakeBook.read("nonsense"))
        assertEquals(listOf(soft), WakeAlarm.readAll("[${soft.toJson()}, {}]"))
        assertEquals(emptyList<WakeAlarm>(), WakeAlarm.readAll("{"))
    }

    @Test
    fun keepsNoEndlessRecord() {
        var book = WakeBook()
        for (day in 0 until 80) book = book.rang(alarm("$day", first + day * 24 * 60 * minute), first)
        assertEquals(60, book.records.size)
        assertEquals("79", book.records.last().key)
    }
}
