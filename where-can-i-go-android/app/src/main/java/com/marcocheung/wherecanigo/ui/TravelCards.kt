package com.marcocheung.wherecanigo.ui

import android.app.Activity
import android.content.ClipData
import androidx.compose.runtime.Immutable
import android.content.Context
import android.content.Intent
import android.util.Base64
import android.util.Log
import androidx.compose.runtime.saveable.listSaver
import androidx.core.content.FileProvider
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.util.UUID

internal data class TravelCardFields(
    val dates: Boolean = false,
    val length: Boolean = false,
    val location: Boolean = false,
    val purpose: Boolean = false,
) {
    fun toJson() = JSONObject().put("dates", dates).put("length", length)
        .put("location", location).put("purpose", purpose)

    companion object {
        fun fromJson(json: JSONObject) = TravelCardFields(
            json.optBoolean("dates"), json.optBoolean("length"),
            json.optBoolean("location"), json.optBoolean("purpose"),
        )
    }
}

internal data class SharingOptions(
    val displayName: String = "",
    val includePhoto: Boolean = false,
    val includeBeen: Boolean = false,
    val beenFields: TravelCardFields = TravelCardFields(),
    val includeWishlist: Boolean = false,
    val wishlistFields: TravelCardFields = TravelCardFields(),
) {
    fun toJson() = JSONObject().put("displayName", displayName).put("includePhoto", includePhoto)
        .put("includeBeen", includeBeen).put("beenFields", beenFields.toJson())
        .put("includeWishlist", includeWishlist).put("wishlistFields", wishlistFields.toJson())

    companion object {
        private const val KEY = "sharing.defaults"

        val Saver = listSaver<SharingOptions, Any>(
            save = {
                listOf(
                    it.displayName, it.includePhoto, it.includeBeen,
                    it.beenFields.dates, it.beenFields.length, it.beenFields.location, it.beenFields.purpose,
                    it.includeWishlist,
                    it.wishlistFields.dates, it.wishlistFields.length, it.wishlistFields.location, it.wishlistFields.purpose,
                )
            },
            restore = {
                runCatching {
                    SharingOptions(
                        displayName = it[0] as String,
                        includePhoto = it[1] as Boolean,
                        includeBeen = it[2] as Boolean,
                        beenFields = TravelCardFields(it[3] as Boolean, it[4] as Boolean, it[5] as Boolean, it[6] as Boolean),
                        includeWishlist = it[7] as Boolean,
                        wishlistFields = TravelCardFields(it[8] as Boolean, it[9] as Boolean, it[10] as Boolean, it[11] as Boolean),
                    )
                }.getOrDefault(SharingOptions())
            },
        )

        fun load(context: Context): SharingOptions = runCatching {
            val raw = context.getSharedPreferences("settings", Context.MODE_PRIVATE).getString(KEY, null)
                ?: return SharingOptions()
            val json = JSONObject(raw)
            SharingOptions(
                json.optString("displayName"), json.optBoolean("includePhoto"), json.optBoolean("includeBeen"),
                json.optJSONObject("beenFields")?.let(TravelCardFields::fromJson) ?: TravelCardFields(),
                json.optBoolean("includeWishlist"),
                json.optJSONObject("wishlistFields")?.let(TravelCardFields::fromJson) ?: TravelCardFields(),
            )
        }.getOrElse { SharingOptions() }

        fun save(context: Context, options: SharingOptions) {
            check(
                context.getSharedPreferences("settings", Context.MODE_PRIVATE).edit()
                    .putString(KEY, options.toJson().toString()).commit(),
            ) { "Cannot save sharing defaults" }
        }

        fun saveAsync(context: Context, options: SharingOptions) {
            context.getSharedPreferences("settings", Context.MODE_PRIVATE).edit()
                .putString(KEY, options.toJson().toString()).apply()
        }
    }
}

