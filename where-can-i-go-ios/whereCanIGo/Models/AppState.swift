import Foundation
import Observation
import OSLog
import SwiftUI

struct AccessibleCountryCounts: Equatable, Sendable {
    var visaFree: Int = 0
    var visaOnArrival: Int = 0
    var eta: Int = 0
    var myVisa: Int = 0
    var totalAccessible: Int { visaFree + visaOnArrival + myVisa }
}

@MainActor
@Observable
final class AppState {
    var isLoading: Bool = true
    var needsPassportSelection: Bool = false
    var attachmentProtectionError: String?
    var data: AppData = AppData(passportCode: "HKG", defaultVisas: [], personalVisas: []) {
        didSet { rebuildIndices() }
    }
    var countries: [Country] = [] {
        didSet {
            countriesByCode = Dictionary(countries.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
            rebuildIndices()
        }
    }

    // Transient UI state (tracked per-property by @Observable so non-reading views never redraw).
    var selectedCountryCode: String? = nil
    var pendingAddVisaCountryCode: String? = nil
    var pendingAddVisitCountryCode: String? = nil
    var pendingAddWishlistCountryCode: String? = nil
    var diceSpinTarget: String? = nil
    private(set) var visaReferenceDate: Date = Date()
    private var lastVisaTimeZoneID: String = TimeZone.current.identifier
    private(set) var bundledEntryPolicyUpdatedAt: Date?

    // Backup & restore state
    private(set) var isRestoring: Bool = false
    private(set) var dataRevision: Int = 0

    // Precomputed O(1) lookup indices rebuilt only when `data`, `countries`, or calendar day changes.
    private(set) var countriesByCode: [String: Country] = [:]
    private(set) var defaultVisasByCode: [String: DefaultVisaEntry] = [:]
    private(set) var visitedCountryCodes: Set<String> = []
    private(set) var visitsByCountry: [String: [Visit]] = [:]
    private(set) var plannedTripsByCountry: [String: [PlannedTrip]] = [:]
    private(set) var eligibilityByCode: [String: VisaEligibility] = [:]
    private(set) var accessibleCounts: AccessibleCountryCounts = AccessibleCountryCounts()
    /// Incremented every time the indices above are rebuilt. The map uses it to skip
    /// colour diffing when only the selection changed.
    private(set) var indexRevision: Int = 0

    private let store: DataStore
    private nonisolated static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "AppState")

    init(store: DataStore? = nil) {
        self.store = store ?? DataStore()
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        // Kick off one-time attachment protection & stale temp cleanup off the main thread.
        Task.detached(priority: .utility) { [weak self] in
            await VisaAttachmentStore.cleanupStaleRestoreWorkspaces()
            await TravelCardBuilder.cleanupStaleTemporaryFiles()
            do {
                try await VisaAttachmentStore.protectExistingFiles()
            } catch {
                await MainActor.run { [weak self] in
                    self?.attachmentProtectionError = error.localizedDescription
                }
            }
        }

        let loaded = await Self.loadInitialState(store: store)
        self.countries = loaded.countries
        if let saved = loaded.savedData {
            self.data = saved
            self.bundledEntryPolicyUpdatedAt = loaded.policyUpdatedAt
            self.needsPassportSelection = false
        } else {
            self.data = AppData(
                passportCode: "HKG",
                defaultVisas: loaded.hkgDefaults,
                personalVisas: []
            )
            self.bundledEntryPolicyUpdatedAt = loaded.policyUpdatedAt
            self.needsPassportSelection = true
        }
        self.isLoading = false
    }

    @concurrent
    private static func loadInitialState(store: DataStore) async -> (
        countries: [Country],
        savedData: AppData?,
        hkgDefaults: [DefaultVisaEntry],
        policyUpdatedAt: Date?
    ) {
        let countries = (try? CountryRepository.loadAllCountries()) ?? []
        if let saved = try? store.loadAppData() {
            let updatedAt = (try? CountryRepository.loadBundledEntryPolicy(passport: saved.passportCode))?.updatedAt
            return (countries, saved, [], updatedAt)
        }
        let policy = try? CountryRepository.loadBundledEntryPolicy(passport: "HKG")
        return (countries, nil, policy?.entries ?? [], policy?.updatedAt)
    }

