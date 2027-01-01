package com.dutyit.app.widgets

import org.json.JSONObject

/** One date of a bookmark: the Dart `WidgetDate`. */
internal data class ScheduleDate(
    val kind: Kind,
    val at: Long,
    /** When an event that runs from [at] is over. */
    val until: Long? = null,
) {
    enum class Kind(val code: String) { OPENS("opens"), CLOSES("closes"), STARTS("starts") }

    /** When this date is behind us. */
    val passesAt: Long get() = passes(at)

    /** When an event is over: at the end of its day if it names no end. */
    val endsAt: Long
        get() = if (until != null && until >= at) passes(until) else SeoulTime.midnight(at, 1)

    companion object {
        /** Midnight, or the minute before it, stands for the whole day. */
        fun passes(at: Long): Long = if (SeoulTime.isWholeDay(at)) SeoulTime.midnight(at, 1) else at

        fun of(json: JSONObject): ScheduleDate? {
            val code = json.text("kind")
            return ScheduleDate(
                kind = Kind.entries.find { it.code == code } ?: return null,
                at = json.time("at") ?: return null,
                until = json.time("until"),
            )
        }
    }
}

/** The date of a bookmark to show now: the Dart `WidgetNextDate`. */
internal data class NextDate(
    val date: ScheduleDate,
    val daysLeft: Int,
    /** The event has started and is not over. */
    val isOngoing: Boolean,
) {
    /** The time the widget names: when an event under way ends, else the date. */
    private val named: Long
        get() = when {
            !isOngoing -> date.at
            date.until != null && date.until >= date.at -> date.until
            else -> SeoulTime.midnight(date.at)
        }

    /** "12.18 금". */
    val dayText: String get() = SeoulTime.dayAndWeekday(named)

    /** "18:00", or nothing for a date that stands for the whole day. */
    val timeText: String get() = if (SeoulTime.isWholeDay(named)) "" else SeoulTime.clock(named)
}

/** A bookmark as the app leaves it: the Dart `WidgetScheduleItem`. */
internal data class ScheduleItem(
    val isEvent: Boolean,
    val id: Long,
    val title: String,
    /** Empty for a posting open until it hires. */
    val dates: List<ScheduleDate>,
) {
    /** The next of its dates, else the event under way; null once all passed. */
    fun next(now: Long): NextDate? {
        dates.filter { now < it.passesAt }.minByOrNull { it.passesAt }?.let {
            return NextDate(it, SeoulTime.daysUntil(it.at, now), isOngoing = false)
        }
        return dates.find { it.kind == ScheduleDate.Kind.STARTS && now < it.endsAt }?.let {
            NextDate(it, SeoulTime.daysUntil(it.at, now), isOngoing = true)
        }
    }

    companion object {
        fun of(json: JSONObject): ScheduleItem? {
            val kind = json.text("kind")
            if (kind != "event" && kind != "job") return null
            return ScheduleItem(
                isEvent = kind == "event",
                id = json.number("id")?.takeIf { it > 0 } ?: return null,
                title = json.text("title").orEmpty(),
                dates = json.children("dates").mapNotNull(ScheduleDate::of),
            )
        }
    }
}

/** A bookmark and the date to show for it. */
internal data class DatedItem(val item: ScheduleItem, val next: NextDate)

/** The bookmarks the app left for the schedule widget. */
internal data class Schedule(
    val savedAt: Long,
    val isSignedIn: Boolean,
    val hasPast: Boolean,
    /** More bookmarks than [MAX_ITEMS] were left out. */
    val isCut: Boolean,
    val items: List<ScheduleItem>,
) {
    /** Those with a date at [now]: dates to come, then events under way. */
    fun dated(now: Long): List<DatedItem> {
        val (ongoing, upcoming) = items
            .mapNotNull { item -> item.next(now)?.let { DatedItem(item, it) } }
            .partition { it.next.isOngoing }
        return upcoming.sortedWith(compareBy({ it.next.date.passesAt }, { it.item.id })) +
            ongoing.sortedWith(compareBy({ it.next.date.endsAt }, { it.item.id }))
    }

    /** Postings open until they hire. */
    val undated: List<ScheduleItem> get() = items.filter { it.dates.isEmpty() }

    /** When each date passes, and what the widget shows changes. */
    val changes: List<Long>
        get() = items.flatMap { it.dates }.flatMap {
            if (it.kind == ScheduleDate.Kind.STARTS) listOf(it.passesAt, it.endsAt)
            else listOf(it.passesAt)
        }

    companion object {
        const val MAX_ITEMS = 30

        fun of(json: JSONObject?): Schedule? {
            if (json == null || !json.supportedWidgetFormat()) return null
            val items = json.optJSONArray("items") ?: return null
            if (items.length() > MAX_ITEMS) return null
            // A signed-out file must never render old bookmarks.
            if (items.length() > 0 && (json.has("version") || json.has("isSignedIn")) &&
                json.opt("isSignedIn") != true
            ) return null
            return Schedule(
                savedAt = json.time("savedAt") ?: return null,
                isSignedIn = json.flag("isSignedIn") ?: false,
                hasPast = json.flag("hasPast") ?: false,
                isCut = json.flag("isCut") ?: false,
                items = items.objects().mapNotNull(ScheduleItem::of),
            )
        }
    }
}

