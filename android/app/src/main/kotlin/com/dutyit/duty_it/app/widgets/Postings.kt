package com.dutyit.app.widgets

import org.json.JSONObject

/** Which postings a widget follows. */
internal data class JobConditions(
    /** Empty for the whole country. */
    val regions: Set<String>,
    val facilities: Set<Facility>,
) {
    /** No kind of employer counts as hospitals. */
    val followed: Set<Facility> get() = facilities.ifEmpty { setOf(Facility.HOSPITAL) }

    val key: String get() = "${Regions.join(regions)}|${Facility.join(followed)}"

    /** The one kind of employer it follows, if it is one. */
    val facilityLabel: String? get() = followed.singleOrNull()?.label
    val regionLabel: String get() = Regions.label(regions)

    fun link(closing: Boolean): String =
        "dutyit://jobs?region=${Regions.join(regions)}&facility=${Facility.join(followed)}" +
            "&sort=${if (closing) "closing" else "latest"}"
}

/** A posting as the widgets keep it. */
internal data class Posting(
    val id: Long,
    val title: String,
    val organization: String,
    val place: String,
    val facility: Facility,
    /** Null for a posting that names no last day. */
    val deadline: Long?,
    /** What it says instead, as "채용 시까지". Older versions did not keep it. */
    val openEnd: String?,
    val postedAt: Long?,
    val createdAt: Long?,
) {
    /**
     * A source's older postings all arrive on the day it is first collected; only what went up
     * within a week of arriving is news.
     */
    fun isNew(since: Long): Boolean {
        if (createdAt == null || createdAt <= since) return false
        return postedAt == null || SeoulTime.daysUntil(createdAt, postedAt) <= NEWS_DAYS
    }

    fun isOpen(now: Long): Boolean = deadline == null || now < ScheduleDate.passes(deadline)

    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("organization", organization).put("place", place)
        .put("facility", facility.code).put("deadline", deadline).put("openEnd", openEnd)
        .put("postedAt", postedAt).put("createdAt", createdAt)

    companion object {
        const val NEWS_DAYS = 7

        fun of(json: JSONObject): Posting? {
            return Posting(
                id = json.number("id") ?: return null,
                title = json.text("title").orEmpty(),
                organization = json.text("organization").orEmpty(),
                place = json.text("place").orEmpty(),
                facility = Facility.parse(json.text("facility")).firstOrNull() ?: return null,
                deadline = json.number("deadline"),
                openEnd = json.text("openEnd"),
                postedAt = json.number("postedAt"),
                createdAt = json.number("createdAt"),
            )
        }

        /** A posting as the server sends it; null if it is closed already. */
        fun fromServer(json: JSONObject, now: Long): Posting? {
            val id = json.number("id")?.takeIf { it > 0 } ?: return null
            if (json.flag("isActive") == false) return null
            val company = json.child("company")
            val name = json.text("companyName") ?: json.text("corpNm") ?: company?.text("corpNm").orEmpty()
            val title = WidgetText.decodeEntities(json.text("title") ?: json.text("wantedTitle") ?: "?")
            val deadline = deadline(json)
            if (deadline != null && SeoulTime.daysUntil(deadline, now) < 0) return null
            return Posting(
                id = id,
                title = WidgetText.cleanTitle(title, name),
                organization = WidgetText.organization(name),
                place = WidgetText.place(location(json)),
                facility = Facility.of(name, title, company?.text("indTpCdNm").orEmpty()),
                deadline = deadline,
                openEnd = if (deadline == null) openEnd(json) else null,
                postedAt = json.time("postedAt"),
                createdAt = json.time("createdAt"),
            )
        }

        /** The last day it takes applications, if it names one: the app's `closeLabel`. */
        private fun deadline(json: JSONObject): Long? {
            val expiry = json.time("expiresAt")
            val text = inline(json.text("receiptCloseDt"))
                ?: return expiry.takeIf { json.text("closeType") !in setOf("ON_HIRE", "ONGOING") }
            if ("상시" in text || "채용시" in text) return null
            val day = SeoulTime.compactDate(text) ?: return null
            // The server's date may have the time the source's lacks.
            return if (expiry != null && SeoulTime.daysUntil(expiry, day) == 0) expiry else day
        }

        /** What a posting without a last day says instead: the app's `closeLabel`. */
        private fun openEnd(json: JSONObject): String {
            val text = inline(json.text("receiptCloseDt"))
                ?: return when (json.text("closeType")) {
                    "ON_HIRE" -> "채용 시까지"
                    "ONGOING" -> "상시 채용"
                    else -> "마감일 미등록"
                }
            return when {
                "상시" in text -> "상시 채용"
                "채용시" in text -> "채용 시까지"
                else -> text
            }
        }

        /** The app's `locationText`: the address, else the region and district. */
        private fun location(json: JSONObject): String {
            inline(json.text("location"))?.let { return it }
            val region = json.text("workRegion")
            val code = region?.uppercase()
            if (region != null && code !in Regions.names && code != "ETC" && code != "UNKNOWN") {
                inline(region)?.let { return it }
            }
            val name = if (code == "ETC") "기타" else Regions.names[code]
            return listOfNotNull(name, inline(json.text("workDistrict"))).joinToString(" ")
        }

        private val filler = Regex("[\\s\\u00A0,()/-]")

        /** One line, and nothing for 없음 or 해당없음. */
        private fun inline(text: String?): String? {
            val line = WidgetText.line(text ?: return null)
            return line.takeUnless { it.replace(filler, "") in setOf("", "없음", "해당없음") }
        }
    }
}

