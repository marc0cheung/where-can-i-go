package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import com.marcocheung.wherecanigo.R
import java.io.File
import java.io.IOException
import java.time.LocalDate
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

private const val DEFAULT_PASSPORT_CODE = "HKG"

/** Port of iOS `AppState`; one instance per process so it survives configuration changes. */
@Stable
class AppState internal constructor(private val context: Context) {
    val appContext: Context get() = context
    var data by mutableStateOf(AppData(DEFAULT_PASSPORT_CODE, emptyList(), emptyList()))
        private set
    var needsPassportSelection by mutableStateOf(false)
        private set
    var bundledUpdatedAt by mutableStateOf<LocalDate?>(null)
        private set
    var countries by mutableStateOf<List<Country>>(emptyList())
        private set
    var countriesByCode by mutableStateOf<Map<String, Country>>(emptyMap())
        private set
    var airlines by mutableStateOf<List<Airline>?>(null)
        private set
    var pendingAddVisaCountryCode by mutableStateOf<String?>(null)
    var pendingAddVisitCountryCode by mutableStateOf<String?>(null)
    var pendingAddWishlistCountryCode by mutableStateOf<String?>(null)
    var pendingReviewWishlistCountryCode by mutableStateOf<String?>(null)
    var loadError by mutableStateOf(false)
        private set
    var dataLoadFailed by mutableStateOf(false)
        private set
    var operationError by mutableStateOf<Int?>(null)
        private set
    var profile by mutableStateOf(UserProfile())
        private set
    internal val friendStore: FriendStore by lazy { FriendStore(context) }
    var incomingTravelCard by mutableStateOf<Uri?>(null)
    internal var pendingIncomingTravelCard by mutableStateOf<Pair<VerifiedTravelCard, String?>?>(null)
    internal var cachedBackupImport: Pair<String, BackupDocument>? = null
    private val pendingAttachmentsLock = Any()
    private val pendingAttachmentsByVisa = mutableMapOf<String, MutableList<String>>()
    internal var pendingAttachmentsVersion by mutableIntStateOf(0)
        private set

    internal fun stashPendingAttachment(visaId: String, fileName: String) {
        synchronized(pendingAttachmentsLock) {
            pendingAttachmentsByVisa.getOrPut(visaId) { mutableListOf() }.add(fileName)
        }
        updateUiState { pendingAttachmentsVersion++ }
    }

    internal fun consumePendingAttachments(visaId: String): List<String> =
        synchronized(pendingAttachmentsLock) {
            pendingAttachmentsByVisa.remove(visaId).orEmpty()
        }

    var profileLoadFailed by mutableStateOf(false)
        private set
    var searchEngine by mutableStateOf(SearchEngine.google)
        private set
    var referenceDate by mutableStateOf(LocalDate.now())
        private set
    @Volatile
    private var countriesLocale: Locale? = null

    private val dataFile = File(context.filesDir, LocalStore.APP_DATA_FILE)
    private val legacyBackupFile = File(context.filesDir, "${LocalStore.APP_DATA_FILE}.bak")
    @Volatile
    private var policyCache: Pair<String, BundledEntryPolicy>? = null
    @Volatile
    private var eligibilityCache: Triple<AppData, LocalDate, ConcurrentHashMap<String, VisaEligibility>>? = null
    internal val storeLock = Any()

    private inline fun updateUiState(crossinline block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block()
        else Snapshot.withMutableSnapshot { block() }
    }

    init {
        loadSavedData()
        loadProfile()
        searchEngine = SearchEngine.entries.firstOrNull { it.name == context.getSharedPreferences("settings", Context.MODE_PRIVATE)
            .getString("searchEngine", null) } ?: SearchEngine.google
        airlines = runCatching { BundledRepository.loadAirlines(context) }
            .onFailure { Log.e("AppState", "Cannot load airline destinations", it) }.getOrNull()
    }