internal data class TravelCardRecord(
    val countryCode: String,
    val startDate: String? = null,
    val endDate: String? = null,
    val days: Int? = null,
    val location: String? = null,
    val purpose: String? = null,
) {
    fun toJson() = JSONObject().put("countryCode", countryCode).apply {
        putNullable("startDate", startDate)
        putNullable("endDate", endDate)
        if (days != null) put("days", days)
        putNullable("location", location)
        putNullable("purpose", purpose)
    }

    companion object {
        fun fromJson(json: JSONObject) = TravelCardRecord(
            json.getString("countryCode"), json.optNullable("startDate"), json.optNullable("endDate"),
            if (json.has("days") && !json.isNull("days")) json.getInt("days") else null,
            json.optNullable("location"), json.optNullable("purpose"),
        )
    }
}

internal data class TravelCardPayload(
    val sharerID: String,
    val cardRevision: Long,
    val createdAt: String,
    val displayName: String,
    val photo: ByteArray?,
    val been: List<TravelCardRecord>?,
    val wishlist: List<TravelCardRecord>?,
    val sharedPhoto: Boolean,
    val sharedBeen: TravelCardFields?,
    val sharedWishlist: TravelCardFields?,
) {
    fun toJson() = JSONObject().put("sharerID", sharerID).put("cardRevision", cardRevision)
        .put("createdAt", createdAt).put("displayName", displayName)
        .putNullable("photo", photo?.let { Base64.encodeToString(it, Base64.NO_WRAP) })
        .putNullable("been", been?.let { JSONArray(it.map(TravelCardRecord::toJson)) })
        .putNullable("wishlist", wishlist?.let { JSONArray(it.map(TravelCardRecord::toJson)) })
        .put(
            "shared",
            JSONObject().put("photo", sharedPhoto)
                .putNullable("been", sharedBeen?.toJson()).putNullable("wishlist", sharedWishlist?.toJson()),
        )

    fun validate(reencodePhoto: Boolean = false): TravelCardPayload {
        require(sharerID.matches(Regex("[0-9a-f]{64}")) && cardRevision > 0)
        Instant.parse(createdAt)
        val name = displayName.trim()
        require(name.isNotEmpty() && name.length <= 60)
        require((been?.size ?: 0) <= 5_000 && (wishlist?.size ?: 0) <= 2_000)
        (been.orEmpty() + wishlist.orEmpty()).forEach { record ->
            require(record.countryCode.matches(Regex("[A-Z]{3}")))
            val start = record.startDate?.let(LocalDate::parse)
            val end = record.endDate?.let(LocalDate::parse)
            require(start == null || end == null || !end.isBefore(start))
            require(record.days == null || record.days in 1..36_500)
            require(record.location == null || record.location.length <= 200)
            require(record.purpose == null || record.purpose.length <= 64)
        }
        val photoData = if (sharedPhoto) photo else null
        require(photoData == null || photoData.size <= 1024 * 1024)
        val cleanedPhoto = if (reencodePhoto && photoData != null) prepareProfilePhoto(photoData, 512) else photoData
        return copy(
            displayName = name,
            photo = cleanedPhoto,
            been = if (sharedBeen == null) null else been.orEmpty(),
            wishlist = if (sharedWishlist == null) null else wishlist.orEmpty(),
        )
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is TravelCardPayload) return false
        return sharerID == other.sharerID &&
            cardRevision == other.cardRevision &&
            createdAt == other.createdAt &&
            displayName == other.displayName &&
            photo.contentEqualsNullable(other.photo) &&
            been == other.been &&
            wishlist == other.wishlist &&
            sharedPhoto == other.sharedPhoto &&
            sharedBeen == other.sharedBeen &&
            sharedWishlist == other.sharedWishlist
    }

    override fun hashCode(): Int {
        var result = sharerID.hashCode()
        result = 31 * result + cardRevision.hashCode()
        result = 31 * result + createdAt.hashCode()
        result = 31 * result + displayName.hashCode()
        result = 31 * result + (photo?.contentHashCode() ?: 0)
        result = 31 * result + (been?.hashCode() ?: 0)
        result = 31 * result + (wishlist?.hashCode() ?: 0)
        result = 31 * result + sharedPhoto.hashCode()
        result = 31 * result + (sharedBeen?.hashCode() ?: 0)
        result = 31 * result + (sharedWishlist?.hashCode() ?: 0)
        return result
    }

    companion object {
        fun fromJson(json: JSONObject): TravelCardPayload {
            val shared = json.getJSONObject("shared")
            fun records(name: String) = json.optJSONArray(name)?.let { array ->
                List(array.length()) { TravelCardRecord.fromJson(array.getJSONObject(it)) }
            }
            return TravelCardPayload(
                json.requireString("sharerID"), json.getLong("cardRevision"), json.requireString("createdAt"),
                json.requireString("displayName"),
                json.optNullable("photo")?.let { Base64.decode(it, Base64.DEFAULT) },
                records("been"), records("wishlist"), shared.getBoolean("photo"),
                shared.optJSONObject("been")?.let(TravelCardFields::fromJson),
                shared.optJSONObject("wishlist")?.let(TravelCardFields::fromJson),
            )
        }
    }
}

