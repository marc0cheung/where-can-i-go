import Foundation
import Observation

/// Cached, `@Observable` view model for `FlightyImportView`.
/// Eliminates all O(N² × V) recomputation inside SwiftUI `body`, runs airport catalog loading
/// and stay reconstruction off `@MainActor`, and preserves user edits across unknown-airport overrides.
@MainActor
@Observable
final class FlightyImportViewModel {
    enum GroupingMode: String, CaseIterable, Identifiable {
        case byCountry
        case timeline
        var id: String { rawValue }
    }

    struct CountryGroup: Identifiable {
        let countryCode: String
        let stays: [FlightyStayItem]
        var id: String { countryCode }

        var totalDays: Int {
            stays.reduce(0) { $0 + $1.dayCount }
        }
    }

    let parsedLog: FlightyParsedLog
    private var airports: [String: AirportInfo] = [:]
    private(set) var airportOverrides: [String: String] = [:]
    private(set) var stays: [FlightyStayItem] = []
    private(set) var unknownAirports: [FlightyUnknownAirport] = []
    private(set) var frequentCountryCodes: [String] = []
    private var visitIndex: ExistingVisitIndex = ExistingVisitIndex(visits: [])
    private var countriesByCode: [String: Country] = [:]
    private var passportCode: String = ""

    var excludedBaseCountries: Set<String> = [] { didSet { recomputeDerived() } }
    var manualSelection: [UUID: Bool] = [:] { didSet { recomputeDerived() } }
    var transitPolicy: FlightyTransitPolicy = .skip { didSet { recomputeDerived() } }
    var granularity: FlightyImportGranularity = .allTrips { didSet { recomputeDerived() } }
    var groupingMode: GroupingMode = .byCountry
    var isLoading = true
    var errorMessage: String?

    // Cached derived state (recomputed once per mutation, O(1) read in `body`)
    private(set) var nonBaseStays: [FlightyStayItem] = []
    private(set) var peersByCountry: [String: [FlightyStayItem]] = [:]
    private(set) var activeStays: [FlightyStayItem] = []
    private(set) var activeStaysNewestFirst: [FlightyStayItem] = []
    private(set) var countryGroups: [CountryGroup] = []
    private(set) var skippedEntries: [(stay: FlightyStayItem, reason: FlightySkipReason)] = []
    private(set) var selectedStays: [FlightyStayItem] = []
    private(set) var selectedIDSet: Set<UUID> = []
    private(set) var newCountriesCount: Int = 0
    private(set) var visitedCountryCodes: Set<String> = []
    private(set) var suggestedBaseCountries: [String] = []

    init(parsedLog: FlightyParsedLog) {
        self.parsedLog = parsedLog
    }

    func initialize(appState: AppState) async {
        self.countriesByCode = appState.countriesByCode
        self.passportCode = appState.data.passportCode
        self.visitIndex = ExistingVisitIndex(visits: appState.data.visits)
        self.visitedCountryCodes = visitIndex.visitedCountryCodes

        do {
            let catalog = try await AirportRepository.loadCatalog()
            self.airports = catalog
            let analysis = await Self.runAnalysis(
                flights: parsedLog.flights,
                airports: catalog,
                overrides: airportOverrides
            )
            self.stays = analysis.stays
            self.unknownAirports = analysis.unknownAirports
            self.frequentCountryCodes = analysis.frequentCountryCodes
            if let primary = analysis.detectedPrimaryBase {
                self.excludedBaseCountries = [primary]
            } else if !passportCode.isEmpty {
                self.excludedBaseCountries = [passportCode]
            }
            recomputeDerived()
            self.isLoading = false
        } catch {
            self.isLoading = false
            self.errorMessage = FlightyImportError.airportCatalogUnavailable.localizedDescription
        }
    }

    @concurrent
    private static func runAnalysis(
        flights: [FlightyFlight],
        airports: [String: AirportInfo],
        overrides: [String: String]
    ) async -> FlightyImportEngine.Analysis {
        FlightyImportEngine.analyze(flights: flights, airports: airports, airportOverrides: overrides)
    }