/**
 * When someone last saw the job list, and under what conditions; no region or kind of employer
 * stands for all of them.
 */
internal data class JobsSeen(val regions: Set<String>, val facilities: Set<Facility>, val at: Long) {
    /** Whether the list showed every posting [conditions] ask for. */
    fun covers(conditions: JobConditions): Boolean =
        (regions.isEmpty() || (conditions.regions.isNotEmpty() && regions.containsAll(conditions.regions))) &&
            (facilities.isEmpty() || facilities.containsAll(conditions.followed))

    fun toJson(): JSONObject = JSONObject()
        .put("regions", Regions.join(regions)).put("facilities", Facility.join(facilities)).put("at", at)

    companion object {
        fun of(json: JSONObject): JobsSeen? {
            return JobsSeen(
                Regions.parse(json.text("regions")), Facility.parse(json.text("facilities")),
                json.number("at") ?: return null,
            )
        }
    }
}

/** What one set of conditions last found. */
internal data class PostingsResult(
    val loadedAt: Long,
    /** What counts as new before the list is first seen: from three days before the widget came up. */
    val baseline: Long,
    /** Newest first, as the job list has them. */
    val latest: List<Posting>,
    /** By deadline, nearest first; null until they are asked for. */
    val closing: List<Posting>?,
) {
    /**
     * Since when postings are new to someone with [seen], and whether that is when they last saw
     * the list.
     */
    fun since(seen: List<JobsSeen>, conditions: JobConditions): Pair<Long, Boolean> {
        val last = seen.filter { it.covers(conditions) }.maxOfOrNull { it.at }
        return if (last != null && last > baseline) last to true else baseline to false
    }

    fun new(since: Long, now: Long): List<Posting> = latest.filter { it.isOpen(now) && it.isNew(since) }

    /** When each of them closes. */
    val changes: List<Long>
        get() = (latest + closing.orEmpty()).mapNotNull { it.deadline }.map(ScheduleDate::passes)

    fun toJson(): JSONObject = JSONObject().put("loadedAt", loadedAt).put("baseline", baseline)
        .put("latest", latest.toJson(Posting::toJson)).put("closing", closing?.toJson(Posting::toJson))

    companion object {
        const val BASELINE_DAYS = 3

        fun of(json: JSONObject?): PostingsResult? {
            return PostingsResult(
                loadedAt = json?.number("loadedAt") ?: return null,
                baseline = json.number("baseline") ?: return null,
                latest = json.children("latest").mapNotNull(Posting::of),
                closing = if (json.has("closing")) json.children("closing").mapNotNull(Posting::of) else null,
            )
        }
    }
}

