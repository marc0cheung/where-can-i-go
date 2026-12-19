package com.marcocheung.wherecanigo.ui

import android.util.JsonReader
import android.util.JsonToken

internal const val MAP_ISO3 = "ISO3166-1-Alpha-3"

// Natural Earth assigns -99 to these features; iOS recovers their ISO3 by name.
internal val mapCodeByName = mapOf("France" to "FRA", "Norway" to "NOR", "Kosovo" to "XKX")

internal fun mapCountryCode(code: String?, name: String?): String? =
    code?.takeIf { it.length == 3 && it.all { letter -> letter in 'A'..'Z' } } ?: mapCodeByName[name]

internal fun readMapCountryCode(reader: JsonReader): String? {
    if (reader.peek() == JsonToken.NULL) {
        reader.skipValue()
        return null
    }
    var code: String? = null
    var name: String? = null
    reader.beginObject()
    while (reader.hasNext()) {
        val key = reader.nextName()
        if (reader.peek() != JsonToken.STRING) reader.skipValue()
        else when (key) {
            MAP_ISO3 -> code = reader.nextString()
            "name" -> name = reader.nextString()
            else -> reader.skipValue()
        }
    }
    reader.endObject()
    return mapCountryCode(code, name)
}
