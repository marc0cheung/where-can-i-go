import SwiftUI

struct WishlistStats {
    let countryCount: Int
    let tripCount: Int
    let continentCount: Int
    let totalDays: Int
    let datedTripCount: Int
    let flags: [String]

    init(trips: [PlannedTrip], countries: [Country]) {
        let codes = Set(trips.map(\.countryCode))
        countryCount = codes.count
        tripCount = trips.count
        continentCount = Set(codes.compactMap { Continent.of($0) }).count
        let durations = trips.filter { $0.durationMode == .dates }.compactMap(\.plannedDayCount)
        totalDays = durations.reduce(0) { total, days in
            let result = total.addingReportingOverflow(days)
            return result.overflow ? Int.max : result.partialValue
        }
        datedTripCount = durations.count
        flags = countries.filter { codes.contains($0.code) }.map(\.flag).sorted()
    }
}

struct WishlistSection: View {
    @Environment(AppState.self) private var appState
    @Binding var pendingDeletion: RecordDeletion?
    var onAddTapped: () -> Void
    var onSelectCountry: (Country) -> Void

    var body: some View {
        let byCountry = appState.plannedTripsByCountry
        let countries = appState.countries
            .filter { byCountry[$0.code] != nil }
            .sorted { $0.localizedName().localizedStandardCompare($1.localizedName()) == .orderedAscending }
        let visitedCodes = appState.visitedCountryCodes

        Button(action: onAddTapped) {
            Label("Add to Wishlist", systemImage: "plus.circle.fill")
                .cardActionLabel()
        }
        .buttonStyle(.plain)
        .cardListRow()

        if countries.isEmpty {
            EmptyStateCard(
                systemImage: "heart.text.clipboard",
                title: "Your wishlist is empty",
                message: "Tap “Add to Wishlist” to save a country you want to visit."
            )
            .cardListRow()
        } else {
            Text("Countries").font(.subheadline.bold()).foregroundStyle(.secondary)
                .cardListRow()
            ForEach(countries) { country in
                let plans = byCountry[country.code] ?? []
                Button {
                    onSelectCountry(country)
                } label: {
                    TravelCountryRow(
                        country: country,
                        tripCount: plans.count,
                        showsVisitedBefore: visitedCodes.contains(country.code)
                    )
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        let ids = Set(plans.map(\.id))
                        pendingDeletion = .plannedTrips(
                            country: country.localizedName(),
                            count: ids.count
                        ) {
                            try appState.removePlannedTrips(ids)
                        }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel(Text("Delete All"))
                    .tint(.red)
                }
                .cardListRow()
            }
        }
    }
}

struct WishlistSummaryCard: View {
    let stats: WishlistStats

    var body: some View {
        TravelCompactCard(
            title: "Wishlist", countryCount: stats.countryCount,
            countryLabel: stats.countryCount == 1 ? "country added" : "countries added",
            tripCount: stats.tripCount,
            tripLabel: stats.tripCount == 1 ? "trip planned" : "trips planned",
            flags: stats.flags, continentCount: stats.continentCount,
            days: stats.tripCount > 0 && stats.datedTripCount == 0
                ? "-" : stats.totalDays.formatted(),
            daysLabel: "Days Planned",
            colors: [Color(red: 0.08, green: 0.34, blue: 0.30),
                     Color(red: 0.08, green: 0.25, blue: 0.34)]
        )
    }
}

enum WishlistFormat {
    static func duration(_ trip: PlannedTrip) -> String {
        switch trip.durationMode {
        case .estimatedDays:
            guard let days = trip.plannedDayCount else { return String(localized: "No duration set") }
            return String(localized: "\(days) estimated days")
        case .dates:
            guard trip.startDate != nil || trip.endDate != nil else { return String(localized: "No duration set") }
            return TravelFormat.dateRange(trip.visitDraft)
        case .notSet:
            return String(localized: "No duration set")
        }
    }
}
