package com.dutyit.app.wake

import com.dutyit.app.DataPush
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
    fun knowsWhatMayStillBeOnItsWay() {
        fun WakeBook.due(now: Long) = ringsDue(now).map { (it.at - first) / minute }
        val book = WakeBook(alarms = listOf(alarm(), alarm("2026-12-29:WAKE", first + 24 * 60 * minute)))
        assertTrue(book.due(first - 1).isEmpty())
        assertEquals(listOf(0L), book.due(first))
        // Only the last one: a phone that was off does not ring for each of them.
        assertEquals(listOf(5L), book.due(first + 7 * minute))
        assertEquals(listOf(12L), book.rang(alarm(), first).due(first + 21 * minute))
        // By then they are up, or late.
        assertTrue(book.due(first + 22 * minute).isEmpty())
        assertTrue(book.off(alarm(), first + minute).due(first + 2 * minute).isEmpty())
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
        val soft = alarm().copy(
            task = "근무 고르기", softMillis = 180_000, page = "{\"kind\":\"WAKE\"}", checksAt = first - 500 * minute,
        )
        val book = WakeBook(alarms = listOf(soft), reports = true, handedAt = first - 1)
            .told(listOf(WakeWorry.EMPTY, WakeWorry.FAINT))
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
    fun looksAtThePhoneBeforeTheNextAlarmOnly() {
        val day = 24 * 60 * minute
        val today = alarm().copy(checksAt = first - 500 * minute)
        val tomorrow = alarm("2026-12-29:WAKE", first + day).copy(checksAt = first + day - 500 * minute)
        val book = WakeBook(alarms = listOf(tomorrow, today))
        val evening = first - 500 * minute
        assertEquals(evening, book.checkAfter(evening - 1))
        assertEquals(evening + day, book.checkAfter(evening))
        assertNull(book.checkedAt(evening - 1))
        assertEquals(today, book.checkedAt(evening))
        assertEquals(today, book.checkedAt(evening + 60 * minute))
        // It has rung, and only its backups are left.
        assertNull(book.checkedAt(first))
        assertNull(book.off(today, first).checkedAt(first + minute))
        // Up and about already, or not to be woken after all.
        assertEquals(evening + day, book.off(today, evening - 1).checkAfter(evening - 1))
        assertNull(WakeBook(alarms = listOf(alarm())).checkAfter(0))
        // One tried out in between is no reason to look, nor to look away.
        assertEquals(today, book.add(alarm("TEST", evening + minute), evening).checkedAt(evening))
    }

    @Test
    fun saysWhatMayKeepItFromBeingHeard() {
        fun worries(change: WakeState.() -> WakeState) = WakeState().change().worries
        assertEquals(emptyList<WakeWorry>(), worries { this })
        assertEquals(listOf(WakeWorry.MUTE), worries { copy(volume = 0) })
        assertEquals(listOf(WakeWorry.FAINT), worries { copy(volume = 2) })
        assertEquals(emptyList<WakeWorry>(), worries { copy(volume = 3) })
        assertEquals(emptyList<WakeWorry>(), worries { copy(volume = 5, maxVolume = 15) })
        assertEquals(listOf(WakeWorry.EMPTY), worries { copy(battery = 19) })
        assertEquals(emptyList<WakeWorry>(), worries { copy(battery = 20) })
        assertEquals(emptyList<WakeWorry>(), worries { copy(battery = 3, isCharging = true) })
        assertEquals(
            listOf(WakeWorry.EMPTY, WakeWorry.BLOCKED, WakeWorry.MUTE, WakeWorry.LATE),
            worries { copy(battery = 3, blocksAlarms = true, volume = 0, isExact = false) },
        )
        // These two do not keep it from ringing.
        assertEquals(emptyList<WakeWorry>(), worries { copy(isLeftAlone = false, isOverLock = false) })
        assertEquals("배터리가 3%예요. 자기 전에 충전기에 꽂아 주세요", WakeState(battery = 3).words(WakeWorry.EMPTY))
    }

    @Test
    fun saysThreeTimesWhatStaysAsItIs() {
        val worries = listOf(WakeWorry.EMPTY, WakeWorry.FAINT)
        var book = WakeBook()
        repeat(3) {
            assertEquals(worries, book.toTell(worries))
            book = book.told(worries)
        }
        assertEquals(listOf(WakeWorry.EMPTY), book.toTell(worries))
        book = book.told(worries)
        assertEquals(listOf(WakeWorry.EMPTY, WakeWorry.MUTE), book.toTell(listOf(WakeWorry.EMPTY, WakeWorry.MUTE)))
        // One evening without it, and it is news again.
        assertEquals(worries, book.told(emptyList()).toTell(worries))
    }

    @Test
    fun owesTheAccountAnAnswerUntilItKnows() {
        val day = 24 * 60 * minute
        val rang = WakeBook(alarms = listOf(alarm()), reports = true).rang(alarm(), first)
        assertFalse(rang.owesAnswer(first))
        val up = rang.off(alarm(), first + minute)
        assertTrue(up.owesAnswer(first + minute))
        assertFalse(up.copy(reports = false).owesAnswer(first + minute))
        assertFalse(up.sent("2026-12-28:WAKE", first).owesAnswer(first + minute))
        // Nobody waits for it any more.
        assertFalse(up.owesAnswer(first + minute + day))
        // It was the account that said so.
        val known = rang.off(alarm(), first + minute, isKnown = true)
        assertFalse(known.owesAnswer(first + minute))
        assertTrue(known.ringsAfter(first).isEmpty())
        // Not of any duty.
        for (key in listOf("TEST", "2026-12-28:WAKE:ASK")) {
            val other = WakeBook(reports = true).add(alarm(key), first - minute).off(alarm(key), first)
            assertFalse(key, other.owesAnswer(first))
        }
    }

    @Test
    fun ringsOnceMoreForWhoIsAsked() {
        val now = first + 7 * minute
        val rang = WakeBook(alarms = listOf(alarm().copy(softMillis = 9, checksAt = 5)), reports = true)
            .rang(alarm(), first)
        val again = rang.again(rang.alarms.single(), "김가나님이 깨우고 있어요", now)
        val alarm = again.find("2026-12-28:WAKE")!!
        assertEquals("김가나님이 깨우고 있어요", alarm.text)
        assertEquals("데이 기상", alarm.title)
        assertEquals(listOf(0L, 5L, 7L, 12L), alarm.rings.map { (it - first) / minute })
        assertEquals(0, alarm.softMillis)
        assertNull(alarm.checksAt)
        // The last backup rings once, not twice.
        assertEquals(listOf(12L), again.times(now))
        // One answer is enough for all of it.
        val up = again.off(alarm, now + minute)
        assertTrue(up.times(now).isEmpty())
        assertTrue(up.isAnswered(alarm()))
        assertEquals(first, up.records.single().at)
        // A backup in a minute would cut it short.
        assertEquals(listOf(0L, 5L, 11L), rang.again(alarm(), "", first + 11 * minute).find(alarm.key)!!.rings.map { (it - first) / minute })
        // Twice in a row it is still one.
        assertEquals(1, again.again(alarm, "이다라님이 깨우고 있어요", now + 3 * minute).extras.size)
    }

    @Test
    fun ringsNoMoreOnceTheRosterHasLostIt() {
        val rang = WakeBook(alarms = listOf(alarm()), reports = true).rang(alarm(), first)
        val again = rang.again(alarm(), "", first + minute)
        assertEquals(1, again.handIn(listOf(alarm()), true, first + 2 * minute).extras.size)
        val moved = again.handIn(listOf(alarm(at = first + 60 * minute)), true, first + 2 * minute)
        assertEquals(listOf(60L, 65L, 72L), moved.times(first + 2 * minute))
        assertTrue(again.handIn(emptyList(), true, first + 2 * minute).times(first).isEmpty())
        // A tablet has none of its own, and goes on until it is answered.
        val tablet = WakeBook().again(alarm().copy(rings = listOf(first)), "", first + 10 * minute)
        val opened = tablet.handIn(emptyList(), true, first + 11 * minute)
        assertEquals(listOf(0L, 10L), opened.find("2026-12-28:WAKE")!!.rings.map { (it - first) / minute })
    }

    @Test
    fun readsWhoAsksForIt() {
        val data = mapOf("dutyDate" to "2026-12-28", "kind" to "WAKE", "ringsAt" to "$first")
        fun push(type: String, change: Map<String, String> = emptyMap()) =
            DataPush("김가나님이 깨우고 있어요", "일어났으면 알려 주세요", data + ("type" to type) + change)
        val nudge = WakeNudge.of(push("wake_nudge"))!!
        assertEquals(WakeNudge("2026-12-28", "WAKE", first, "김가나님이 깨우고 있어요", false), nudge)
        assertEquals("2026-12-28:WAKE", nudge.key)
        val ring = WakeNudge.of(push("wake_ring"))!!
        assertTrue(ring.isForTablet)
        assertEquals("일어났으면 알려 주세요", ring.words)
        assertNull(WakeNudge.of(push("WAKE_NO_ANSWER")))
        assertNull(WakeNudge.of(push("wake_nudge", mapOf("ringsAt" to "soon"))))
    }

    @Test
    fun keepsNoEndlessRecord() {
        var book = WakeBook()
        for (day in 0 until 80) book = book.rang(alarm("$day", first + day * 24 * 60 * minute), first)
        assertEquals(60, book.records.size)
        assertEquals("79", book.records.last().key)
    }
}