/** An event people look at a lot, for someone with no date of their own. */
internal data class WeekEvent(
    val id: Long,
    val title: String,
    val startAt: Long,
    val recruitmentEndAt: Long?,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("startAt", startAt)
        .put("recruitmentEndAt", recruitmentEndAt)

    companion object {
        /** An event as the server sends it. */
        fun fromServer(json: JSONObject): WeekEvent? {
            val host = json.child("host")?.text("name")?.takeIf { it != "?" }.orEmpty()
            return WeekEvent(
                id = json.number("id")?.takeIf { it > 0 } ?: return null,
                title = WidgetText.eventTitle(json.text("title") ?: "?", host),
                startAt = json.time("startAt") ?: return null,
                recruitmentEndAt = json.time("recruitmentEndAt"),
            )
        }

        fun of(json: JSONObject): WeekEvent? {
            return WeekEvent(
                id = json.number("id") ?: return null,
                title = json.text("title").orEmpty(),
                startAt = json.number("startAt") ?: return null,
                recruitmentEndAt = json.number("recruitmentEndAt"),
            )
        }
    }
}

internal data class WeekEvents(
    val loadedAt: Long,
    /** Most viewed first. */
    val events: List<WeekEvent>,
) {
    /** Those still to start that people can still sign up for. */
    fun upcoming(now: Long): List<DatedItem> {
        val end = SeoulTime.midnight(lastDay(now).first, 1)
        return events.mapNotNull { event ->
            if (event.recruitmentEndAt != null && now >= ScheduleDate.passes(event.recruitmentEndAt)) {
                return@mapNotNull null
            }
            val date = ScheduleDate(ScheduleDate.Kind.STARTS, event.startAt)
            val item = ScheduleItem(isEvent = true, event.id, event.title, listOf(date))
            item.next(now)?.takeIf { !it.isOngoing && event.startAt < end }?.let { DatedItem(item, it) }
        }
    }

    fun isFresh(now: Long): Boolean = loadedAt <= now && SeoulTime.daysUntil(loadedAt, now) == 0

    /** When each of them can no longer be shown. */
    val changes: List<Long>
        get() = events.flatMap { listOfNotNull(it.startAt, it.recruitmentEndAt) }
            .map(ScheduleDate::passes)

    fun toJson(): JSONObject =
        JSONObject().put("loadedAt", loadedAt).put("events", events.toJson(WeekEvent::toJson))

    companion object {
        /**
         * From today to this Sunday; from Friday on that leaves too few, so to the Sunday after.
         * Also says whether it is this week.
         */
        private fun lastDay(now: Long): Pair<Long, Boolean> {
            val toSunday = (7 - SeoulTime.weekday(now)) % 7
            val isThisWeek = toSunday > 2
            return SeoulTime.midnight(now, if (isThisWeek) toSunday else toSunday + 7) to isThisWeek
        }

        fun heading(now: Long): String = if (lastDay(now).second) "이번 주 간호 행사" else "다가오는 간호 행사"

        fun of(json: JSONObject?): WeekEvents? {
            return WeekEvents(
                loadedAt = json?.number("loadedAt") ?: return null,
                events = json.children("events").mapNotNull(WeekEvent::of),
            )
        }
    }
}

