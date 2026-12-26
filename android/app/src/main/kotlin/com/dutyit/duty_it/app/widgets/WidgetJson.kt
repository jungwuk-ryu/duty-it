package com.dutyit.app.widgets

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.json.JSONTokener

// Reads the API's JSON as forgivingly as the Flutter models do.

internal fun parseJson(text: String?): JSONObject? = try {
    text?.let { JSONTokener(it).nextValue() as? JSONObject }
} catch (_: JSONException) {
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

internal fun JSONObject.number(key: String): Long? = when (val value = opt(key)) {
    is Number -> value.toLong()
    is String -> value.trim().toLongOrNull()
    else -> null
}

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
