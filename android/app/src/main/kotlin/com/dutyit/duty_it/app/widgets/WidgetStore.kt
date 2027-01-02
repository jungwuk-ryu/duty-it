package com.dutyit.app.widgets

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.URI
import java.net.URISyntaxException
import kotlin.random.Random

/** What the app sets for its widgets. */
internal data class WidgetSettings(
    val server: String?,
    val hidesNames: Boolean,
    /** The regions of the app's job filter, which a new widget starts with. */
    val jobRegions: Set<String>,
    /** Whether the next duty stays in the notification shade; null while the app cannot tell. */
    val pinsDuty: Boolean?,
) {
    companion object {
        fun of(json: JSONObject?): WidgetSettings? = json?.takeIf { it.supportedWidgetFormat() }?.let {
            WidgetSettings(
                server = it.text("server")?.trimEnd('/')?.takeIf(::isWeb),
                // Only an explicit choice to show names can make them visible.
                hidesNames = it.opt("hidesNames") != false,
                jobRegions = Regions.parse(it.text("jobRegions")),
                pinsDuty = it.flag("pinsDuty"),
            )
        }

        private fun isWeb(text: String): Boolean = try {
            URI(text).run { scheme in setOf("https", "http") && !host.isNullOrEmpty() }
        } catch (_: URISyntaxException) {
            false
        }
    }
}

/**
 * The files the app and its widgets share, in a folder that stays out of backups. None holds a
 * login, or anything that leads to one. `home_widget_platform.dart` writes those from the app.
 */
internal class WidgetStore(private val directory: File) {
    private enum class Name(val file: String) {
        /** Written by the app: the bookmarks to count down to. */
        SCHEDULE("schedule"),

        /** Written by the app: the roster, and what to say of it when. */
        DUTY("duty"),

        /** Written by the app: what stands under the duties. */
        UNDER_DUTY("under_duty"),

        /** Written by the app: the paper of the calendar, for the weeks to lie on. */
        PAPER("paper"),

        /** Written by the app: the days to come that friends have off as well. */
        TOGETHER("together"),

        /** Written by the app: the D-day, and what there is to do until then. */
        D_DAY("d_day"),

        /** Which month each roster widget was turned to. */
        DUTY_PAGES("duty_pages"),

        /** Which duty's notice was swiped away. */
        DUTY_NOTICE("duty_notice"),

        /** Written by the app: the server and what to hide. */
        SETTINGS("settings"),

        /** When the job list was last seen. */
        SEEN("seen"),

        /** This week's events. */
        EVENTS("events"),

        /** What each set of conditions last found. */
        POSTINGS("postings"),

        /** What each new-postings widget follows. */
        WIDGETS("widgets"),
    }

    private fun file(name: Name) = File(directory, "${name.file}.json")

    private fun read(name: Name): JSONObject? = parseJson(
        try {
            file(name).takeIf(File::isFile)?.inputStream()?.use { it.widgetText() }
        } catch (_: IOException) {
            null
        },
    )

    /** Replaces a file in one step, as another widget may be reading it. False if it could not. */
    private fun write(name: Name, json: JSONObject): Boolean {
        val written = File(directory, "${name.file}.json.new")
        try {
            directory.mkdirs()
            written.writeText(json.toString())
            if (written.renameTo(file(name))) return true
        } catch (_: IOException) {
            // No room: the widgets keep what they have.
        }
        if (written.isFile) written.delete()
        return false
    }

    val schedule: Schedule? get() = Schedule.of(read(Name.SCHEDULE))
    val duty: DutyFile? get() = DutyFile.of(read(Name.DUTY))
    val underDuties: UnderDuties get() = UnderDuties.of(read(Name.UNDER_DUTY))
    val paper: WidgetPaper? get() = WidgetPaper.of(read(Name.PAPER))
    val together: TogetherFile? get() = TogetherFile.of(read(Name.TOGETHER))
    val dDay: DDayFile? get() = DDayFile.of(read(Name.D_DAY))
    val settings: WidgetSettings? get() = WidgetSettings.of(read(Name.SETTINGS))

    val events: WeekEvents? get() = WeekEvents.of(read(Name.EVENTS))

    fun saveEvents(events: WeekEvents): Boolean = write(Name.EVENTS, events.toJson())

    fun postings(conditions: JobConditions): PostingsResult? =
        PostingsResult.of(read(Name.POSTINGS)?.child(conditions.key))

