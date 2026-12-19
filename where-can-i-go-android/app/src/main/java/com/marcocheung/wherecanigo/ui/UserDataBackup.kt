package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.util.Base64
import com.marcocheung.wherecanigo.R
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.IOException
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.util.Locale
import java.util.UUID

internal data class BackupFile(val name: String, val bytes: ByteArray)
internal data class BackupDocument(val json: JSONObject, val attachments: Map<String, List<BackupFile>>,
    val photo: BackupFile?, val skippedMedia: Int, val friends: List<TravelCardFriend>?,
    val sharingIdentity: JSONObject?)
internal data class RestorePlan(val data: AppData, val profile: UserProfile,
    val attachments: Map<String, List<BackupFile>>, val skippedRecords: Int, val skippedMedia: Int,
    val friends: List<TravelCardFriend>?, val sharingIdentity: JSONObject?, val replace: Boolean)

internal object UserDataBackup {
    const val maxBytes = 100 * 1024 * 1024
    private val imageExtensions = setOf("jpg", "jpeg", "png", "webp", "gif", "heic", "heif", "bmp")
    private val codePattern = Regex("[A-Z]{3}")
    private fun digest(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
        .joinToString("") { "%02x".format(it) }
    private fun safeName(name: String) = name.isNotEmpty() && name.length <= 255 && !name.startsWith(".") &&
        !name.contains("..") && name.none { it == '/' || it == '\\' || it.isISOControl() }
    private fun extensionOf(name: String): String =
        name.substringAfterLast('.', "").lowercase(Locale.ROOT)

    private fun supportedExtension(name: String, profile: Boolean): Boolean {
        val ext = extensionOf(name)
        return ext in imageExtensions || (!profile && ext == "pdf")
    }

    private fun supported(file: BackupFile, profile: Boolean) = file.bytes.isNotEmpty() &&
        file.bytes.size <= (if (profile) 10 else 20) * 1024 * 1024 &&
        supportedExtension(file.name, profile)

    private fun media(file: BackupFile): JSONObject {
        require(safeName(file.name))
        val mime = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(extensionOf(file.name))
            ?: "application/octet-stream"
        return JSONObject().put("fileName", file.name).put("mimeType", mime)
            .put("byteCount", file.bytes.size).put("sha256", digest(file.bytes))
            .put("data", Base64.encodeToString(file.bytes, Base64.NO_WRAP))
    }

    fun export(context: Context, data: AppData, profile: UserProfile, includePhoto: Boolean,
        includeAttachments: Boolean, includeFriends: Boolean = false,
        includeSharingIdentity: Boolean = false): Pair<ByteArray, Int> {
        val defaults = BundledRepository.loadPolicy(context, data.passportCode).entries.associateBy { it.countryCode }
        val overrides = data.defaultVisas.filter { defaults[it.countryCode] != it }
        val removed = defaults.keys - data.defaultVisas.map { it.countryCode }.toSet()
        var skipped = 0
        val profileJson = JSONObject().putOpt("displayName", profile.name.trim().takeIf(String::isNotEmpty))
        if (includePhoto) profile.photoData?.let { bytes ->
            val file = BackupFile("profile.jpg", bytes)
            if (supported(file, true)) profileJson.put("photo", media(file)) else skipped++
        }
        val visas = data.personalVisas.map { visa ->
            visa.toJson().apply {
                remove("attachmentFileNames")
                put("expiryDate", visa.expiryDate.toString())
                visa.effectiveDate?.let { put("effectiveDate", it.toString()) }
                if (includeAttachments) {
                    put("attachments", JSONArray(visa.attachmentFileNames.mapNotNull { name ->
                        require(safeName(name))
                        val attachmentFile = VisaAttachmentStore.file(context, name, visa.id)
                        if (!attachmentFile.exists()) { skipped++; return@mapNotNull null }
                        if (attachmentFile.length() > 20L * 1024 * 1024 || !supportedExtension(name, false)) {
                            skipped++
                            return@mapNotNull null
                        }
                        val bytes = attachmentFile.readBytes()
                        val file = BackupFile(name, bytes)
                        if (supported(file, false)) media(file) else { skipped++; null }
                    }))
                }
            }
        }
        val packageInfo = context.packageManager.getPackageInfo(context.packageName, 0)
        val root = JSONObject().put("format", "wherecanigo.backup").put("schemaVersion", 1)
            .put("kind", "fullBackup").put("exportedAt", Instant.now().toString())
            .put("app", JSONObject().put("version", packageInfo.versionName).put("build", packageInfo.longVersionCode.toString()).put("platform", "Android"))
            .put("profile", profileJson).put("passport", JSONObject().put("code", data.passportCode))
            .put("entryPolicies", JSONObject().put("overrides", JSONArray(overrides.map { it.toJson() }))
                .put("removedCountryCodes", JSONArray(removed.toList())))
            .put("personalVisas", JSONArray(visas)).put("visits", JSONArray(data.visitRecords.map { it.toJson(true) }))
            .put("wishlist", JSONArray(data.plannedTripRecords.map { it.toJson(true) }))
        if (includeFriends) {
            val store = AppState.get(context).friendStore
            check(!store.loadFailed) { "Saved friends could not be read" }
            root.put("friends", JSONArray(store.friends.map(TravelCardFriend::toJson)))
        }
        if (includeSharingIdentity) {
            SharingIdentity.export(context)?.let { root.put("sharingIdentity", it) }
        }
        val bytes = root.toString(2).toByteArray(Charsets.UTF_8)
        require(bytes.size <= maxBytes) { "Backup exceeds 100 MiB" }
        return bytes to skipped
    }

    fun decode(input: InputStream): BackupDocument {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        val output = ByteArrayOutputStream()
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            require(output.size() + count <= maxBytes) { "Backup exceeds 100 MiB" }
            output.write(buffer, 0, count)
        }
        val root = JSONObject(output.toString("UTF-8"))
        require(root.requireString("format") == "wherecanigo.backup" && root.getInt("schemaVersion") == 1 &&
            (root.nullableString("kind") ?: "fullBackup") == "fullBackup") { "Unsupported backup format, version or kind" }
        root.nullableString("exportedAt")?.let(Instant::parse)
        fun JSONObject.defaultEmptyArrays(vararg names: String) {
            names.forEach { if (isNull(it)) put(it, JSONArray()) else getJSONArray(it) }
        }
        root.defaultEmptyArrays("personalVisas", "visits", "wishlist")
        listOf("sharingIdentity", "entryPolicies", "passport", "profile").forEach {
            if (!root.isNull(it)) root.getJSONObject(it)
        }
        if (!root.isNull("friends")) root.getJSONArray("friends")
        root.optJSONObject("entryPolicies")?.defaultEmptyArrays("overrides", "removedCountryCodes")
        val identity = root.optJSONObject("sharingIdentity")?.also {
            val privateKey = Base64.decode(it.requireString("privateKey"), Base64.DEFAULT)
            try {
                require(privateKey.size == 32 && it.getLong("lastRevision") >= 0)
                TravelCardCrypto.publicKeyFromPrivate(privateKey)
            } finally {
                privateKey.fill(0)
            }
        }
        val friendRecords = root.optJSONArray("friends")?.objects()?.map(TravelCardFriend::fromJson)
        friendRecords?.let {
            require(it.map(TravelCardFriend::sharerID).distinct().size == it.size) { "Duplicate friend identity" }
        }
        root.optJSONObject("passport")?.let { require(it.requireString("code") in SupportedPassports) }
        val attachments = mutableMapOf<String, List<BackupFile>>()
        var skipped = 0
        fun unpack(json: JSONObject, profile: Boolean): BackupFile? {
            val name = json.requireString("fileName")
            require(safeName(name)) { "Unsafe media file name" }
            val perFileLimit = (if (profile) 10 else 20) * 1024 * 1024
            val declared = json.getInt("byteCount")
            require(declared > 0 && declared <= maxBytes)
            val rawData = json.requireString("data")
            val sha = json.requireString("sha256")
            if (declared > perFileLimit || !supportedExtension(name, profile)) {
                json.remove("data")
                skipped++
                return null
            }
            val maxEncodedLength = ((declared + 2) / 3) * 4 + 1024
            require(rawData.length <= maxEncodedLength) { "Corrupted media" }
            val data = Base64.decode(rawData, Base64.DEFAULT)
            json.remove("data")
            require(data.size == declared && digest(data).equals(sha, true)) { "Corrupted media" }
            val file = BackupFile(name, data)
            if (profile) {
                val bitmap = decodeProfilePhoto(data)
                bitmap.recycle()
            }
            return file
        }
        fun validateRecords(key: String) {
            val records = root.getJSONArray(key).objects()
            val ids = mutableSetOf<String>()
            records.forEach { record ->
                val rawId = record.requireString("id")
                require(Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}").matches(rawId))
                val id = UUID.fromString(rawId).toString().uppercase(Locale.ROOT)
                require(ids.add(id)) { "Duplicate record ID" }
                record.put("id", id)
                require(codePattern.matches(record.requireString("countryCode"))) { "Invalid country code" }
                listOf("startDate", "endDate", "expiryDate", "effectiveDate").forEach { date ->
                    record.nullableString(date)?.let { require(Regex("\\d{4}-\\d{2}-\\d{2}").matches(it)); LocalDate.parse(it) }
                }
                if (key == "personalVisas") {
                    record.requireString("visaType"); record.requireString("duration"); record.requireString("expiryDate")
                    if (!record.isNull("attachments")) {
                        val names = mutableSetOf<String>()
                        attachments[id] = record.getJSONArray("attachments").objects().mapNotNull { item ->
                            require(names.add(item.requireString("fileName").lowercase(Locale.ROOT))) { "Duplicate attachment" }
                            unpack(item, false)
                        }
                        record.remove("attachments")
                    }
                }
                if (key == "wishlist") {
                    Instant.parse(record.requireString("createdAt"))
                    if (!record.isNull("estimatedDays")) {
                        val number = record.get("estimatedDays")
                        require(number is Number && number.toString().toLongOrNull() != null)
                        require(number.toLong() > 0)
                    }
                }
            }
        }
        listOf("personalVisas", "visits", "wishlist").forEach(::validateRecords)
        root.optJSONObject("entryPolicies")?.let { policies ->
            val codes = mutableSetOf<String>()
            policies.getJSONArray("overrides").objects().forEach {
                val code = it.requireString("countryCode")
                require(codePattern.matches(code) && codes.add(code))
                it.requireString("category")
            }
            val removals = policies.getJSONArray("removedCountryCodes")
            val removalCodes = mutableSetOf<String>()
            for (i in 0 until removals.length()) {
                val raw = removals.opt(i)
                require(raw is String)
                require(codePattern.matches(raw) && removalCodes.add(raw) && raw !in codes)
            }
        }
        val photo = root.optJSONObject("profile")?.optJSONObject("photo")?.let { unpack(it, true) }
        root.optJSONObject("profile")?.remove("photo")
        return BackupDocument(root, attachments, photo, skipped, friendRecords, identity)
    }