    func assignAirport(_ iata: String, to countryCode: String) async {
        // Snapshot prior edits & manual selections keyed by flight-set signature so unaffected stays keep them.
        var editsByKey: [String: FlightyStayItem] = [:]
        var selectionByKey: [String: Bool] = [:]
        for stay in stays {
            let key = staySignature(stay)
            editsByKey[key] = stay
            if let manual = manualSelection[stay.id] {
                selectionByKey[key] = manual
            }
        }

        airportOverrides[iata] = countryCode
        let analysis = await Self.runAnalysis(
            flights: parsedLog.flights,
            airports: airports,
            overrides: airportOverrides
        )

        var restoredStays: [FlightyStayItem] = []
        restoredStays.reserveCapacity(analysis.stays.count)
        var restoredSelections: [UUID: Bool] = [:]

        for var stay in analysis.stays {
            let key = staySignature(stay)
            if let old = editsByKey[key] {
                stay.customLocation = old.customLocation
                stay.purpose = old.purpose
                stay.userOverrodePurpose = old.userOverrodePurpose
                stay.notes = old.notes
            }
            if let oldSel = selectionByKey[key] {
                restoredSelections[stay.id] = oldSel
            }
            restoredStays.append(stay)
        }

        stays = restoredStays
        unknownAirports = analysis.unknownAirports
        frequentCountryCodes = analysis.frequentCountryCodes
        manualSelection = restoredSelections
        recomputeDerived()
    }

    private func staySignature(_ stay: FlightyStayItem) -> String {
        stay.flights.map(\.stableKey).sorted().joined(separator: ";")
    }

    func updateStay(_ updated: FlightyStayItem) {
        guard let idx = stays.firstIndex(where: { $0.id == updated.id }) else { return }
        stays[idx] = updated
        recomputeDerived()
    }

    func splitStay(_ stay: FlightyStayItem) {
        guard let idx = stays.firstIndex(where: { $0.id == stay.id }) else { return }
        let pieces = FlightyImportEngine.split(stay, airports: airports, overrides: airportOverrides)
        let wasSelected = selectedIDSet.contains(stay.id)
        stays.replaceSubrange(idx...idx, with: pieces)
        manualSelection.removeValue(forKey: stay.id)
        for piece in pieces {
            manualSelection[piece.id] = wasSelected
        }
        recomputeDerived()
    }

    func mergeStays(_ first: FlightyStayItem, _ second: FlightyStayItem) {
        guard first.countryCode == second.countryCode,
              let firstIdx = stays.firstIndex(where: { $0.id == first.id }),
              let secondIdx = stays.firstIndex(where: { $0.id == second.id }),
              firstIdx != secondIdx else { return }
        let merged = FlightyImportEngine.merge(first, second)
        let insertIdx = min(firstIdx, secondIdx)
        stays.removeAll { $0.id == first.id || $0.id == second.id }
        stays.insert(merged, at: min(insertIdx, stays.count))
        manualSelection.removeValue(forKey: first.id)
        manualSelection.removeValue(forKey: second.id)
        manualSelection[merged.id] = true
        recomputeDerived()
    }

    func toggleSelection(for stayID: UUID) {
        let currentlySelected = selectedIDSet.contains(stayID)
        manualSelection[stayID] = !currentlySelected
    }

    func setGroupSelection(_ group: CountryGroup, selected: Bool) {
        for stay in group.stays {
            manualSelection[stay.id] = selected
        }
    }

    func isSelected(_ stayID: UUID) -> Bool {
        selectedIDSet.contains(stayID)
    }

    func peers(for stay: FlightyStayItem) -> [FlightyStayItem] {
        (peersByCountry[stay.countryCode] ?? []).filter { $0.id != stay.id }
    }

    func countryDisplayName(_ code: String) -> String {
        countriesByCode[code]?.localizedName() ?? code
    }