    fun savePostings(conditions: JobConditions, result: PostingsResult): Boolean = synchronized(lock) {
        val all = read(Name.POSTINGS) ?: JSONObject()
        all.put(conditions.key, result.toJson())
        val old = all.keys().asSequence().toList()
            .sortedByDescending { all.child(it)?.number("loadedAt") ?: 0 }.drop(MAX_POSTINGS)
        old.forEach(all::remove)
        write(Name.POSTINGS, all)
    }

    val seen: List<JobsSeen> get() = read(Name.SEEN)?.children("lists").orEmpty().mapNotNull(JobsSeen::of)

    /** Keeps the latest sight of each set of conditions. */
    fun noteSeen(new: JobsSeen): Unit = synchronized(lock) {
        val (same, others) = seen.partition {
            it.regions == new.regions && it.facilities == new.facilities
        }
        if (same.any { it.at >= new.at }) return
        val kept = (others + new).sortedByDescending { it.at }.take(MAX_SEEN)
        write(Name.SEEN, JSONObject().put("lists", kept.toJson(JobsSeen::toJson)))
    }

    /** How many months from now widget [id] is turned to. It comes back at midnight. */
    fun dutyPage(id: Int, now: Long): Int = read(Name.DUTY_PAGES)?.child("$id")?.let {
        DutyPage(it.number("offset")?.toInt() ?: 0, it.time("day") ?: 0).offset(now)
    } ?: 0

    fun turnDutyPage(id: Int, offset: Int, now: Long): Boolean = synchronized(lock) {
        val pages = read(Name.DUTY_PAGES) ?: JSONObject()
        // Those of days gone by, and of widgets since removed, count for nothing.
        val today = SeoulTime.isoDate(now)
        pages.keys().asSequence().toList().filter { pages.child(it)?.text("day") != today }
            .forEach(pages::remove)
        write(Name.DUTY_PAGES, pages.put("$id", JSONObject().put("offset", offset).put("day", today)))
    }

    /** What the notice was about that was swiped away last. */
    var swipedNotice: Long?
        get() = read(Name.DUTY_NOTICE)?.number("swiped")
        set(about) {
            if (about != null) write(Name.DUTY_NOTICE, JSONObject().put("swiped", about))
            else file(Name.DUTY_NOTICE).delete()
        }

    // The widgets on the home screen.

    /** A failed read must not turn an update of one widget into a reset of every widget. */
    private fun widgets(): JSONObject? {
        if (!file(Name.WIDGETS).exists()) return JSONObject()
        val widgets = read(Name.WIDGETS) ?: return null
        if (!widgets.supportedWidgetFormat()) return null
        if (widgets.has("chosen") && widgets.child("chosen") == null) return null
        return widgets
    }

    /** What was chosen for widget [id] to follow. */
    fun chosen(id: Int): JobConditions? = widgets()?.child("chosen")?.child("$id")?.let {
        JobConditions(Regions.parse(it.text("regions")), Facility.parse(it.text("facilities")))
    }

    fun choose(id: Int, conditions: JobConditions, onlyIfMissing: Boolean = false) = changeWidgets { chosen ->
        if (onlyIfMissing && chosen.has("$id")) return@changeWidgets false
        chosen.put(
            "$id",
            JSONObject().put("regions", Regions.join(conditions.regions))
                .put("facilities", Facility.join(conditions.followed)),
        )
        true
    }

    fun forget(ids: IntArray) = changeWidgets { chosen ->
        ids.forEach { chosen.remove("$it") }
        true
    }

    private fun changeWidgets(change: (JSONObject) -> Boolean): Boolean = synchronized(lock) {
        val widgets = widgets() ?: return@synchronized false
        val chosen = widgets.child("chosen") ?: JSONObject()
        change(chosen) && write(Name.WIDGETS, widgets.put("chosen", chosen))
    }

    /** How far after a round hour this phone asks the server, so that not all ask at once. */
    val offset: Long
        get() = synchronized(lock) {
            val widgets = widgets() ?: return@synchronized 0L
            if (widgets.has("offset")) {
                return@synchronized widgets.number("offset")?.takeIf { it in 0 until PostingSlots.SPREAD } ?: 0L
            }
            Random.nextLong(PostingSlots.SPREAD).also {
                write(Name.WIDGETS, widgets.put("offset", it))
            }
        }

    companion object {
        private const val MAX_SEEN = 20
        private const val MAX_POSTINGS = 12
        private val lock = Any()

        fun of(context: Context) = WidgetStore(File(context.noBackupFilesDir, "home_widget"))
    }
}
