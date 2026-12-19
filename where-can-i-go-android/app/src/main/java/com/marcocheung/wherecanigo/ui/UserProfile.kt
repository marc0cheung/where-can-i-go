package com.marcocheung.wherecanigo.ui

import android.util.Base64
import androidx.compose.runtime.Immutable
import org.json.JSONObject

data class ProfilePhotoCrop(val zoom: Float = 1f, val offsetX: Float = 0f, val offsetY: Float = 0f) {
    fun toJson(): JSONObject {
        val safeZoom = if (zoom.isFinite() && zoom > 0f) zoom else 1f
        val safeX = if (offsetX.isFinite()) offsetX else 0f
        val safeY = if (offsetY.isFinite()) offsetY else 0f
        return JSONObject().put("zoom", safeZoom.toDouble()).put("offsetX", safeX.toDouble()).put("offsetY", safeY.toDouble())
    }

    companion object {
        fun fromJson(json: JSONObject): ProfilePhotoCrop? {
            val z = json.optDouble("zoom", Double.NaN).toFloat()
            val x = json.optDouble("offsetX", 0.0).toFloat()
            val y = json.optDouble("offsetY", 0.0).toFloat()
            if (!z.isFinite() || z <= 0f || !x.isFinite() || !y.isFinite()) return null
            return ProfilePhotoCrop(z, x, y)
        }
    }
}

@Immutable
data class UserProfile(
    val name: String = "",
    val photoData: ByteArray? = null,
    val photoSourceData: ByteArray? = null,
    val photoCrop: ProfilePhotoCrop? = null,
) {
    fun toJson() = JSONObject().put("name", name.trim())
        .putOpt("photoData", photoData?.let { Base64.encodeToString(it, Base64.NO_WRAP) })
        .putOpt("photoSourceData", photoSourceData?.let { Base64.encodeToString(it, Base64.NO_WRAP) })
        .putOpt("photoCrop", photoCrop?.toJson())

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is UserProfile) return false
        return name == other.name &&
            photoData.contentEqualsNullable(other.photoData) &&
            photoSourceData.contentEqualsNullable(other.photoSourceData) &&
            photoCrop == other.photoCrop
    }

    override fun hashCode(): Int {
        var result = name.hashCode()
        result = 31 * result + (photoData?.contentHashCode() ?: 0)
        result = 31 * result + (photoSourceData?.contentHashCode() ?: 0)
        result = 31 * result + (photoCrop?.hashCode() ?: 0)
        return result
    }

    companion object {
        fun fromJson(json: JSONObject): UserProfile {
            val crop = json.optJSONObject("photoCrop")
            return UserProfile(
                name = json.optString("name", ""),
                photoData = json.nullableString("photoData")?.let { Base64.decode(it, Base64.DEFAULT) },
                photoSourceData = json.nullableString("photoSourceData")?.let { Base64.decode(it, Base64.DEFAULT) },
                photoCrop = crop?.let(ProfilePhotoCrop::fromJson),
            )
        }
    }
}

internal fun ByteArray?.contentEqualsNullable(other: ByteArray?): Boolean =
    if (this == null || other == null) this === other else this.contentEquals(other)

enum class SearchEngine(val displayName: String, val url: String) {
    google("Google", "https://www.google.com/search"), bing("Bing", "https://www.bing.com/search"),
    duckDuckGo("DuckDuckGo", "https://duckduckgo.com/");
}