    func protectVisaAttachments() {
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                try await VisaAttachmentStore.protectExistingFiles(force: true)
                await MainActor.run { [weak self] in
                    self?.attachmentProtectionError = nil
                }
            } catch {
                Self.logger.error("Unable to protect existing visa attachments: \(error.localizedDescription)")
                await MainActor.run { [weak self] in
                    self?.attachmentProtectionError = error.localizedDescription
                }
            }
        }
    }

    func completePassportSelection(_ code: String) throws {
        var updated = data
        updated.passportCode = code
        let policy = try? CountryRepository.loadBundledEntryPolicy(passport: code)
        updated.defaultVisas = policy?.entries ?? []
        try store.saveAppData(updated)
        bundledEntryPolicyUpdatedAt = policy?.updatedAt
        data = updated
        needsPassportSelection = false
    }

    // MARK: - Indices

    private func rebuildIndices() {
        defaultVisasByCode = Dictionary(
            data.defaultVisas.map { ($0.countryCode, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var groupedVisits: [String: [Visit]] = [:]
        var visited = Set<String>()
        visited.reserveCapacity(data.visits.count)
        for visit in data.visits {
            visited.insert(visit.countryCode)
            groupedVisits[visit.countryCode, default: []].append(visit)
        }
        for key in groupedVisits.keys {
            groupedVisits[key]?.sort { ($0.startDate ?? .distantPast) > ($1.startDate ?? .distantPast) }
        }
        visitedCountryCodes = visited
        visitsByCountry = groupedVisits

        var groupedTrips: [String: [PlannedTrip]] = [:]
        for trip in data.plannedTrips {
            groupedTrips[trip.countryCode, default: []].append(trip)
        }
        for key in groupedTrips.keys {
            groupedTrips[key]?.sort {
                if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
                return $0.createdAt > $1.createdAt
            }
        }
        plannedTripsByCountry = groupedTrips

        let cal = Calendar.current
        let refDate = visaReferenceDate
        var eligMap: [String: VisaEligibility] = [:]
        eligMap.reserveCapacity(countries.count)
        var counts = AccessibleCountryCounts()
        for country in countries {
            let defaultCat = defaultVisasByCode[country.code]?.category ?? .visaRequired
            let elig = VisaEligibility(
                countryCode: country.code,
                defaultCategory: defaultCat,
                personalVisas: data.personalVisas,
                date: refDate,
                calendar: cal
            )
            eligMap[country.code] = elig
            switch elig.category {
            case .visaFree: counts.visaFree += 1
            case .visaOnArrival: counts.visaOnArrival += 1
            case .eta: counts.eta += 1
            case .myVisa: counts.myVisa += 1
            case .visaRequired: break
            }
        }
        eligibilityByCode = eligMap
        accessibleCounts = counts
        indexRevision &+= 1
    }

    // MARK: - Save-first mutations

    private func commit(_ updated: AppData) throws {
        try store.saveAppData(updated)
        data = updated
    }

    func addPersonalVisa(_ visa: PersonalVisa) throws {
        var updated = data
        updated.personalVisas.append(visa)
        try commit(updated)
    }

    func updatePersonalVisa(_ visa: PersonalVisa) throws {
        var updated = data
        guard let index = updated.personalVisas.firstIndex(where: { $0.id == visa.id }) else { return }
        updated.personalVisas[index] = visa
        try commit(updated)
    }

    func removePersonalVisa(_ id: UUID) throws {
        var updated = data
        updated.personalVisas.removeAll { $0.id == id }
        try commit(updated)
        VisaAttachmentStore.deleteFolder(for: id)
    }

    func addDefaultVisa(_ entry: DefaultVisaEntry) throws {
        var updated = data
        updated.defaultVisas.removeAll { $0.countryCode == entry.countryCode }
        updated.defaultVisas.append(entry)
        try commit(updated)
    }

    func removeDefaultVisa(_ code: String) throws {
        var updated = data
        updated.defaultVisas.removeAll { $0.countryCode == code }
        try commit(updated)
    }

    func resetDefaultsToBundled() throws {
        var updated = data
        let policy = try? CountryRepository.loadBundledEntryPolicy(passport: updated.passportCode)
        updated.defaultVisas = policy?.entries ?? []
        try commit(updated)
        bundledEntryPolicyUpdatedAt = policy?.updatedAt
    }

    private func refreshBundledPolicyDate(for passportCode: String) {
        bundledEntryPolicyUpdatedAt = (try? CountryRepository.loadBundledEntryPolicy(passport: passportCode))?.updatedAt
    }

    // MARK: - Visits

    func addVisit(_ visit: Visit) throws {
        var updated = data
        updated.visits.append(visit)
        try commit(updated)
    }

    func addVisits(_ newVisits: [Visit]) throws {
        guard !newVisits.isEmpty else { return }
        var updated = data
        updated.visits.append(contentsOf: newVisits)
        try commit(updated)
    }

    func updateVisit(_ visit: Visit) throws {
        var updated = data
        guard let index = updated.visits.firstIndex(where: { $0.id == visit.id }) else { return }
        updated.visits[index] = visit
        try commit(updated)
    }

    func removeVisit(_ id: UUID) throws {
        var updated = data
        updated.visits.removeAll { $0.id == id }
        try commit(updated)
    }

    func removeVisits(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        var updated = data
        updated.visits.removeAll { ids.contains($0.id) }
        try commit(updated)
    }

    func visits(for code: String) -> [Visit] {
        visitsByCountry[code] ?? []
    }

    // MARK: - Planned Trips (Wishlist)

    func plannedTrips(for code: String) -> [PlannedTrip] {
        plannedTripsByCountry[code] ?? []
    }

    func addPlannedTrip(_ trip: PlannedTrip) throws {
        var updated = data
        updated.plannedTrips.append(trip)
        try commit(updated)
    }

    func updatePlannedTrip(_ trip: PlannedTrip) throws {
        var updated = data
        guard let index = updated.plannedTrips.firstIndex(where: { $0.id == trip.id }) else {
            throw PlannedTripError.notFound
        }
        updated.plannedTrips[index] = trip
        try commit(updated)
    }

    func removePlannedTrip(_ id: UUID) throws {
        var updated = data
        guard updated.plannedTrips.contains(where: { $0.id == id }) else { throw PlannedTripError.notFound }
        updated.plannedTrips.removeAll { $0.id == id }
        try commit(updated)
    }

    func removePlannedTrips(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty else { return }
        var updated = data
        updated.plannedTrips.removeAll { ids.contains($0.id) }
        try commit(updated)
    }

    func completePlannedTrip(_ id: UUID, with visit: Visit) throws {
        var updated = data
        try updated.completePlannedTrip(id, with: visit)
        try commit(updated)
    }

    // MARK: - Backup & Restore

    func bundledDefaultVisas(for passportCode: String) -> [DefaultVisaEntry] {
        (try? CountryRepository.loadDefaultVisas(passport: passportCode)) ?? []
    }

    func exportSnapshot() -> AppData {
        data
    }

    func beginRestore() throws {
        guard !isRestoring else { throw UserDataRestoreError.restoreInProgress }
        isRestoring = true
    }

    func endRestore() {
        isRestoring = false
    }

    @discardableResult
    func commitRestoredData(_ restored: AppData) throws -> Set<UUID> {
        var candidate = restored

        guard let passport = ISO3Code.normalized(candidate.passportCode) else {
            throw UserDataRestoreError.invalidPassportCode(candidate.passportCode)
        }
        candidate.passportCode = passport

        do {
            try store.saveAppData(candidate)
        } catch {
            throw UserDataRestoreError.persistenceFailed(underlying: error)
        }

        let removedVisaIDs = Set(data.personalVisas.map(\.id))
            .subtracting(candidate.personalVisas.map(\.id))

        selectedCountryCode = nil
        pendingAddVisaCountryCode = nil
        pendingAddVisitCountryCode = nil
        pendingAddWishlistCountryCode = nil
        diceSpinTarget = nil

        visaReferenceDate = Date()
        lastVisaTimeZoneID = TimeZone.current.identifier
        data = candidate
        refreshBundledPolicyDate(for: passport)
        needsPassportSelection = false
        dataRevision &+= 1

        return removedVisaIDs
    }

    // MARK: - Helpers

    func visaCategory(for code: String) -> VisaCategory {
        if let cached = eligibilityByCode[code] {
            return cached.category
        }
        return visaEligibility(for: code).category
    }

    func visaEligibility(for code: String, on date: Date? = nil) -> VisaEligibility {
        if date == nil, let cached = eligibilityByCode[code] {
            return cached
        }
        return VisaEligibility(
            countryCode: code,
            defaultCategory: defaultVisasByCode[code]?.category ?? .visaRequired,
            personalVisas: data.personalVisas,
            date: date ?? visaReferenceDate
        )
    }

    func refreshVisaValidity() {
        let now = Date()
        let currentTimeZoneID = TimeZone.current.identifier
        let dayChanged = !Calendar.current.isDate(visaReferenceDate, inSameDayAs: now)
        let timeZoneChanged = currentTimeZoneID != lastVisaTimeZoneID
        guard dayChanged || timeZoneChanged else { return }
        visaReferenceDate = now
        lastVisaTimeZoneID = currentTimeZoneID
        rebuildIndices()
    }

    func country(for code: String) -> Country? {
        countriesByCode[code]
    }

    // MARK: - Selection

    func selectCountry(code: String?) {
        withAnimation(.countrySelection) {
            selectedCountryCode = code
        }
    }
}