    fun loadSavedData() {
        synchronized(storeLock) {
            try {
                LocalStore.recover(context.filesDir)
                if (!dataFile.exists() && legacyBackupFile.exists()) {
                    if (!legacyBackupFile.renameTo(dataFile)) {
                        writeAtomic(dataFile, legacyBackupFile.readText())
                        if (!legacyBackupFile.delete()) Log.w("AppState", "Cannot remove migrated legacy backup")
                    }
                } else if (dataFile.exists() && legacyBackupFile.exists()) {
                    if (!legacyBackupFile.delete()) Log.w("AppState", "Cannot remove stale legacy backup")
                }
                if (dataFile.exists()) {
                    val loaded = AppData.fromJson(JSONObject(dataFile.readText()))
                    val updatedAt = policy(loaded.passportCode)?.updatedAt
                    updateUiState {
                        data = loaded
                        needsPassportSelection = false
                        bundledUpdatedAt = updatedAt
                        dataLoadFailed = false
                    }
                } else {
                    val bundled = policy(DEFAULT_PASSPORT_CODE) ?: run {
                        updateUiState { dataLoadFailed = true }
                        return
                    }
                    updateUiState {
                        data = AppData(DEFAULT_PASSPORT_CODE, bundled.entries, emptyList())
                        needsPassportSelection = true
                        bundledUpdatedAt = bundled.updatedAt
                        dataLoadFailed = false
                    }
                }
            } catch (failure: Exception) {
                Log.e("AppState", "Cannot read saved data; keeping the file unchanged", failure)
                updateUiState { dataLoadFailed = true }
            }
        }
    }

    fun loadProfile() {
        synchronized(storeLock) {
            try {
                val file = File(context.filesDir, "user_profile.json")
                val loaded = if (file.exists()) UserProfile.fromJson(JSONObject(file.readText())) else UserProfile()
                loaded.photoData?.let { bytes ->
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IOException("Cannot decode profile photo")
                }
                updateUiState {
                    profile = loaded
                    profileLoadFailed = false
                }
            } catch (failure: Exception) {
                updateUiState { profileLoadFailed = true }
                reportError(R.string.profile_load_error, failure)
            }
        }
    }

    fun saveProfile(draft: UserProfile, passportCode: String): Boolean {
        synchronized(storeLock) {
            val blockedError = profileWriteBlockedError()
            if (blockedError != null) {
                updateUiState { operationError = blockedError }
                return false
            }
            val next = nextDataForPassport(data, passportCode) ?: return false
            return commitRestoredData(next, draft.copy(name = draft.name.trim()))
        }
    }

    suspend fun saveProfileAsync(draft: UserProfile, passportCode: String): Boolean {
        val blockedError = profileWriteBlockedError()
        if (blockedError != null) {
            updateUiState { operationError = blockedError }
            return false
        }
        val trimmed = draft.copy(name = draft.name.trim())
        return try {
            val blocked = withContext(NonCancellable + Dispatchers.IO) {
                synchronized(storeLock) {
                    val err = profileWriteBlockedError()
                    if (err != null) return@withContext err
                    val updated = nextDataForPassport(data, passportCode)
                        ?: throw IOException("Cannot load passport policy")
                    val targetPolicy = persistRestoredFiles(updated, trimmed)
                    applyRestoredState(updated, trimmed, targetPolicy)
                    null
                }
            }
            if (blocked != null) {
                updateUiState { operationError = blocked }
                false
            } else true
        } catch (failure: Exception) {
            withContext(NonCancellable + Dispatchers.Main.immediate) {
                reportError(R.string.save_data_error, failure)
                if (File(context.filesDir, "data_transaction.json").exists()) dataLoadFailed = true
            }
            false
        }
    }

    private fun profileWriteBlockedError(): Int? = when {
        dataLoadFailed -> R.string.saved_data_error
        profileLoadFailed -> R.string.profile_load_error
        else -> null
    }