    fun plan(context: Context, backup: BackupDocument, local: AppData, localProfile: UserProfile,
        replace: Boolean, localFriends: List<TravelCardFriend> = emptyList()): RestorePlan {
        val root = backup.json
        val passport = if (replace) root.optJSONObject("passport")?.getString("code") ?: local.passportCode else local.passportCode
        var skipped = 0
        val policies = root.optJSONObject("entryPolicies")
        val entries = if (replace && (policies != null || passport != local.passportCode)) {
            val result = BundledRepository.loadPolicy(context, passport).entries.associateBy { it.countryCode }.toMutableMap()
            policies?.let {
                val removed = it.getJSONArray("removedCountryCodes")
                for (i in 0 until removed.length()) result.remove(removed.getString(i))
                it.getJSONArray("overrides").objects().forEach { record ->
                    if (VisaCategory.entries.none { category -> category.jsonValue == record.getString("category") }) skipped++
                    else DefaultVisaEntry.fromJson(record).let { entry -> result[entry.countryCode] = entry }
                }
            }
            result.values.toList()
        } else local.defaultVisas
        val media = mutableMapOf<String, List<BackupFile>>()
        val existingById = local.personalVisas.associateBy { it.id }
        val visas = if (replace) mutableListOf() else local.personalVisas.toMutableList()
        val visaIds = visas.mapTo(HashSet()) { it.id }
        root.getJSONArray("personalVisas").objects().forEach { record ->
            val id = record.requireString("id")
            if (!replace && !visaIds.add(id)) { skipped++; return@forEach }
            visaIds.add(id)
            val existing = existingById[id]
            val files = backup.attachments[id]
            if (files != null) media[id] = files
            val parsed = PersonalVisa.fromJson(record)
            visas.add(
                parsed.copy(
                    attachmentFileNames = if (files == null && replace) existing?.attachmentFileNames.orEmpty() else emptyList(),
                ),
            )
        }
        val visits = if (replace) mutableListOf() else local.visitRecords.toMutableList()
        val visitIds = visits.mapTo(HashSet()) { it.id }
        root.getJSONArray("visits").objects().forEach {
            val visit = Visit.fromJson(it, true)
            if (!visitIds.add(visit.id)) skipped++ else visits.add(visit)
        }
        val plans = if (replace) mutableListOf() else local.plannedTripRecords.toMutableList()
        val planIds = plans.mapTo(HashSet()) { it.id }
        root.getJSONArray("wishlist").objects().forEach {
            val plan = PlannedTrip.fromJson(it, true)
            if (plan.id in visitIds || !planIds.add(plan.id)) skipped++ else plans.add(plan)
        }
        plans.removeAll { it.id in visitIds }
        var profile = localProfile
        root.optJSONObject("profile")?.let {
            if (replace || profile.name.isBlank()) profile = profile.copy(name = it.nullableString("displayName")?.trim().orEmpty())
            if ((replace || profile.photoData == null) && backup.photo != null)
                profile = profile.copy(photoData = prepareProfilePhoto(backup.photo.bytes, 512), photoSourceData = null, photoCrop = null)
        }
        val friends = backup.friends?.let { incoming ->
            if (replace) incoming else mergeFriends(localFriends, incoming)
        }
        return RestorePlan(AppData(passport, entries, visas, JSONArray(visits.map { it.toJson() }), JSONArray(plans.map { it.toJson() })),
            profile, media, skipped, backup.skippedMedia, friends, backup.sharingIdentity, replace)
    }