internal data class VerifiedTravelCard(val publicKey: ByteArray, val payload: TravelCardPayload) {
    val sharerID get() = payload.sharerID

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is VerifiedTravelCard) return false
        return publicKey.contentEquals(other.publicKey) && payload == other.payload
    }

    override fun hashCode(): Int = 31 * publicKey.contentHashCode() + payload.hashCode()
}

@Immutable
internal data class TravelCardFriend(
    val sharerID: String,
    val publicKey: ByteArray,
    val nickname: String?,
    val addedAt: Instant,
    val lastReceivedAt: Instant,
    val card: TravelCardPayload,
) {
    val name get() = nickname?.trim()?.takeIf(String::isNotEmpty) ?: card.displayName
    val safetyCode get() = TravelCardCrypto.safetyCode(publicKey)

    fun toJson() = JSONObject().put("sharerID", sharerID)
        .put("publicKey", Base64.encodeToString(publicKey, Base64.NO_WRAP))
        .putNullable("nickname", nickname).put("addedAt", addedAt.toString())
        .put("lastReceivedAt", lastReceivedAt.toString()).put("card", card.toJson())

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is TravelCardFriend) return false
        return sharerID == other.sharerID &&
            publicKey.contentEquals(other.publicKey) &&
            nickname == other.nickname &&
            addedAt == other.addedAt &&
            lastReceivedAt == other.lastReceivedAt &&
            card == other.card
    }

    override fun hashCode(): Int {
        var result = sharerID.hashCode()
        result = 31 * result + publicKey.contentHashCode()
        result = 31 * result + (nickname?.hashCode() ?: 0)
        result = 31 * result + addedAt.hashCode()
        result = 31 * result + lastReceivedAt.hashCode()
        result = 31 * result + card.hashCode()
        return result
    }

    companion object {
        fun fromJson(json: JSONObject): TravelCardFriend {
            val key = Base64.decode(json.requireString("publicKey"), Base64.DEFAULT)
            val id = json.requireString("sharerID")
            val card = TravelCardPayload.fromJson(json.getJSONObject("card")).validate()
            require(key.size == 64 && TravelCardCrypto.sharerID(key) == id && card.sharerID == id)
            return TravelCardFriend(
                id, key, json.optNullable("nickname")?.trim()?.take(60)?.takeIf(String::isNotEmpty),
                Instant.parse(json.requireString("addedAt")), Instant.parse(json.requireString("lastReceivedAt")), card,
            )
        }
    }
}

internal sealed interface TravelCardReceipt {
    data object OwnCard : TravelCardReceipt
    data class New(val sameName: List<TravelCardFriend>) : TravelCardReceipt
    data class Update(val existing: TravelCardFriend) : TravelCardReceipt
    data class Unchanged(val existing: TravelCardFriend) : TravelCardReceipt
    data class Older(val existing: TravelCardFriend) : TravelCardReceipt
}