    private fun nextDataForPassport(current: AppData, passportCode: String): AppData? =
        if (passportCode != current.passportCode) {
            val loadedPolicy = policy(passportCode) ?: return null
            current.copy(passportCode = passportCode, defaultVisas = loadedPolicy.entries)
        } else current

    fun chooseSearchEngine(engine: SearchEngine) {
        context.getSharedPreferences("settings", Context.MODE_PRIVATE).edit().putString("searchEngine", engine.name).apply()
        searchEngine = engine
    }

    internal fun persistRestoredFiles(next: AppData, nextProfile: UserProfile): BundledEntryPolicy? {
        LocalStore.commit(context.filesDir, next.toJson(), nextProfile.toJson())
        return policy(next.passportCode)
    }

    internal fun applyRestoredState(next: AppData, nextProfile: UserProfile, bundled: BundledEntryPolicy?) {
        updateUiState {
            data = next
            profile = nextProfile
            bundledUpdatedAt = bundled?.updatedAt
            needsPassportSelection = false
        }
    }

    internal fun markDataLoadFailed() {
        updateUiState { dataLoadFailed = true }
    }

    fun commitRestoredData(next: AppData, nextProfile: UserProfile): Boolean {
        synchronized(storeLock) {
            try {
                val bundled = persistRestoredFiles(next, nextProfile)
                applyRestoredState(next, nextProfile, bundled)
                return true
            } catch (failure: Exception) {
                reportError(R.string.save_data_error, failure)
                if (File(context.filesDir, "data_transaction.json").exists()) markDataLoadFailed()
                return false
            }
        }
    }

    fun ensureCountries(locale: Locale) {
        if (countriesLocale == locale) return
        runCatching { BundledRepository.loadCountries(context, locale) }
            .onSuccess { list ->
                val map = list.associateBy { it.code }
                updateUiState {
                    countries = list
                    countriesByCode = map
                    countriesLocale = locale
                    loadError = false
                }
            }
            .onFailure {
                Log.e("AppState", "Cannot load countries", it)
                updateUiState { loadError = true }
            }
    }

    suspend fun ensureCountriesAsync(locale: Locale) {
        if (countriesLocale == locale) return
        val result = withContext(Dispatchers.IO) {
            runCatching { BundledRepository.loadCountries(context, locale) }
        }
        result
            .onSuccess { list ->
                val map = list.associateBy { it.code }
                updateUiState {
                    countries = list
                    countriesByCode = map
                    countriesLocale = locale
                    loadError = false
                }
            }
            .onFailure {
                Log.e("AppState", "Cannot load countries", it)
                updateUiState { loadError = true }
            }
    }

    fun countryName(code: String, locale: Locale): String =
        countriesByCode[code]?.localizedName(locale) ?: code

    fun refreshReferenceDate() {
        referenceDate = LocalDate.now()
    }

    fun eligibility(code: String): VisaEligibility {
        val current = data
        val date = referenceDate
        val existing = eligibilityCache
        val map = if (existing != null && existing.first === current && existing.second == date) {
            existing.third
        } else {
            ConcurrentHashMap<String, VisaEligibility>().also {
                eligibilityCache = Triple(current, date, it)
            }
        }
        return map.getOrPut(code) {
            val category = current.defaultVisasByCode[code]?.category ?: VisaCategory.VisaRequired
            VisaEligibility.evaluate(code, category, current.personalVisas, date)
        }
    }

    fun completePassportSelection(code: String): Boolean {
        require(code in SupportedPassports)
        val bundled = policy(code) ?: return false
        if (!mutateData { it.copy(passportCode = code, defaultVisas = bundled.entries) }) return false
        updateUiState {
            bundledUpdatedAt = bundled.updatedAt
            needsPassportSelection = false
        }
        return true
    }

    fun addPersonalVisa(visa: PersonalVisa) = mutateData { it.copy(personalVisas = it.personalVisas + visa) }