    private data class RestoreOutcome(
        val nextData: AppData,
        val nextProfile: UserProfile,
        val bundled: BundledEntryPolicy?,
        val updatedFriends: List<TravelCardFriend>?,
        val attachmentCleanupError: Throwable?,
    )

    private fun executeRestoreLocked(context: Context, state: AppState, plan: RestorePlan): RestoreOutcome {
        val staged = mutableListOf<Pair<String, String>>()
        val touchedFolders = mutableSetOf<String>()
        if ((plan.friends != null || plan.sharingIdentity != null) && state.friendStore.loadFailed)
            throw IOException("Saved friends could not be read; refusing to overwrite them")
        val originalIds = state.data.personalVisas.map { it.id }.toSet()
        val changesFriends = plan.friends != null
        val changesIdentity = plan.sharingIdentity != null
        val journalFiles = buildList {
            add(LocalStore.APP_DATA_FILE)
            add(LocalStore.PROFILE_FILE)
            if (changesFriends) add(LocalStore.FRIENDS_FILE)
            if (changesIdentity) add(LocalStore.IDENTITY_FILE)
        }
        var cleanupError: Throwable? = null
        try {
            val visas = plan.data.personalVisas.map { visa ->
                val files = plan.attachments[visa.id] ?: return@map visa
                val existed = VisaAttachmentStore.folder(context, visa.id).exists()
                val names = files.map { file ->
                    VisaAttachmentStore.save(context, file.bytes, extensionOf(file.name), visa.id)
                        .also { staged.add(visa.id to it) }
                }
                if (!existed) touchedFolders.add(visa.id)
                visa.copy(attachmentFileNames = names)
            }
            LocalStore.begin(context.filesDir, journalFiles)
            if (changesFriends) state.friendStore.persistAll(requireNotNull(plan.friends))
            if (changesIdentity) SharingIdentity.install(context, plan.sharingIdentity, replace = plan.replace)
            val nextData = plan.data.copy(personalVisas = visas)
            val bundled = state.persistRestoredFiles(nextData, plan.profile)
            staged.clear()
            touchedFolders.clear()
            (originalIds + visas.map { it.id }).forEach { id ->
                runCatching {
                    VisaAttachmentStore.prune(context, id, visas.firstOrNull { it.id == id }?.attachmentFileNames.orEmpty().toSet())
                }.onFailure { if (cleanupError == null) cleanupError = it }
            }
            return RestoreOutcome(nextData, plan.profile, bundled, if (changesFriends) plan.friends else null, cleanupError)
        } catch (failure: Exception) {
            val recoveredFriends = try {
                LocalStore.recover(context.filesDir)
                Result.success(state.friendStore.readFriendsFromDisk())
            } catch (rollback: Exception) {
                failure.addSuppressed(rollback)
                Result.failure(rollback)
            }
            staged.forEach { (id, name) ->
                try { VisaAttachmentStore.delete(context, name, id) }
                catch (cleanup: IOException) { failure.addSuppressed(cleanup) }
            }
            touchedFolders.forEach { id ->
                runCatching {
                    val folder = VisaAttachmentStore.folder(context, id)
                    if (folder.exists() && folder.listFiles()?.isEmpty() == true) folder.delete()
                }
            }
            throw RestoreRollbackException(
                failure,
                recoveredFriends,
                java.io.File(context.filesDir, "data_transaction.json").exists(),
            )
        }
    }

