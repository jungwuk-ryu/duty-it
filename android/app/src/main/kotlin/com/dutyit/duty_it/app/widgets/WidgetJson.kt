package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayOutputStream
import java.io.InputStream

// Reads the API's JSON as forgivingly as the Flutter models do.

/** Limit the decompressed response and local files before constructing a JSON tree. */
internal const val MAX_WIDGET_BYTES = 4 * 1024 * 1024

internal fun InputStream.widgetText(): String? {
    val bytes = ByteArrayOutputStream()
    val chunk = ByteArray(DEFAULT_BUFFER_SIZE)
    while (true) {
        val count = read(chunk)
        if (count == -1) return bytes.toString("UTF-8")
        if (bytes.size() + count > MAX_WIDGET_BYTES) return null
        bytes.write(chunk, 0, count)
    }
}

internal fun parseJson(text: String?): JSONObject? = try {
    text?.let {
        val reader = JSONTokener(it)
        (reader.nextValue() as? JSONObject)?.takeIf { reader.nextClean() == '\u0000' }
    }
} catch (_: JSONException) {
    null
} catch (_: StackOverflowError) {
    // Android's recursive JSONTokener does not bound nesting.
    null
}

/** The first previews were unversioned. Do not guess the layout of a newer app's files. */
internal fun JSONObject.supportedWidgetFormat(): Boolean = !has("version") || opt("version") == 1

/** A non-blank, trimmed string. */
internal fun JSONObject.text(key: String): String? = when (val value = opt(key)) {
    is String -> value.trim().ifEmpty { null }
    is Number -> value.toString()
    else -> null
}

internal fun JSONObject.number(key: String): Long? = text(key)?.toLongOrNull()

internal fun JSONObject.flag(key: String): Boolean? = when (val value = opt(key)) {
    is Boolean -> value
    is Number -> value.toInt() != 0
    is String -> value.lowercase().toBooleanStrictOrNull()
    else -> null
}

internal fun JSONObject.time(key: String): Long? = SeoulTime.parse(text(key))

internal fun JSONObject.child(key: String): JSONObject? = opt(key) as? JSONObject

internal fun JSONObject.children(key: String): List<JSONObject> = (opt(key) as? JSONArray).objects()

internal fun JSONArray?.objects(): List<JSONObject> =
    if (this == null) emptyList() else (0 until length()).mapNotNull { opt(it) as? JSONObject }

internal fun <T> Iterable<T>.toJson(value: (T) -> Any?): JSONArray =
    JSONArray().also { array -> forEach { array.put(value(it)) } }
