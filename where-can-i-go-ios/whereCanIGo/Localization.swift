import Foundation

/// Caches ICU localized region names per locale identifier so sorting and filtering avoid repeated lookups.
nonisolated final class CountryNameCache: @unchecked Sendable {
    static let shared = CountryNameCache()

    private let lock = NSLock()
    private var cachedLocaleID: String = ""
    private var namesByISO2: [String: String] = [:]

    func name(for country: Country, locale: Locale = .autoupdatingCurrent) -> String {
        let localeID = locale.identifier
        let upperISO2 = country.iso2.uppercased()

        lock.lock()
        if cachedLocaleID != localeID {
            cachedLocaleID = localeID
            namesByISO2.removeAll(keepingCapacity: true)
        }
        if let cached = namesByISO2[upperISO2] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved: String
        if upperISO2 == "CN", let override = Self.chinaName(for: locale) {
            resolved = override
        } else {
            resolved = locale.localizedString(forRegionCode: upperISO2) ?? country.name
        }

        lock.lock()
        if cachedLocaleID == localeID {
            namesByISO2[upperISO2] = resolved
        }
        lock.unlock()
        return resolved
    }

    private static func chinaName(for locale: Locale) -> String? {
        let language = locale.language
        switch language.languageCode?.identifier {
        case "zh":
            if let script = language.script?.identifier {
                return script == "Hant" ? "中國" : "中国"
            }
            switch language.region?.identifier ?? locale.region?.identifier {
            case "TW", "HK", "MO": return "中國"
            default: return "中国"
            }
        case "en":
            return "China"
        default:
            return nil
        }
    }
}

extension Country {
    nonisolated func localizedName(locale: Locale = .autoupdatingCurrent) -> String {
        CountryNameCache.shared.name(for: self, locale: locale)
    }
}

extension VisaCategory {
    var localizedDisplayName: String {
        switch self {
        case .visaFree: String(localized: "Visa Free")
        case .visaOnArrival: String(localized: "Visa on Arrival")
        case .eta: String(localized: "ETA")
        case .myVisa: String(localized: "My Visa")
        case .visaRequired: String(localized: "Visa Required")
        }
    }
}

extension VisitPurpose {
    var localizedDisplayName: String {
        switch self {
        case .leisure: String(localized: "Leisure")
        case .business: String(localized: "Business")
        case .family: String(localized: "Family")
        case .study: String(localized: "Study")
        case .transit: String(localized: "Transit")
        case .other: String(localized: "Other")
        }
    }
}