    fun restore(context: Context, state: AppState, plan: RestorePlan): Boolean = synchronized(state.storeLock) {
        try {
            val outcome = executeRestoreLocked(context, state, plan)
            outcome.updatedFriends?.let { state.friendStore.applyLoaded(it, false) }
            state.applyRestoredState(outcome.nextData, outcome.nextProfile, outcome.bundled)
            outcome.attachmentCleanupError?.let { state.reportError(R.string.attachment_delete_error, it) }
            true
        } catch (rollback: RestoreRollbackException) {
            rollback.recoveredFriends.fold(
                onSuccess = { state.friendStore.applyLoaded(it, false) },
                onFailure = { state.friendStore.applyLoaded(state.friendStore.friends, true) },
            )
            if (rollback.transactionRemaining) state.markDataLoadFailed()
            throw rollback.cause
        }
    }

    suspend fun restoreAsync(context: Context, state: AppState, plan: RestorePlan): Boolean {
        val outcome = kotlinx.coroutines.withContext(kotlinx.coroutines.NonCancellable + kotlinx.coroutines.Dispatchers.IO) {
            synchronized(state.storeLock) {
                executeRestoreLocked(context, state, plan)
            }
        }
        return kotlinx.coroutines.withContext(kotlinx.coroutines.NonCancellable + kotlinx.coroutines.Dispatchers.Main.immediate) {
            outcome.updatedFriends?.let { state.friendStore.applyLoaded(it, false) }
            state.applyRestoredState(outcome.nextData, outcome.nextProfile, outcome.bundled)
            outcome.attachmentCleanupError?.let { state.reportError(R.string.attachment_delete_error, it) }
            true
        }
    }

