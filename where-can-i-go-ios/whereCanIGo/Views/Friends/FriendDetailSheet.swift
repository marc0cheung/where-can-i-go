import SwiftUI

/// Read-only view of a friend's last received card.
struct FriendDetailSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(FriendStore.self) private var friendStore
    @Environment(\.dismiss) private var dismiss

    let friendID: String

    @State private var segment: TravelsSegment = .been
    @State private var summaryStats: TravelStats?
    @State private var path: [FriendCountryRoute] = []
    @State private var editingNickname = false
    @State private var nicknameDraft = ""
    @State private var showSafetyCode = false
    @State private var confirmRemove = false
    @State private var errorMessage: String?

    private var friend: Friend? { friendStore.friend(id: friendID) }

    var body: some View {
        let friend = self.friend
        NavigationStack(path: $path) {
            Group {
                if let friend {
                    content(friend)
                } else {
                    ContentUnavailableView("Friend Removed", systemImage: "person.crop.circle.badge.xmark")
                }
            }
            .navigationTitle(Text(verbatim: friend?.name ?? ""))
            .centeredNavigationTitle(verbatim: friend?.name ?? "")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if friend != nil { menu }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(for: FriendCountryRoute.self) { route in
                if let friend {
                    FriendCountryRecordsView(card: friend.card, route: route)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: friendStore.friend(id: friendID) == nil) { _, removed in
            if removed { path.removeAll() }
        }
        .sheet(item: Binding(
            get: { summaryStats.map { SummaryBox(stats: $0, friendName: friend?.name ?? "") } },
            set: { if $0 == nil { summaryStats = nil } }
        )) { box in
            TravelSummaryView(stats: box.stats, title: "Where \(box.friendName) has Been", allowsSharing: false)
        }
        .alert("Nickname", isPresented: $editingNickname) {
            TextField("Nickname", text: $nicknameDraft)
            Button("Save") { run { try friendStore.setNickname(nicknameDraft, for: friendID) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only you see this name. New cards from this friend keep it.")
        }
        .alert("Safety Code", isPresented: $showSafetyCode) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Compare this code with the one in your friend's Sharing settings. Matching codes mean the cards came from their device.\n\n\(friend?.safetyCode ?? "")")
        }
        .confirmationDialog("Remove \(friend?.name ?? "")?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove Friend", role: .destructive) {
                run {
                    try friendStore.remove(id: friendID)
                    dismiss()
                }
            }
        } message: {
            Text("This deletes their card from this device. Your friend isn't notified, and they keep any card you shared.")
        }
        .optionalErrorAlert($errorMessage, title: "Couldn't Save")
    }

    private struct SummaryBox: Identifiable {
        let id = UUID()
        let stats: TravelStats
        let friendName: String
    }

    private var menu: some View {
        Menu {
            Button {
                nicknameDraft = friend?.nickname ?? ""
                editingNickname = true
            } label: {
                Label("Set Nickname", systemImage: "pencil")
            }
            Button {
                showSafetyCode = true
            } label: {
                Label("Show Safety Code", systemImage: "checkmark.shield")
            }
            Button(role: .destructive) {
                confirmRemove = true
            } label: {
                Label("Remove Friend", systemImage: "person.badge.minus")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(Text("More"))
    }

    private func content(_ friend: Friend) -> some View {
        List {
            VStack(alignment: .leading, spacing: 16) {
                FriendHeader(
                    photoData: friend.card.photo,
                    title: friend.name,
                    subtitle: TravelCardText.lastReceived(friend.lastReceivedAt),
                    caption: friend.nickname == nil ? nil
                        : String(localized: "Shared as \(friend.card.displayName)"))

                Picker("Travel view", selection: $segment) {
                    Text("Been").tag(TravelsSegment.been)
                    Text("Wishlist").tag(TravelsSegment.wishlist)
                }
                .pickerStyle(.segmented)
            }
            .padding(.vertical, 8)
            .cardListRow()

            if segment == .wishlist {
                wishlistContent(friend.card)
            } else {
                beenContent(friend)
            }
        }
        .cardListStyle()
    }

    @ViewBuilder
    private func beenContent(_ friend: Friend) -> some View {
        let card = friend.card
        if let visits = card.been {
            if visits.isEmpty {
                EmptyStateCard(
                    systemImage: "airplane.departure",
                    title: "No trips on this card",
                    message: "\(card.displayName) shares Been records and hasn't logged any yet."
                )
                .cardListRow()
            } else {
                let stats = TravelStats(
                    records: visits.map {
                        TravelStats.Record(countryCode: $0.countryCode, days: $0.dayCount, startDate: $0.start)
                    },
                    countries: appState.countries)
                Button {
                    summaryStats = stats
                } label: {
                    TravelSummaryCard(stats: stats)
                        .frame(minHeight: 200)
                }
                .buttonStyle(.plain)
                .cardListRow()
                countryRows(codes: visits.map(\.countryCode), wishlist: false)
            }
        } else {
            EmptyStateCard(
                systemImage: "eye.slash",
                title: "Been not shared",
                message: "\(card.displayName) didn't include Been records in this card."
            )
            .cardListRow()
        }
    }

    @ViewBuilder
    private func wishlistContent(_ card: TravelCardPayload) -> some View {
        if let plans = card.wishlist {
            if plans.isEmpty {
                EmptyStateCard(
                    systemImage: "heart.text.clipboard",
                    title: "No trips on this card",
                    message: "\(card.displayName) shares the Wishlist and hasn't added any trips yet."
                )
                .cardListRow()
            } else {
                WishlistSummaryCard(stats: WishlistStats(trips: plans.map(\.plannedTrip),
                                                         countries: appState.countries))
                    .frame(minHeight: 200)
                    .cardListRow()
                countryRows(codes: plans.map(\.countryCode), wishlist: true)
            }
        } else {
            EmptyStateCard(
                systemImage: "eye.slash",
                title: "Wishlist not shared",
                message: "\(card.displayName) didn't include the Wishlist in this card."
            )
            .cardListRow()
        }
    }

    @ViewBuilder
    private func countryRows(codes: [String], wishlist: Bool) -> some View {
        let counts = Dictionary(codes.map { ($0, 1) }, uniquingKeysWith: +)
        let countries = counts.keys
            .compactMap { code in appState.country(for: code).map { ($0, $0.localizedName()) } }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
            .map(\.0)
        let visitedCodes: Set<String> = wishlist ? appState.visitedCountryCodes : []
        Text("Countries")
            .font(.subheadline.bold())
            .foregroundStyle(.secondary)
            .cardListRow()
        ForEach(countries) { country in
            Button {
                path.append(FriendCountryRoute(countryCode: country.code, wishlist: wishlist))
            } label: {
                TravelCountryRow(
                    country: country,
                    tripCount: counts[country.code] ?? 0,
                    showsVisitedBefore: visitedCodes.contains(country.code))
            }
            .buttonStyle(.plain)
            .cardListRow()
        }
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { errorMessage = error.localizedDescription }
    }
}

struct FriendCountryRoute: Hashable {
    let countryCode: String
    let wishlist: Bool
}

private struct FriendCountryRecordsView: View {
    @Environment(AppState.self) private var appState
    let card: TravelCardPayload
    let route: FriendCountryRoute

    private var country: Country? { appState.country(for: route.countryCode) }
    private var countryName: String { country?.localizedName() ?? route.countryCode }

    private var rows: [RecordRow] {
        if route.wishlist {
            return (card.wishlist ?? []).filter { $0.countryCode == route.countryCode }
                .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
                .map { plan in
                    RecordRow(location: plan.location, purpose: plan.purposeValue,
                              detail: plan.start != nil || plan.end != nil
                              ? TravelFormat.dateRange(start: plan.start, end: plan.end)
                              : plan.days.map { String(localized: "\($0) estimated days") })
                }
        }
        return (card.been ?? []).filter { $0.countryCode == route.countryCode }
            .sorted { ($0.start ?? .distantPast) > ($1.start ?? .distantPast) }
            .map { visit in
                RecordRow(location: visit.location, purpose: visit.purposeValue,
                          detail: visit.start != nil || visit.end != nil
                          ? TravelFormat.dateRange(start: visit.start, end: visit.end)
                          : visit.dayCount.map { day in
                              day == 1 ? String(localized: "1 day") : String(localized: "\(day) days")
                          })
            }
    }

    var body: some View {
        let rows = self.rows
        List {
            HStack(spacing: 14) {
                Text(country?.flag ?? "")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: countryName).font(.title3.bold())
                    Text(TravelCardText.count(rows.count, wishlist: route.wishlist))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 8)
            .cardListRow()

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                recordRow(row).cardListRow()
            }
        }
        .cardListStyle()
        .navigationTitle(Text(verbatim: countryName))
        .navigationBarTitleDisplayMode(.inline)
    }

    private struct RecordRow {
        let location: String?
        let purpose: VisitPurpose?
        let detail: String?
    }

    private func recordRow(_ row: RecordRow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: row.purpose?.systemImage ?? (route.wishlist ? "heart" : "mappin.and.ellipse"))
                .foregroundStyle(row.purpose?.color ?? .secondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: row.location ?? countryName).font(.subheadline.weight(.semibold))
                if let detail = row.detail {
                    Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
                }
                if let purpose = row.purpose {
                    Text(purpose.localizedDisplayName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(purpose.color)
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
