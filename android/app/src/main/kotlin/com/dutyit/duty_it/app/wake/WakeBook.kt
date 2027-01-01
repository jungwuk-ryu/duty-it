package com.dutyit.app.wake

import com.dutyit.app.widgets.child
import com.dutyit.app.widgets.children
import com.dutyit.app.widgets.flag
import com.dutyit.app.widgets.number
import com.dutyit.app.widgets.objects
import com.dutyit.app.widgets.parseJson
import com.dutyit.app.widgets.text
import com.dutyit.app.widgets.toJson
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

// The iPhone keeps the same book in `DuitWakeBook.swift`: what changes here changes there. Only what
// was missed, and the look at the phone before they go to sleep, are for Android alone.

/**
 * An alarm as the app hands it in: all it takes to ring and to say what for, with neither the app
 * nor its roster at hand.
 */
internal data class WakeAlarm(
    /** The same for one alarm wherever its time moves to. */
    val key: String,
    /** When it rings: the alarm itself, then its backups. */
    val rings: List<Long>,
    val title: String,
    val text: String,
    /** What to do before it is quiet, as the button says that leads there. Null where a tap will do. */
    val task: String? = null,
    /** For how long the first ring only buzzes. */
    val softMillis: Long = 0,
    /** What the page over the lock screen shows, which only the app reads. */
    val page: String? = null,
    /** When to look whether the phone is going to be heard: before they go to sleep. */
    val checksAt: Long? = null,
) {
    /** One that moved is another one. */
    fun isSameAs(other: WakeAlarm): Boolean = key == other.key && rings.first() == other.rings.first()

    fun toJson(): JSONObject = JSONObject()
        .put("key", key)
        .put("rings", rings.toJson { it })
        .put("title", title)
        .put("text", text)
        .put("task", task)
        .put("softMillis", softMillis)
        .put("page", page)
        .put("checksAt", checksAt)

    companion object {
        fun read(json: JSONObject): WakeAlarm? {
            val rings = json.optJSONArray("rings") ?: return null
            return WakeAlarm(
                key = json.text("key") ?: return null,
                rings = (0 until rings.length()).map { rings.optLong(it) }.filter { it > 0 }.sorted()
                    .ifEmpty { return null },
                title = json.text("title") ?: return null,
                text = json.text("text").orEmpty(),
                task = json.text("task"),
                softMillis = json.number("softMillis") ?: 0,
                page = json.text("page"),
                checksAt = json.number("checksAt"),
            )
        }

        fun readAll(text: String?): List<WakeAlarm> = try {
            text?.let(::JSONArray).objects().mapNotNull(::read)
        } catch (_: JSONException) {
            emptyList()
        }
    }
}

/** One of the times an alarm rings. */
internal data class WakeRing(val alarm: WakeAlarm, val index: Int) {
    val at: Long get() = alarm.rings[index]
    val next: Long? get() = alarm.rings.getOrNull(index + 1)

    /** `5분만 더`, or null after the last one, when nobody would wake them any more. */
    val snooze: String? get() = next?.let { "${(it - at) / 60_000}분만 더" }

    /** Quiet for a moment before it rings again, and for good some time after the last one. */
    val soundsUntil: Long get() = next?.minus(BREAK) ?: (at + LAST)

    /** Too late to be of any use, such as after the clock of the phone was put forward. */
    fun isStale(now: Long): Boolean = now >= at + LAST

    private companion object {
        const val BREAK = 15_000L
        const val LAST = 10 * 60_000L
    }
}

/** What became of an alarm that rang. */
internal data class WakeRecord(
    val key: String,
    val title: String,
    /** When it was to ring. */
    val at: Long,
    val rangAt: Long? = null,
    val offAt: Long? = null,
    /** Whether the account knows that they are up. */
    val isSent: Boolean = false,
) {
    /** `2026-12-28:WAKE`, unlike one tried out and the question after a mission. */
    val isOfRoster: Boolean get() = key.count { it == ':' } == 1

    fun toJson(): JSONObject = JSONObject()
        .put("key", key)
        .put("title", title)
        .put("at", at)
        .put("rangAt", rangAt)
        .put("offAt", offAt)
        .put("isSent", isSent)

    companion object {
        fun read(json: JSONObject): WakeRecord? {
            return WakeRecord(
                key = json.text("key") ?: return null,
                title = json.text("title").orEmpty(),
                at = json.number("at") ?: return null,
                rangAt = json.number("rangAt"),
                offAt = json.number("offAt"),
                isSent = json.flag("isSent") == true,
            )
        }
    }
}

