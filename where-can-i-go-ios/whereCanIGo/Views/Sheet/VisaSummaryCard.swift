import SwiftUI

enum VisaStatus: Int, Comparable {
    case expiringSoon = 0
    case active = 1
    case upcoming = 2
    case expired = 3

    static func < (lhs: VisaStatus, rhs: VisaStatus) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    static func status(
        for visa: PersonalVisa,
        on referenceDate: Date,
        calendar: Calendar = .current
    ) -> VisaStatus {
        let today = calendar.startOfDay(for: referenceDate)
        let expiry = calendar.startOfDay(for: visa.expiryDate)
        if expiry < today {
            return .expired
        }
        if let effectiveDate = visa.effectiveDate,
           calendar.startOfDay(for: effectiveDate) > today {
            return .upcoming
        }
        let daysUntilExpiry = calendar.dateComponents([.day], from: today, to: expiry).day ?? .max
        return daysUntilExpiry <= 30 ? .expiringSoon : .active
    }

    var localizedLabel: LocalizedStringKey {
        switch self {
        case .expiringSoon: "Expiring"
        case .active: "Active"
        case .upcoming: "Upcoming"
        case .expired: "Expired"
        }
    }

    var badgeColor: Color {
        switch self {
        case .expiringSoon: .orange
        case .active: .green
        case .upcoming: .blue
        case .expired: .red
        }
    }
}

struct VisaSummaryStats {
    let activeCount: Int
    let coveredCountryCount: Int
    let expiringSoonCount: Int
    let totalCount: Int
    let flags: [String]

    init(
        visas: [PersonalVisa],
        countries: [Country],
        referenceDate: Date,
        calendar: Calendar = .current
    ) {
        var active = 0
        var expiring = 0
        var coveredCodes = Set<String>()
        var issuingCodes = Set<String>()

        for visa in visas {
            issuingCodes.insert(visa.countryCode)
            let status = VisaStatus.status(for: visa, on: referenceDate, calendar: calendar)
            if status == .active || status == .expiringSoon {
                active += 1
                if status == .expiringSoon {
                    expiring += 1
                }
                if visa.coverage == .schengenArea {
                    coveredCodes.formUnion(VisaCoverage.schengenCountryCodes)
                } else {
                    coveredCodes.insert(visa.countryCode)
                }
            }
        }

        activeCount = active
        expiringSoonCount = expiring
        coveredCountryCount = coveredCodes.count
        totalCount = visas.count
        flags = countries
            .filter { issuingCodes.contains($0.code) && !$0.flag.isEmpty }
            .map(\.flag)
            .sorted()
    }

    /// Smart sort: Expiring → Active → Upcoming → Expired.
    /// Within `.expired`, most recently expired comes first; otherwise soonest expiry first.
    static func sorted(
        _ visas: [PersonalVisa],
        on referenceDate: Date,
        calendar: Calendar = .current
    ) -> [PersonalVisa] {
        let decorated = visas.map { visa in
            (
                visa: visa,
                status: VisaStatus.status(for: visa, on: referenceDate, calendar: calendar),
                expiryDay: calendar.startOfDay(for: visa.expiryDate)
            )
        }
        return decorated.sorted { lhs, rhs in
            if lhs.status != rhs.status {
                return lhs.status < rhs.status
            }
            if lhs.expiryDay != rhs.expiryDay {
                return lhs.status == .expired
                    ? lhs.expiryDay > rhs.expiryDay
                    : lhs.expiryDay < rhs.expiryDay
            }
            if lhs.visa.countryCode != rhs.visa.countryCode {
                return lhs.visa.countryCode < rhs.visa.countryCode
            }
            return lhs.visa.id.uuidString < rhs.visa.id.uuidString
        }
        .map(\.visa)
    }
}

struct VisaSummaryCard: View {
    let stats: VisaSummaryStats

    var body: some View {
        TravelCompactCard(
            title: "My Visas",
            countryCount: stats.activeCount,
            countryLabel: stats.activeCount == 1 ? "active visa" : "active visas",
            tripCount: stats.coveredCountryCount,
            tripLabel: stats.coveredCountryCount == 1 ? "country covered" : "countries covered",
            flags: stats.flags,
            continentCount: stats.expiringSoonCount,
            leftMiniLabel: "Expiring Soon",
            days: stats.totalCount.formatted(),
            daysLabel: "Total Visas",
            showsChevron: false,
            colors: [
                Color(red: 0.12, green: 0.24, blue: 0.46),
                Color(red: 0.16, green: 0.40, blue: 0.44)
            ]
        )
    }
}