    fun saveVisit(visit: Visit) = mutateData { it.copy(visits = it.visits.upserting(visit.id, visit.toJson())) }
    internal fun addFlightyVisits(visits: List<Visit>) = mutateData {
        it.copy(visits = JSONArray(it.visits.objects() + visits.map { visit -> visit.toJson() }))
    }
    fun savePlannedTrip(trip: PlannedTrip) =
        mutateData { it.copy(plannedTrips = it.plannedTrips.upserting(trip.id, trip.toJson())) }
    fun removeVisits(ids: Set<String>) = mutateData { it.copy(visits = it.visits.removingIds(ids)) }
    fun removePlans(ids: Set<String>) = mutateData { it.copy(plannedTrips = it.plannedTrips.removingIds(ids)) }
    fun completePlannedTrip(id: String, visit: Visit): Boolean = mutateData { current ->
        if (current.plannedTripRecords.none { it.id == id } || current.visitRecords.any { it.id == id }) {
            updateUiState { operationError = R.string.plan_unavailable }
            return@mutateData null
        }
        current.copy(
            visits = current.visits.upserting(id, visit.copy(id = id).toJson()),
            plannedTrips = current.plannedTrips.removingIds(setOf(id)),
        )
    }

    fun updatePersonalVisa(visa: PersonalVisa): Boolean {
        val updated = mutateData { current ->
            if (current.personalVisas.none { it.id == visa.id }) {
                updateUiState { operationError = R.string.save_data_error }
                return@mutateData null
            }
            current.copy(personalVisas = current.personalVisas.map { if (it.id == visa.id) visa else it })
        }
        if (!updated) return false
        pruneAttachments(visa.id, visa.attachmentFileNames)
        return true
    }

    fun removePersonalVisa(id: String): Boolean {
        if (!mutateData { it.copy(personalVisas = it.personalVisas.filterNot { visa -> visa.id == id }) }) return false
        pruneAttachments(id, emptyList())
        return true
    }

    fun addDefaultVisa(entry: DefaultVisaEntry) = mutateData { current ->
        current.copy(defaultVisas = current.defaultVisas.filterNot { it.countryCode == entry.countryCode } + entry)
    }

    fun removeDefaultVisa(code: String) = mutateData { current ->
        current.copy(defaultVisas = current.defaultVisas.filterNot { it.countryCode == code })
    }

    fun resetDefaultsToBundled(): Boolean {
        val bundled = policy(data.passportCode) ?: return false
        if (!mutateData { it.copy(defaultVisas = bundled.entries) }) return false
        updateUiState { bundledUpdatedAt = bundled.updatedAt }
        return true
    }

    fun saveEntryPolicy(code: String, entry: DefaultVisaEntry?, visa: PersonalVisa?): Boolean {
        val saved = mutateData { current ->
            current.copy(
                defaultVisas = current.defaultVisas.filterNot { it.countryCode == code } + listOfNotNull(entry),
                personalVisas = current.personalVisas.map { if (visa != null && it.id == visa.id) visa else it },
            )
        }
        if (!saved) return false
        visa?.let { pruneAttachments(it.id, it.attachmentFileNames) }
        return true
    }

    fun bundledEntry(code: String): DefaultVisaEntry? =
        policy(data.passportCode)?.entries?.firstOrNull { it.countryCode == code }

    private fun policy(code: String): BundledEntryPolicy? =
        policyCache?.takeIf { it.first == code }?.second
            ?: runCatching { BundledRepository.loadPolicy(context, code) }
                .onFailure { reportError(R.string.entry_data_error, it) }
                .getOrNull()?.also { policyCache = code to it }

    private fun mutateData(transform: (AppData) -> AppData?): Boolean {
        synchronized(storeLock) {
            if (dataLoadFailed) {
                updateUiState { operationError = R.string.saved_data_error }
                return false
            }
            val newData = transform(data) ?: return false
            try {
                writeAtomic(dataFile, newData.toJson().toString(2))
            } catch (failure: Exception) {
                reportError(R.string.save_data_error, failure)
                return false
            }
            updateUiState { data = newData }
            return true
        }
    }