/** The alarms the phone looks after, and what became of those that rang. */
internal data class WakeBook(
    val alarms: List<WakeAlarm> = emptyList(),
    /**
     * Those that are of no roster, such as one tried out and the question after a mission, and one
     * of the roster that rings once more, in place of that.
     */
    val extras: List<WakeAlarm> = emptyList(),
    val records: List<WakeRecord> = emptyList(),
    /** Whether the account waits to hear that they are up. */
    val reports: Boolean = false,
    /** When the app gave the [alarms] in. */
    val handedAt: Long = 0,
    /** How many evenings in a row they were told what may keep the phone from being heard. */
    val told: Map<WakeWorry, Int> = emptyMap(),
) {
    private val all: List<WakeAlarm>
        get() = extras + alarms.filter { alarm -> extras.none { it.key == alarm.key } }

    fun find(key: String?): WakeAlarm? = all.firstOrNull { it.key == key }

    /** By its time too: one that moved after it was answered is there to ring again. */
    fun isAnswered(alarm: WakeAlarm): Boolean =
        records.any { it.isOf(alarm) && it.offAt != null }

    /** All that is still to ring after [now], in order. */
    fun ringsAfter(now: Long): List<WakeRing> = all
        .filterNot(::isAnswered)
        .flatMap { alarm -> alarm.rings.indices.map { WakeRing(alarm, it) } }
        .filter { it.at > now }
        .sortedBy(WakeRing::at)

    /**
     * Of each alarm nobody answered the last time it was to ring by [now], as long as that is of
     * any use. It may not have got through yet, or the phone may have been off just then.
     */
    fun ringsDue(now: Long): List<WakeRing> = all.filterNot(::isAnswered).mapNotNull { alarm ->
        alarm.rings.indices.map { WakeRing(alarm, it) }.lastOrNull { it.at <= now }?.takeUnless { it.isStale(now) }
    }

    /** When to look at the phone next. */
    fun checkAfter(now: Long): Long? =
        alarms.filterNot(::isAnswered).mapNotNull(WakeAlarm::checksAt).filter { it > now }.minOrNull()

    /** The one to look at the phone for at [now]: the next to ring, if its time to do so has come. */
    fun checkedAt(now: Long): WakeAlarm? = alarms
        .filter { it.rings.first() > now && !isAnswered(it) }
        .minByOrNull { it.rings.first() }
        ?.takeIf { it.checksAt != null && it.checksAt <= now }

    /**
     * Of [worries] those to tell them of tonight. Who left one as it is for three evenings knows
     * about it, and hears of it again only once it has been gone.
     */
    fun toTell(worries: List<WakeWorry>): List<WakeWorry> =
        worries.filter { (told[it] ?: 0) < MOST_TIMES }

    fun told(worries: List<WakeWorry>): WakeBook = copy(
        told = worries.filter(WakeWorry::lasts)
            .associateWith { minOf((told[it] ?: 0) + 1, MOST_TIMES) },
    )

    /**
     * Nothing but an answer keeps one that is ringing from its backups. What was to ring since the
     * last list and did not is kept as well, for who wonders why: a phone that was off, or an app
     * that was stopped by force. An iPhone does not tell its apps of every ring.
     */
    fun handIn(next: List<WakeAlarm>, reports: Boolean, now: Long): WakeBook {
        val missed = alarms.filter { alarm ->
            alarm.rings.first() > handedAt && alarm.rings.last() + MOMENT < now &&
                records.none { it.isOf(alarm) }
        }
        val gone = alarms.filter { old -> next.none(old::isSameAs) }
        return keep(records + missed.map { WakeRecord(it.key, it.title, it.rings.first()) }).copy(
            alarms = next,
            extras = extras.filter { extra -> gone.none(extra::isSameAs) },
            reports = reports,
            handedAt = now,
        )
    }

    fun add(extra: WakeAlarm, now: Long): WakeBook = copy(
        extras = extras.filter { it.key != extra.key && it.rings.last() > now } + extra,
        // The same one may be tried out again and again.
        records = records.filterNot { it.key == extra.key },
    )

    /**
     * Has [alarm] ring at [now] as well, for the reason its text then gives: [words]. It is the same
     * one still, and one answer is enough for all of it.
     */
    fun again(alarm: WakeAlarm, words: String, now: Long): WakeBook {
        // A backup right behind it would only cut it short.
        val rings = alarm.rings.filter { it <= now || it > now + 2 * MOMENT } + now
        val extra = alarm.copy(rings = rings.sorted(), text = words, softMillis = 0, checksAt = null)
        return copy(extras = extras.filter { it.key != alarm.key && it.rings.last() > now } + extra)
    }

    fun rang(alarm: WakeAlarm, now: Long): WakeBook =
        if (records.any { it.isOf(alarm) }) this
        else keep(records + WakeRecord(alarm.key, alarm.title, alarm.rings.first(), rangAt = now))

    /** The first answer counts. One given on another device [isKnown] to the account already. */
    fun off(alarm: WakeAlarm, now: Long, isKnown: Boolean = false): WakeBook {
        if (isAnswered(alarm)) return this
        val record = records.firstOrNull { it.isOf(alarm) }
            ?: WakeRecord(alarm.key, alarm.title, alarm.rings.first())
        return keep(records.filterNot { it.isOf(alarm) } + record.copy(offAt = now, isSent = isKnown))
    }

    /** Whether the account is still to hear of an answer that is worth something to it. */
    fun owesAnswer(now: Long): Boolean = reports && records.any {
        it.isOfRoster && !it.isSent && it.offAt != null && it.offAt > now - A_DAY
    }

    /** One tried out that nobody heard, which is as if it had never rung. */
    fun forget(key: String): WakeBook = copy(
        extras = extras.filterNot { it.key == key },
        records = records.filterNot { it.key == key },
    )

    fun sent(key: String, at: Long): WakeBook = copy(
        records = records.map { if (it.key == key && it.at == at) it.copy(isSent = true) else it },
    )

    private fun keep(records: List<WakeRecord>) =
        copy(records = records.sortedBy(WakeRecord::at).takeLast(MOST_RECORDS))

    private fun WakeRecord.isOf(alarm: WakeAlarm) = key == alarm.key && at == alarm.rings.first()

    override fun toString(): String = JSONObject()
        .put("alarms", alarms.toJson(WakeAlarm::toJson))
        .put("extras", extras.toJson(WakeAlarm::toJson))
        .put("records", records.toJson(WakeRecord::toJson))
        .put("reports", reports)
        .put("handedAt", handedAt)
        .put("told", JSONObject(told.mapKeys { it.key.name }))
        .toString()

    companion object {
        private const val MOST_RECORDS = 60
        private const val MOST_TIMES = 3

        /** The system may be a little late with it. */
        private const val MOMENT = 60_000L
        private const val A_DAY = 24 * 60 * 60_000L

        fun read(text: String?): WakeBook {
            val json = parseJson(text) ?: return WakeBook()
            return WakeBook(
                alarms = json.children("alarms").mapNotNull(WakeAlarm::read),
                extras = json.children("extras").mapNotNull(WakeAlarm::read),
                records = json.children("records").mapNotNull(WakeRecord::read),
                reports = json.flag("reports") == true,
                handedAt = json.number("handedAt") ?: 0,
                told = json.child("told")?.let { told ->
                    WakeWorry.entries.mapNotNull { worry ->
                        told.number(worry.name)?.let { worry to it.toInt() }
                    }.toMap()
                }.orEmpty(),
            )
        }
    }
}