/** What the schedule widget shows at one moment. The iOS widget makes the same choices. */
internal data class ScheduleFace(
    val lead: Lead,
    val header: String,
    /** Beside the header: how many, or how old. */
    val note: String = "",
    val rows: List<Row> = emptyList(),
    /** Postings with no deadline, which have no row of their own. */
    val undated: Int = 0,
    /** What heads the small size when it has room for an event alone. */
    val eventHeader: String = header,
    /** Opens the app where the header says. */
    val link: String,
) {
    sealed interface Lead {
        /** Bookmarks with dates. */
        data object Bookmarks : Lead

        /** This week's events, for someone with no bookmark. */
        data object Events : Lead

        /** A sentence, then this week's events if there are any. */
        data class Notice(val title: String, val text: String) : Lead
    }

    data class Row(
        val id: Long,
        val isEvent: Boolean,
        val title: String,
        val daysLeft: Int,
        val isOngoing: Boolean,
        /**
         * "D-5" or "진행 중". Android may draw this hours after midnight, so the last two days go
         * by their date, "17일", which is never wrong.
         */
        val day: String,
        /** The same where there is room: "17일 목". */
        val largeDay: String,
        /** "채용 마감", with "12.17 목" unless [largeDay] says it. */
        val shortText: String,
        /** "채용 마감 · 12.17 목 18:00". */
        val text: String,
        val isDeadline: Boolean,
    ) {
        /** Near enough to stand out. */
        val isSoon: Boolean get() = !isOngoing && daysLeft <= 3
        val isDueToday: Boolean get() = isDeadline && !isOngoing && daysLeft <= 0
        val link: String get() = "dutyit://${if (isEvent) "events" else "jobs"}/$id"
    }

    companion object {
        const val BOOKMARKS_LINK = "dutyit://calendar?bookmarks=1"
        const val EVERYTHING_LINK = "dutyit://calendar?bookmarks=0"
        const val UNDATED_LINK = "dutyit://bookmarks"
        const val HOME_LINK = "dutyit://home"

        /** Nothing has come from the app yet. */
        val unopened = ScheduleFace(
            Lead.Notice("앱을 한 번 열면 일정이 보여요", "북마크한 행사와 공고의 날짜를 세어 드려요"),
            header = "내 일정", link = HOME_LINK,
        )

        fun of(schedule: Schedule, events: WeekEvents?, hidesNames: Boolean, now: Long): ScheduleFace {
            val dated = schedule.dated(now)
            val undated = schedule.undated.size
            if (dated.isNotEmpty()) {
                val total = dated.size + undated
                val count = if (schedule.isCut && total >= Schedule.MAX_ITEMS) "$total+" else "${total}건"
                val age = -SeoulTime.daysUntil(schedule.savedAt, now)
                return ScheduleFace(
                    Lead.Bookmarks, header = "내 일정",
                    note = if (age >= 3) "${age}일 전 기준" else count,
                    rows = dated.map { row(it, hidesName = hidesNames) },
                    undated = undated, link = BOOKMARKS_LINK,
                )
            }

            val week = events?.upcoming(now).orEmpty()
            val heading = WeekEvents.heading(now)
            val shortHeading = heading.replace(" 간호", "")
            fun eventRows(kind: String? = null) = week.map { row(it, kind) }
            if (undated > 0) {
                return ScheduleFace(
                    Lead.Notice("마감일 없는 공고 ${undated}건", "아직 열려 있는지 확인하기"),
                    header = "내 일정", note = "${undated}건", rows = eventRows(shortHeading),
                    undated = undated, link = UNDATED_LINK,
                )
            }
            if (schedule.hasPast || schedule.items.isNotEmpty()) {
                return ScheduleFace(
                    Lead.Notice(
                        "지난 일정만 남았어요",
                        if (week.isEmpty()) "새 행사와 공고를 북마크해 보세요"
                        else "${shortHeading}에서 많이 본 것을 골라 봤어요",
                    ),
                    header = "내 일정", eventHeader = heading, rows = eventRows(shortHeading),
                    link = EVERYTHING_LINK,
                )
            }
            if (week.isEmpty()) {
                return ScheduleFace(
                    Lead.Notice(
                        "북마크한 일정이 여기에 보여요",
                        if (schedule.isSignedIn) "행사와 공고의 날짜를 세어 드려요"
                        else "로그인하고 행사와 공고를 북마크해 보세요",
                    ),
                    header = "내 일정", link = HOME_LINK,
                )
            }
            return ScheduleFace(
                Lead.Events, header = heading, note = "많이 본 순", rows = eventRows(),
                link = EVERYTHING_LINK,
            )
        }

        private fun row(dated: DatedItem, kind: String? = null, hidesName: Boolean = false): Row {
            val (item, next) = dated
            val isDeadline = next.date.kind == ScheduleDate.Kind.CLOSES
            val (fullKind, hiddenTitle) = when (next.date.kind) {
                ScheduleDate.Kind.OPENS -> "모집 시작" to "이름을 가린 모집"
                ScheduleDate.Kind.CLOSES ->
                    (if (item.isEvent) "모집 마감" else "채용 마감") to "이름을 가린 마감"
                ScheduleDate.Kind.STARTS -> "행사" to "이름을 가린 행사"
            }
            val label = if (hidesName && isDeadline) "마감" else fullKind
            val until = if (next.isOngoing) "까지" else ""
            val time = if (next.isOngoing) "" else next.timeText
            val namesDay = !next.isOngoing && next.daysLeft <= 1
            val at = next.date.at
            return Row(
                id = item.id, isEvent = item.isEvent,
                title = if (hidesName) hiddenTitle else item.title,
                daysLeft = next.daysLeft, isOngoing = next.isOngoing,
                day = if (next.isOngoing) "진행 중" else shortDay(at, next.daysLeft),
                largeDay = when {
                    next.isOngoing -> "진행 중"
                    namesDay -> "${SeoulTime.dayOfMonth(at)}일 ${SeoulTime.weekdayName(at)}"
                    else -> "D-${next.daysLeft}"
                },
                shortText =
                    if (namesDay) "$label $time".trim() else "$label · ${next.dayText}$until",
                text = "${kind ?: label} · ${next.dayText}$until $time".trim(),
                isDeadline = isDeadline,
            )
        }

        /** "D-5", and "17일" for today and tomorrow. */
        fun shortDay(at: Long, daysLeft: Int): String =
            if (daysLeft <= 1) "${SeoulTime.dayOfMonth(at)}일" else "D-$daysLeft"
    }
}