internal object TravelCardBuilder {
    fun create(context: Context, options: SharingOptions, profile: UserProfile, data: AppData): File {
        val identity = SharingIdentity.next(context)
        val displayName = options.displayName.trim().ifEmpty { profile.name.trim() }.take(60)
        require(displayName.isNotEmpty())
        val photo = if (options.includePhoto) profile.photoData?.let { prepareProfilePhoto(it, 512) } else null
        val visits = if (options.includeBeen) data.visitRecords.map { visit ->
            TravelCardRecord(
                visit.countryCode,
                if (options.beenFields.dates) visit.startDate?.toString() else null,
                if (options.beenFields.dates) visit.endDate?.toString() else null,
                if (options.beenFields.length) visit.dayCount?.takeIf { it in 1..36_500 }?.toInt() else null,
                if (options.beenFields.location) visit.location?.take(200) else null,
                if (options.beenFields.purpose) visit.purpose.name else null,
            )
        } else null
        val plans = if (options.includeWishlist) data.plannedTripRecords.map { plan ->
            TravelCardRecord(
                plan.countryCode,
                if (options.wishlistFields.dates && plan.durationMode == PlannedDurationMode.dates) plan.startDate?.toString() else null,
                if (options.wishlistFields.dates && plan.durationMode == PlannedDurationMode.dates) plan.endDate?.toString() else null,
                if (options.wishlistFields.length) plan.plannedDayCount?.takeIf { it in 1..36_500 }?.toInt() else null,
                if (options.wishlistFields.location) plan.location?.take(200) else null,
                if (options.wishlistFields.purpose) plan.purpose.name else null,
            )
        } else null
        val payload = TravelCardPayload(
            TravelCardCrypto.sharerID(identity.publicKey), identity.lastRevision, Instant.now().toString(), displayName,
            photo, visits, plans, options.includePhoto,
            if (options.includeBeen) options.beenFields else null,
            if (options.includeWishlist) options.wishlistFields else null,
        ).validate()
        val root = File(context.cacheDir, "travel-cards")
        pruneStaleCache(root)
        val folder = File(root, UUID.randomUUID().toString()).apply {
            if (!mkdirs()) throw IOException("Cannot create travel card")
        }
        val safeName = displayName
            .replace(Regex("[/\\\\?%*:|\"<>\\p{Cntrl}]"), "")
            .trim()
            .trimStart('.')
            .ifEmpty { "Travel Card" }
        return File(folder, "$safeName.wcigcard").also {
            writeAtomic(it, TravelCardCrypto.encode(payload, identity.privateKey, identity.publicKey).decodeToString())
        }
    }

    fun shareIntent(context: Context, file: File): Intent {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val chooser = Intent.createChooser(
            Intent(Intent.ACTION_SEND).apply {
                type = "application/vnd.com.marcocheung.wherecanigo.travelcard"
                putExtra(Intent.EXTRA_STREAM, uri)
                clipData = ClipData.newRawUri("Travel card", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            },
            null,
        )
        if (context !is Activity) chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return chooser
    }
}

internal fun pruneStaleCache(root: File, maxAgeMs: Long = 24L * 60 * 60 * 1000) {
    if (!root.isDirectory) return
    val cutoff = System.currentTimeMillis() - maxAgeMs
    root.listFiles()?.forEach { entry ->
        if (entry.lastModified() < cutoff && !entry.deleteRecursively()) {
            Log.w("CacheCleanup", "Cannot remove stale cache entry: ${entry.name}")
        }
    }
}

internal fun JSONObject.putNullable(name: String, value: Any?): JSONObject = if (value == null) this else put(name, value)
internal fun JSONObject.optNullable(name: String): String? =
    if (!has(name) || isNull(name)) null else requireString(name)