    fun pruneAttachments(visaId: String, retained: List<String>) {
        runCatching { VisaAttachmentStore.prune(context, visaId, retained.toSet()) }
            .onFailure { reportError(R.string.attachment_delete_error, it) }
    }

    fun reportError(message: Int, failure: Throwable) {
        Log.e("AppState", context.getString(message), failure)
        updateUiState { operationError = message }
    }

    fun clearError() {
        operationError = null
    }

    fun searchCountry(name: String) {
        try {
            context.startActivity(Intent(Intent.ACTION_VIEW,
                Uri.parse(searchEngine.url).buildUpon().appendQueryParameter("q", name).build())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (failure: ActivityNotFoundException) {
            reportError(R.string.browser_unavailable, failure)
        }
    }

    companion object {
        @Volatile
        private var instance: AppState? = null

        fun get(context: Context): AppState =
            instance ?: synchronized(this) {
                instance ?: AppState(context.applicationContext).also { instance = it }
            }
    }
}

/** Port of iOS `VisaAttachmentStore`: files live in `files/visa_attachments/<visaID>/`. */
object VisaAttachmentStore {
    private val extensionPattern = Regex("^[A-Za-z0-9]{1,10}$")

    private fun root(context: Context) = File(context.filesDir, "visa_attachments")

    internal fun validateSegment(value: String, label: String): String {
        require(
            value.isNotBlank() &&
                value.length <= 255 &&
                !value.startsWith(".") &&
                !value.contains("..") &&
                value.none { it == '/' || it == '\\' || it.isISOControl() },
        ) { "Invalid $label" }
        return value
    }

    internal fun validateExtension(extension: String): String {
        val clean = extension.lowercase(Locale.ROOT)
        require(extensionPattern.matches(clean)) { "Invalid attachment extension" }
        return clean
    }

    private fun ensureWithin(base: File, target: File): File {
        val basePath = base.canonicalFile.path + File.separator
        val targetPath = target.canonicalFile.path
        require(targetPath.startsWith(basePath)) { "Path escapes attachment storage" }
        return target
    }

    fun folder(context: Context, visaId: String): File {
        val base = root(context)
        return ensureWithin(base, File(base, validateSegment(visaId, "visaId")))
    }

    fun file(context: Context, fileName: String, visaId: String): File {
        val dir = folder(context, visaId)
        return ensureWithin(dir, File(dir, validateSegment(fileName, "fileName")))
    }

    fun save(context: Context, bytes: ByteArray, extension: String, visaId: String): String {
        val folder = folder(context, visaId)
        if (!folder.isDirectory && !folder.mkdirs()) throw IOException("Cannot create attachment folder")
        val name = "${newRecordId()}.${validateExtension(extension)}"
        val file = ensureWithin(folder, File(folder, name))
        try {
            file.writeBytes(bytes)
        } catch (failure: IOException) {
            if (file.exists() && !file.delete()) Log.e("VisaAttachments", "Cannot remove incomplete attachment")
            throw failure
        }
        return name
    }

    fun delete(context: Context, fileName: String, visaId: String) {
        val file = file(context, fileName, visaId)
        if (file.exists() && !file.delete()) throw IOException("Cannot delete attachment")
    }

    fun deleteFolder(context: Context, visaId: String) {
        prune(context, visaId, emptySet())
    }

    fun prune(context: Context, visaId: String, retained: Set<String>) {
        val folder = folder(context, visaId)
        if (!folder.exists()) return
        val files = folder.listFiles() ?: throw IOException("Cannot list attachment folder")
        files.filterNot { it.name in retained }.forEach {
            if (!it.delete()) throw IOException("Cannot delete attachment")
        }
        if (folder.listFiles()?.isEmpty() == true && !folder.delete()) throw IOException("Cannot delete empty attachment folder")
    }
}
