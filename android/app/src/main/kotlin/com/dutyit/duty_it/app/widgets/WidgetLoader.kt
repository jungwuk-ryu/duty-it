package com.dutyit.app.widgets

import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/**
 * Loads what the app cannot have left for its widgets: this week's events and the new postings.
 * Both are the same for everyone, so no request says who is asking.
 */
internal class WidgetLoader(
    private val store: WidgetStore,
    private val get: (url: String) -> String? = ::fetch,
) {
    private fun page(path: String, query: List<Pair<String, String>>): JSONObject? {
        val server = store.settings?.server ?: return null
        val text = query.joinToString("&") { (name, value) -> "$name=${URLEncoder.encode(value, "UTF-8")}" }
        val page = parseJson(get("$server$path?$text")) ?: return null
        // An HTTP 200 error object or an incompatible record is not an empty list.
        val items = page.optJSONArray("content") ?: return null
        if (items.length() > PAGE_SIZE) return null
        for (index in 0 until items.length()) {
            val item = items.optJSONObject(index) ?: return null
            if ((item.number("id") ?: 0L) <= 0L) return null
            if (labels.any { (item.text(it)?.length ?: 0) > MAX_LABEL } ||
                (item.child("company")?.text("corpNm")?.length ?: 0) > MAX_LABEL ||
                (item.child("host")?.text("name")?.length ?: 0) > MAX_LABEL
            ) return null
        }
        val info = page.child("pageInfo")
        if (info?.flag("hasNext") == true && info.text("nextCursor") == null) return null
        return page
    }

    // This week's events.

    /**
     * Whether this week's events are to be loaded: once a day, in the morning, for someone with
     * no date of their own.
     */
    fun needsEvents(now: Long): Boolean {
        val schedule = store.schedule ?: return false
        if (schedule.dated(now).isNotEmpty()) return false
        val kept = store.events ?: return true
        return !kept.isFresh(now) &&
            (now >= eventsAt(now) || SeoulTime.daysUntil(kept.loadedAt, now) !in -1..0)
    }

    /** When today's are loaded. */
    fun eventsAt(now: Long): Long = SeoulTime.midnight(now) + 6 * SeoulTime.HOUR + store.offset

    fun loadEvents(now: Long): Boolean {
        val page = page(
            "/v2/events",
            listOf(
                "bookmarked" to "false", "size" to "$PAGE_SIZE", "field" to "VIEW_COUNT",
                "statusGroup" to "ACTIVE", "eventDateFrom" to SeoulTime.isoDate(now),
                "eventDateTo" to SeoulTime.isoDate(SeoulTime.midnight(now, EVENT_DAYS)),
            ),
        ) ?: return false
        val events = page.children("content").mapNotNull(WeekEvent::fromServer).filter { now < it.startAt }
        return store.saveEvents(WeekEvents(now, events))
    }

    // New postings.

    private fun isFresh(result: PostingsResult, now: Long) =
        result.loadedAt <= now && result.loadedAt >= PostingSlots.last(now, store.offset)

    private fun hasNew(result: PostingsResult, conditions: JobConditions, now: Long) =
        result.new(result.since(store.seen, conditions).first, now).isNotEmpty()

    /**
     * Whether the last of the day's times to load has passed since [conditions] were, or nothing
     * is new any longer and what closes next is not known.
     */
    fun needsPostings(conditions: JobConditions, now: Long): Boolean {
        val kept = store.postings(conditions) ?: return true
        return !isFresh(kept, now) || (kept.closing == null && !hasNew(kept, conditions, now))
    }

    fun loadPostings(conditions: JobConditions, now: Long): Boolean {
        val kept = store.postings(conditions)
        var result = kept ?: PostingsResult(
            now, SeoulTime.midnight(now, -PostingsResult.BASELINE_DAYS), emptyList(), null,
        )
        if (kept == null || !isFresh(kept, now)) {
            val since = result.since(store.seen, conditions).first
            val latest = latest(conditions, since, now) ?: return false
            result = result.copy(loadedAt = now, latest = latest, closing = null)
        }
        // With nothing new, the widget shows what closes next instead.
        if (!hasNew(result, conditions, now)) {
            val page = page(POSTINGS, query(conditions, "EXPIRES_AT")) ?: return false
            val closing = read(page, conditions, now)
                .filter { it.deadline != null }.sortedWith(compareBy({ it.deadline }, { it.id }))
            result = result.copy(closing = closing.take(MAX_KEPT))
        }
        return store.savePostings(conditions, result)
    }

    private fun latest(conditions: JobConditions, since: Long, now: Long): List<Posting>? {
        val postings = mutableListOf<Posting>()
        var cursor: String? = null
        for (index in 0 until MAX_PAGES) {
            val query = query(conditions, "CREATED_AT") + listOfNotNull(cursor?.let { "cursor" to it })
            val page = page(POSTINGS, query) ?: return null
            postings += read(page, conditions, now)
            // The list goes by the day a posting went up. One that went up more than a week
            // before [since] cannot be new.
            val oldest = page.children("content").lastOrNull()?.time("postedAt") ?: break
            val info = page.child("pageInfo")
            cursor = info?.text("nextCursor")
            if (info?.flag("hasNext") != true || cursor == null ||
                oldest < SeoulTime.midnight(since, -Posting.NEWS_DAYS)
            ) {
                break
            }
        }
        // Enough to count past the most it shows, and a few more for when none of these is new
        // any longer.
        val (new, others) = postings.partition { it.isNew(since) }
        val kept = (new.take(PostingsFace.MAX_COUNT + 1) + others.take(MAX_KEPT)).toSet()
        return postings.filter(kept::contains)
    }

    private fun query(conditions: JobConditions, field: String): List<Pair<String, String>> =
        listOf("bookmarked" to "false", "size" to "$PAGE_SIZE", "field" to field) +
            Regions.inOrder(conditions.regions).map { "workRegions" to it }

    private fun read(page: JSONObject, conditions: JobConditions, now: Long): List<Posting> =
        page.children("content").mapNotNull { Posting.fromServer(it, now) }
            .filter { it.facility in conditions.followed }

    companion object {
        private const val POSTINGS = "/v1/job-postings"
        private const val PAGE_SIZE = 100
        private const val MAX_LABEL = 1024
        private val labels = listOf(
            "title", "wantedTitle", "companyName", "corpNm", "location", "workRegion", "workDistrict", "receiptCloseDt",
        )
        private const val MAX_PAGES = 2
        private const val MAX_KEPT = 10
        private const val EVENT_DAYS = 17
        private const val TIMEOUT = 12_000

        private fun fetch(url: String): String? {
            val connection = try {
                URL(url).openConnection() as HttpURLConnection
            } catch (_: IOException) {
                return null
            }
            return try {
                connection.connectTimeout = TIMEOUT
                connection.readTimeout = TIMEOUT
                connection.useCaches = false
                connection.setRequestProperty("User-Agent", "Duit-Widget/1.0 (android)")
                connection.setRequestProperty("Accept", "application/json")
                if (connection.responseCode != HttpURLConnection.HTTP_OK) null
                else connection.inputStream.use { it.widgetText() }
            } catch (_: IOException) {
                null
            } finally {
                connection.disconnect()
            }
        }
    }
}