    func countryFlag(_ code: String) -> String {
        countriesByCode[code]?.flag ?? "🌍"
    }

    func makeVisitsToImport() -> [Visit] {
        selectedStays
            .sorted { $0.startDay < $1.startDay }
            .map { $0.toVisit(transitPolicy: transitPolicy) }
    }

    // MARK: - Single-pass O(N) recomputation

    private func recomputeDerived() {
        let nonBase = stays.filter { !excludedBaseCountries.contains($0.countryCode) }
        nonBaseStays = nonBase
        peersByCountry = Dictionary(grouping: nonBase, by: \.countryCode)

        // Compute representative stay per new country once (O(N) instead of O(N²)).
        var repIDs = Set<UUID>()
        if granularity == .newCountriesOnly {
            var latestByCountry: [String: FlightyStayItem] = [:]
            for stay in nonBase {
                guard !visitedCountryCodes.contains(stay.countryCode) else { continue }
                if stay.isShortTransit && transitPolicy == .skip { continue }
                if let existing = latestByCountry[stay.countryCode] {
                    if stay.startDay >= existing.startDay {
                        latestByCountry[stay.countryCode] = stay
                    }
                } else {
                    latestByCountry[stay.countryCode] = stay
                }
            }
            repIDs = Set(latestByCountry.values.map(\.id))
        }

        var active: [FlightyStayItem] = []
        var skipped: [(stay: FlightyStayItem, reason: FlightySkipReason)] = []
        var selected: [FlightyStayItem] = []
        var selectedIDs = Set<UUID>()

        for stay in nonBase {
            let reason: FlightySkipReason?
            if stay.isShortTransit && transitPolicy == .skip {
                reason = .transit(minutes: stay.transitMinutes)
            } else if visitIndex.overlaps(stay) {
                reason = .alreadyLogged
            } else if granularity == .newCountriesOnly && !repIDs.contains(stay.id) {
                reason = .alreadyVisitedCountry
            } else {
                reason = nil
            }

            let isSel = manualSelection[stay.id] ?? (reason == nil)
            if isSel {
                selected.append(stay)
                selectedIDs.insert(stay.id)
            }
            if reason == nil || manualSelection[stay.id] == true {
                active.append(stay)
            } else if let reason {
                skipped.append((stay, reason))
            }
        }

        let sortedActive = active.sorted { lhs, rhs in
            if lhs.startDay != rhs.startDay { return lhs.startDay > rhs.startDay }
            return lhs.endDay > rhs.endDay
        }
        activeStays = active
        activeStaysNewestFirst = sortedActive
        skippedEntries = skipped.sorted { $0.stay.startDay > $1.stay.startDay }
        selectedStays = selected
        selectedIDSet = selectedIDs
        newCountriesCount = Set(selected.map(\.countryCode)).subtracting(visitedCountryCodes).count

        let grouped = Dictionary(grouping: sortedActive, by: \.countryCode)
        countryGroups = grouped
            .map { CountryGroup(countryCode: $0.key, stays: $0.value) }
            .sorted { lhs, rhs in
                let lMax = lhs.stays.first?.startDay ?? FlightyDay(year: 0, month: 1, day: 1)
                let rMax = rhs.stays.first?.startDay ?? FlightyDay(year: 0, month: 1, day: 1)
                if lMax != rMax { return lMax > rMax }
                return countryDisplayName(lhs.countryCode)
                    .localizedStandardCompare(countryDisplayName(rhs.countryCode)) == .orderedAscending
            }

        var suggestions: [String] = []
        if !passportCode.isEmpty, !excludedBaseCountries.contains(passportCode) {
            suggestions.append(passportCode)
        }
        for code in frequentCountryCodes where !excludedBaseCountries.contains(code) && !suggestions.contains(code) {
            suggestions.append(code)
            if suggestions.count >= 3 { break }
        }
        suggestedBaseCountries = suggestions
    }
}