    private class RestoreRollbackException(
        override val cause: Exception,
        val recoveredFriends: Result<List<TravelCardFriend>>,
        val transactionRemaining: Boolean,
    ) : Exception(cause)

    internal suspend fun applyRestoreFailureOnMain(state: AppState, failure: Exception): Exception {
        if (failure is RestoreRollbackException) {
            kotlinx.coroutines.withContext(kotlinx.coroutines.NonCancellable + kotlinx.coroutines.Dispatchers.Main.immediate) {
                failure.recoveredFriends.fold(
                    onSuccess = { state.friendStore.applyLoaded(it, false) },
                    onFailure = { state.friendStore.applyLoaded(state.friendStore.friends, true) },
                )
                if (failure.transactionRemaining) state.markDataLoadFailed()
            }
            return failure.cause
        }
        return failure
    }

    private fun mergeFriends(local: List<TravelCardFriend>, incoming: List<TravelCardFriend>): List<TravelCardFriend> {
        val merged = local.associateBy { it.sharerID }.toMutableMap()
        incoming.forEach { friend ->
            val old = merged[friend.sharerID]
            when {
                old == null -> merged[friend.sharerID] = friend
                old.publicKey.contentEquals(friend.publicKey) && friend.card.cardRevision > old.card.cardRevision ->
                    merged[friend.sharerID] = old.copy(
                        card = friend.card,
                        lastReceivedAt = maxOf(old.lastReceivedAt, friend.lastReceivedAt),
                        nickname = old.nickname ?: friend.nickname,
                    )
            }
        }
        return merged.values.toList()
    }

}
