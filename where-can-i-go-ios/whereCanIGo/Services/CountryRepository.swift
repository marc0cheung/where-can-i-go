import Foundation
import OSLog

nonisolated enum CountryRepository {
    static let supportedPassportCodes = ["CHN", "HKG", "MAC", "TWN"]

    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "CountryRepository")
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedCountries: (localeID: String, list: [Country])?
    private nonisolated(unsafe) static var cachedPolicies: [String: BundledEntryPolicy] = [:]

    static func loadAllCountries() throws -> [Country] {
        let locale = Locale.autoupdatingCurrent
        let localeID = locale.identifier
        cacheLock.lock()
        if let cached = cachedCountries, cached.localeID == localeID {
            cacheLock.unlock()
            return cached.list
        }
        cacheLock.unlock()

        guard let url = Bundle.main.url(forResource: "countries", withExtension: "json") else {
            logger.error("countries.json not found in main bundle.")
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try Data(contentsOf: url)
        let list = try JSONDecoder().decode([Country].self, from: data)
        // Schwartzian transform: compute each localized name once instead of inside every comparator call.
        let sorted = list
            .map { (country: $0, name: $0.localizedName(locale: locale)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map(\.country)

        cacheLock.lock()
        cachedCountries = (localeID, sorted)
        cacheLock.unlock()
        return sorted
    }

    /// Loads and caches the bundled policy named `default_visas_<ISO3>.json`.
    /// Returns nil when the file is missing.
    static func loadBundledEntryPolicy(passport code: String) throws -> BundledEntryPolicy? {
        let normalized = code.uppercased()
        cacheLock.lock()
        if let cached = cachedPolicies[normalized] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let resource = "default_visas_\(normalized)"
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
            logger.error("Bundled entry-policy data not found: \(resource, privacy: .public).json")
            return nil
        }
        let data = try Data(contentsOf: url)
        let policy = try JSONDecoder().decode(BundledEntryPolicy.self, from: data)

        cacheLock.lock()
        cachedPolicies[normalized] = policy
        cacheLock.unlock()
        return policy
    }

    static func loadDefaultVisas(passport code: String) throws -> [DefaultVisaEntry] {
        try loadBundledEntryPolicy(passport: code)?.entries ?? []
    }
}
