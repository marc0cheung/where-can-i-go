import SwiftUI

enum TravelsSegment: Hashable {
    case been, wishlist
}

struct MyTravelsTab: View {
    @Environment(AppState.self) private var appState

    @State private var showSummary = false
    @State private var showAddTrip = false
    @State private var addTripInitialCountry: Country? = nil
    @State private var countryDetail: Country? = nil
    @State private var segment: TravelsSegment = .been
    @State private var showAddWishlist = false
    @State private var addWishlistInitialCountry: Country?
    @State private var plansCountry: Country?
    @State private var pendingDeletion: RecordDeletion?

    private var visitedGroups: [(country: Country, visits: [Visit])] {
        appState.visitsByCountry.compactMap { code, visits -> (Country, [Visit])? in
            guard let country = appState.country(for: code) else { return nil }
            return (country, visits)
        }
        .sorted { lhs, rhs in
            let l = lhs.1.first?.startDate ?? .distantPast
            let r = rhs.1.first?.startDate ?? .distantPast
            if l == r {
                return lhs.0.localizedName().localizedStandardCompare(rhs.0.localizedName()) == .orderedAscending
            }
            return l > r
        }
    }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Travel view", selection: $segment) {
                    Text("Been").tag(TravelsSegment.been)
                    Text("Wishlist").tag(TravelsSegment.wishlist)
                }
                .pickerStyle(.segmented)

                Text(segment == .wishlist ? "Where I Want to Go" : "Where I've Been")
                    .font(.headline)

                // Compute only the active summary card instead of keeping both live in a ZStack.
                if segment == .wishlist {
                    WishlistSummaryCard(
                        stats: WishlistStats(
                            trips: appState.data.plannedTrips,
                            countries: appState.countries
                        )
                    )
                } else {
                    Button {
                        showSummary = true
                    } label: {
                        TravelSummaryCard(stats: TravelStats(appState: appState))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
            .cardListRow()

            switch segment {
            case .been:
                visitedContent
            case .wishlist:
                WishlistSection(
                    pendingDeletion: $pendingDeletion,
                    onAddTapped: {
                        addWishlistInitialCountry = nil
                        showAddWishlist = true
                    },
                    onSelectCountry: { country in
                        plansCountry = country
                    }
                )
            }
        }
        .cardListStyle()
        .recordDeletionConfirmation($pendingDeletion)
        .sheet(isPresented: $showSummary) {
            TravelSummaryView(stats: TravelStats(appState: appState))
        }
        .sheet(isPresented: $showAddTrip) {
            TripEditorSheet(existingVisit: nil, initialCountry: addTripInitialCountry)
        }
        .sheet(item: $countryDetail) { country in
            CountryTripsSheet(country: country)
        }
        .sheet(isPresented: $showAddWishlist) {
            PlannedTripEditorSheet(existingTrip: nil, initialCountry: addWishlistInitialCountry)
        }
        .sheet(item: $plansCountry) { country in
            CountryPlansSheet(country: country)
        }
        .onChange(of: appState.pendingAddVisitCountryCode) { _, newCode in
            handlePendingVisit(newCode)
        }
        .onChange(of: appState.pendingAddWishlistCountryCode) { _, newCode in
            handlePendingWishlist(newCode)
        }
        .onAppear {
            handlePendingVisit(appState.pendingAddVisitCountryCode)
            handlePendingWishlist(appState.pendingAddWishlistCountryCode)
        }
    }

    private var visitedContent: some View {
        let groups = visitedGroups
        return Group {
            Button {
                addTripInitialCountry = nil
                showAddTrip = true
            } label: {
                Label("Log a Visit", systemImage: "plus.circle.fill")
                    .cardActionLabel()
            }
            .buttonStyle(.plain)
            .cardListRow()

            if groups.isEmpty {
                EmptyStateCard(
                    systemImage: "airplane.departure",
                    title: "No countries logged yet",
                    message: "Tap “Log a Visit” to add a country you’ve been to."
                )
                .cardListRow()
            } else {
                Text("Countries")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                    .cardListRow()

                ForEach(groups, id: \.country.id) { group in
                    Button {
                        countryDetail = group.country
                    } label: {
                        TravelCountryRow(country: group.country, tripCount: group.visits.count)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            let ids = Set(group.visits.map(\.id))
                            pendingDeletion = .visits(
                                country: group.country.localizedName(),
                                count: ids.count
                            ) {
                                try appState.removeVisits(ids)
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

    private func handlePendingVisit(_ code: String?) {
        guard let code, let country = appState.country(for: code) else { return }
        appState.pendingAddVisitCountryCode = nil
        segment = .been
        addTripInitialCountry = country
        showAddTrip = true
    }

    private func handlePendingWishlist(_ code: String?) {
        guard let code else { return }
        appState.pendingAddWishlistCountryCode = nil
        guard let country = appState.country(for: code) else { return }
        segment = .wishlist
        addWishlistInitialCountry = country
        showAddWishlist = true
    }
}