/**
 * When the new-postings widget asks the server: in the morning, and on weekdays soon after the
 * server has collected postings at noon, three and six, each phone a little apart from the next.
 */
internal object PostingSlots {
    const val SPREAD = 20 * SeoulTime.MINUTE

    private fun on(day: Long, offset: Long): List<Long> {
        val start = SeoulTime.midnight(day)
        val minutes = when (SeoulTime.weekday(day)) {
            0, 6 -> listOf(8 * 60)
            else -> listOf(7 * 60 + 10, 12 * 60 + 5, 15 * 60 + 5, 18 * 60 + 5)
        }
        return minutes.map { start + it * SeoulTime.MINUTE + offset % SPREAD }
    }

    fun next(now: Long, offset: Long): Long =
        (0..1).flatMap { on(SeoulTime.midnight(now, it), offset) }.first { it > now }

    fun last(now: Long, offset: Long): Long =
        (-1..0).flatMap { on(SeoulTime.midnight(now, it), offset) }.last { it <= now }
}

/** What the new-postings widget shows at one moment. The iOS widget makes the same choices. */
internal data class PostingsFace(
    val lead: Lead,
    /** "수도권 병원·의원 새 공고". */
    val header: String,
    /** The same where there is less room, without the region. */
    val shortHeader: String,
    val region: String,
    /** "일요일에 본 뒤", or how old it is. */
    val note: String = "",
    val rows: List<Row> = emptyList(),
    /** The new posting that closes first, and how many more there are. */
    val nearest: String = "",
    val link: String,
) {
    sealed interface Lead {
        /** New postings, and how many; "30+" past thirty. */
        data class New(val count: String) : Lead

        /** No new one, so those that close next. */
        data object Closing : Lead

        data class Notice(val title: String, val text: String) : Lead
    }

    data class Row(
        val id: Long,
        val title: String,
        /** Whose it is, for the small size. */
        val name: String,
        /** Whose, and where. */
        val place: String,
        /** "12.31까지", or "채용 시까지" for one without a last day. */
        val until: String,
        val deadline: Long?,
        val daysLeft: Int?,
    ) {
        /** "D-5", and "17일" for today and tomorrow, as in [ScheduleFace.Row.day]. */
        val day: String
            get() = if (deadline == null || daysLeft == null) "" else ScheduleFace.shortDay(deadline, daysLeft)
        val largeDay: String
            get() = when {
                deadline == null || daysLeft == null -> "열림"
                daysLeft <= 1 -> "$day ${SeoulTime.weekdayName(deadline)}"
                else -> day
            }
        val caption: String
            get() = when {
                deadline == null || daysLeft == null -> until
                daysLeft <= 1 -> "채용 마감"
                else -> "채용 마감 · ${SeoulTime.dayAndWeekday(deadline)}"
            }
        val isSoon: Boolean get() = daysLeft != null && daysLeft <= 3
        val link: String get() = "dutyit://jobs/$id"
    }

    companion object {
        const val MAX_COUNT = 30

        fun of(
            result: PostingsResult, conditions: JobConditions, seen: List<JobsSeen>,
            hidesNames: Boolean, now: Long,
        ): PostingsFace {
            val (since, wasSeen) = result.since(seen, conditions)
            val region = conditions.regionLabel
            val age = -SeoulTime.daysUntil(result.loadedAt, now)
            val kind = conditions.facilityLabel?.let { "$it " }.orEmpty()
            fun rows(postings: List<Posting>) = postings.map { row(it, hidesNames, now) }

            val new = result.new(since, now)
            if (new.isNotEmpty()) {
                val rows = rows(new)
                return PostingsFace(
                    Lead.New(if (new.size > MAX_COUNT) "$MAX_COUNT+" else "${new.size}"),
                    header = "$region ${kind}새 공고", shortHeader = "${kind}새 공고", region = region,
                    note = if (age >= 2) "${age}일 전 기준" else sinceText(since, wasSeen, now),
                    rows = rows,
                    nearest = summary(rows.minBy { it.daysLeft ?: Int.MAX_VALUE }.name, new.size),
                    link = conditions.link(closing = false),
                )
            }

            val closing = result.closing.orEmpty().filter { it.deadline != null && it.isOpen(now) }
            if (closing.isNotEmpty()) {
                return PostingsFace(
                    Lead.Closing,
                    header = "마감이 가까운 $region ${kind.ifEmpty { "공고" }}".trim(),
                    shortHeader = "마감이 가까운 공고", region = region,
                    note = if (age >= 2) "${age}일 전 기준" else "새 공고 없음",
                    rows = rows(closing), link = conditions.link(closing = true),
                )
            }
            val latest = result.latest.filter { it.isOpen(now) }
            if (latest.isEmpty()) {
                return notice(conditions, "이 조건에 열린 공고가 없어요", "위젯을 길게 눌러 지역을 바꿔 보세요")
            }
            return PostingsFace(
                Lead.Closing, header = "$region ${kind}공고", shortHeader = "${kind}공고",
                region = region, note = "새 공고 없음", rows = rows(latest),
                link = conditions.link(closing = false),
            )
        }

        /** Nothing has come from the app yet. */
        val unopened = notice(null, "앱을 한 번 열면 새 공고가 보여요", "지역과 기관 유형에 맞춰 세어 드려요")

        fun loading(conditions: JobConditions) =
            notice(conditions, "새 공고를 불러오고 있어요", "인터넷에 연결되면 바로 보여요")

        private fun notice(conditions: JobConditions?, title: String, text: String): PostingsFace {
            val kind = conditions?.facilityLabel?.let { "$it " }.orEmpty()
            return PostingsFace(
                Lead.Notice(title, text),
                header = listOfNotNull(conditions?.regionLabel, "${kind}새 공고").joinToString(" "),
                shortHeader = "${kind}새 공고", region = conditions?.regionLabel.orEmpty(),
                link = conditions?.link(closing = false) ?: ScheduleFace.HOME_LINK,
            )
        }

        private fun summary(name: String, count: Int): String = when {
            count == 1 -> name
            // Past the most it counts, how many more there are is not known.
            count > MAX_COUNT -> "$name 등"
            else -> "$name 외 ${count - 1}건"
        }

        /** "일요일에 본 뒤": since when they are new. */
        fun sinceText(since: Long, wasSeen: Boolean, now: Long): String {
            if (!wasSeen) return "${SeoulTime.shortDay(since)}부터"
            val days = -SeoulTime.daysUntil(since, now)
            return when {
                days <= 0 -> "오늘 본 뒤"
                days == 1 -> "어제 본 뒤"
                days <= 6 -> "${SeoulTime.weekdayName(since)}요일에 본 뒤"
                else -> "${SeoulTime.shortDay(since)} 이후"
            }
        }

        private fun row(posting: Posting, hidesName: Boolean, now: Long): Row {
            val plain = listOf(posting.place, posting.facility.label)
                .filter(String::isNotEmpty).joinToString(" ")
            return Row(
                id = posting.id,
                title = if (hidesName) plain else posting.title,
                name = if (hidesName) plain else posting.organization.ifEmpty { posting.title },
                place = if (hidesName) "" else listOf(posting.organization, posting.place)
                    .filter(String::isNotEmpty).joinToString(" · "),
                until = posting.deadline?.let { "${SeoulTime.shortDay(it)}까지" } ?: posting.openEnd.orEmpty(),
                deadline = posting.deadline,
                daysLeft = posting.deadline?.let { SeoulTime.daysUntil(it, now) },
            )
        }
    }
}
