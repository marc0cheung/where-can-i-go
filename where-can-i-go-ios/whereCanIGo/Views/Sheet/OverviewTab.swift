import SwiftUI

struct OverviewTab: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelSheetLayoutState) private var panelSheetLayoutState
    var onLocate: (String) -> Void
    private static let expandStatsThreshold: CGFloat = 410
    private static let collapseStatsThreshold: CGFloat = 355

    @State private var search: String = ""
    @State private var isCompactHeight = false
    @State private var didMeasureHeight = false
    @State private var statViewportWidth: CGFloat = 0
    @State private var statsScrollPosition = ScrollPosition(edge: .leading)
    @State private var countryBeingEdited: Country?
    @State private var wishlistCountry: Country?
    @State private var plansCountry: Country?
    @State private var confirmReset = false
    @State private var selectedCategories: Set<VisaCategory> = []
    @State private var selectedContinents: Set<Continent> = []
    @State private var selectedVisitStatus: OverviewVisitStatus? = nil
    @State private var errorMessage: String?

    private var usesCompactStats: Bool {
        panelSheetLayoutState?.compactStatsOverride ?? isCompactHeight
    }

    var body: some View {
        let counts = appState.accessibleCounts
        let countries = filteredCountries
        let plannedCodes = Set(appState.plannedTripsByCountry.keys)

        List {
            VStack(spacing: 16) {
                ScrollView(.horizontal, showsIndicators: false) {
                    StatCardsLayout(
                        isCompact: usesCompactStats,
                        viewportWidth: statViewportWidth
                    ) {
                        categoryStat(value: counts.visaFree, label: "Visa Free", category: .visaFree)
                            .zIndex(1)
                        categoryStat(value: counts.visaOnArrival, label: "Visa on Arrival", category: .visaOnArrival)
                            .zIndex(1)
                        categoryStat(value: counts.eta, label: "ETA", category: .eta)
                            .zIndex(1)
                        categoryStat(value: counts.myVisa, label: "My Visas", category: .myVisa)
                            .zIndex(0)
                        accessibleStat(total: counts.totalAccessible)
                            .zIndex(0)
                    }
                }
                .scrollPosition($statsScrollPosition)
                .scrollDisabled(!usesCompactStats)
                .clipped()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    if abs(width - statViewportWidth) > 0.5 {
                        statViewportWidth = width
                    }
                }
                .onChange(of: usesCompactStats) { _, compact in
                    if !compact {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.08)) {
                            statsScrollPosition.scrollTo(edge: .leading)
                        }
                    }
                }

                CapsuleSearchField(text: $search)
                    .padding(.horizontal)

                filterControls

                if hasActiveFilters || !search.isEmpty {
                    Text("Countries: \(countries.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }
            }
            .padding(.vertical, 4)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            ForEach(countries) { country in
                let hasPlans = plannedCodes.contains(country.code)
                let eligibility = appState.visaEligibility(for: country.code)
                let defaultEntry = appState.defaultVisasByCode[country.code]
                let issuerName = eligibility.sourceVisa.flatMap { visa -> String? in
                    visa.coverage == .schengenArea
                        ? (appState.country(for: visa.countryCode)?.localizedName() ?? visa.countryCode)
                        : nil
                }
                Button {
                    countryBeingEdited = country
                } label: {
                    CountryRow(
                        country: country,
                        eligibility: eligibility,
                        defaultEntry: defaultEntry,
                        schengenIssuerName: issuerName,
                        referenceDate: appState.visaReferenceDate
                    )
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        onLocate(country.code)
                    } label: {
                        Image(systemName: "location")
                    }
                    .accessibilityLabel(Text("Locate"))
                    .tint(.blue)

                    Button {
                        if hasPlans {
                            plansCountry = country
                        } else {
                            wishlistCountry = country
                        }
                    } label: {
                        Image(systemName: hasPlans ? "heart.fill" : "heart")
                            .environment(\.symbolVariants, .none)
                    }
                    .accessibilityLabel(hasPlans ? Text("View Plans") : Text("Add to Wishlist"))
                    .tint(.teal)
                }
                .cardListRow()
            }

            if countries.isEmpty {
                ContentUnavailableView {
                    Label("No Matching Countries", systemImage: "magnifyingglass")
                } actions: {
                    Button {
                        search = ""
                        clearFilters()
                    } label: {
                        Label("Clear Search and Filters", systemImage: "arrow.counterclockwise")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.regular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                }
                .fixedSize(horizontal: false, vertical: true)
                .cardListRow()
            }

            if search.isEmpty && !hasActiveFilters {
                BundledPolicyUpdatedNote(updatedAt: appState.bundledEntryPolicyUpdatedAt, style: .centered)
                    .cardListRow()

                Button {
                    confirmReset = true
                } label: {
                    Text("RESET TO DEFAULT DATA")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .padding(.top, 8)
                .confirmationDialog(
                    "Reset to bundled defaults? Your custom edits will be lost.",
                    isPresented: $confirmReset,
                    titleVisibility: .visible
                ) {
                    Button("Reset", role: .destructive) {
                        do {
                            try appState.resetDefaultsToBundled()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
                .buttonStyle(.plain)
                .cardListRow()
            }
        }
        .cardListStyle()
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            guard panelSheetLayoutState == nil else { return }
            if !didMeasureHeight {
                didMeasureHeight = true
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isCompactHeight = height < Self.expandStatsThreshold
                }
            } else if isCompactHeight && height >= Self.expandStatsThreshold {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.08)) {
                    isCompactHeight = false
                }
            } else if !isCompactHeight && height <= Self.collapseStatsThreshold {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.08)) {
                    isCompactHeight = true
                }
            }
        }
        .sheet(item: $countryBeingEdited) { country in
            EntryPolicySheet(
                country: country,
                existingEntry: appState.defaultVisasByCode[country.code],
                existingPersonalVisa: appState.data.personalVisas.first { $0.countryCode == country.code }
            )
        }
        .sheet(item: $wishlistCountry) { country in
            PlannedTripEditorSheet(existingTrip: nil, initialCountry: country)
        }
        .sheet(item: $plansCountry) { country in
            CountryPlansSheet(country: country)
        }
        .optionalErrorAlert($errorMessage, title: "Couldn't Reset Data")
    }

    private var hasActiveFilters: Bool {
        !selectedCategories.isEmpty || !selectedContinents.isEmpty || selectedVisitStatus != nil
    }

    /// Matches `AccessibleCountryCounts.totalAccessible` 1:1 (excludes `.eta` and `.visaRequired`).
    private var accessibleCategories: Set<VisaCategory> {
        [.visaFree, .visaOnArrival, .myVisa]
    }

    private var visitFilterTitle: LocalizedStringKey {
        switch selectedVisitStatus {
        case nil: "Visited?"
        case .visited: "Visited"
        case .notVisited: "Not Visited"
        }
    }

    private var filterControls: some View {
        HStack(spacing: hasActiveFilters ? 6 : 10) {
            Menu {
                Toggle("All Entry Requirements", isOn: allSelectionBinding($selectedCategories))
                Divider()
                ForEach(VisaCategory.allCases, id: \.self) { category in
                    Toggle(
                        category == .myVisa ? String(localized: "My Visas") : category.localizedDisplayName,
                        isOn: setMembershipBinding($selectedCategories, element: category)
                    )
                }
            } label: {
                filterLabel("Entry", systemImage: "doc.text", count: selectedCategories.count, isActive: !selectedCategories.isEmpty)
            }
            .accessibilityLabel("Entry Requirement")
            .frame(maxWidth: .infinity)
            .accessibilityValue(selectedCategories.isEmpty ? String(localized: "All Entry Requirements") : selectedCategories.sorted { $0.rawValue < $1.rawValue }.map(\.localizedDisplayName).joined(separator: ", "))
            .tint(selectedCategories.isEmpty ? Color.primary : Color.accentColor)

            Menu {
                Toggle("All Continents", isOn: allSelectionBinding($selectedContinents))
                Divider()
                ForEach(Continent.allCases, id: \.self) { continent in
                    Toggle(continent.localizedTitle, isOn: setMembershipBinding($selectedContinents, element: continent))
                }
            } label: {
                filterLabel("Continent", systemImage: "globe", count: selectedContinents.count, isActive: !selectedContinents.isEmpty)
            }
            .frame(maxWidth: .infinity)
            .accessibilityValue(selectedContinents.isEmpty ? String(localized: "All Continents") : selectedContinents.sorted { $0.rawValue < $1.rawValue }.map(\.localizedTitle).joined(separator: ", "))
            .tint(selectedContinents.isEmpty ? Color.primary : Color.accentColor)

            Menu {
                Picker("Visited Status", selection: $selectedVisitStatus) {
                    Text("All Visit Statuses").tag(nil as OverviewVisitStatus?)
                    Divider()
                    ForEach(OverviewVisitStatus.allCases, id: \.self) { visitStatus in
                        Text(visitStatus.localizedTitle).tag(Optional(visitStatus))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                filterLabel(visitFilterTitle, systemImage: "mappin.and.ellipse", count: 0, isActive: selectedVisitStatus != nil)
            }
            .accessibilityLabel("Visited Status")
            .frame(maxWidth: .infinity)
            .accessibilityValue(selectedVisitStatus?.localizedTitle ?? String(localized: "All Visit Statuses"))
            .tint(selectedVisitStatus == nil ? Color.primary : Color.accentColor)

            if hasActiveFilters {
                Button(action: clearFilters) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .background(Color(.tertiarySystemFill), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Clear Filters")
                .help("Clear Filters")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .buttonStyle(.plain)
        .menuActionDismissBehavior(.disabled)
        .padding(.horizontal)
        .padding(.vertical, 4)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: hasActiveFilters)
    }

    private func filterLabel(_ title: LocalizedStringKey, systemImage: String, count: Int, isActive: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                Text(title)
                if count > 0 {
                    Text(count, format: .number)
                        .monospacedDigit()
                        .transition(.identity)
                }
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .fixedSize()

            HStack(spacing: 3) {
                Image(systemName: systemImage)
                    .fixedSize()
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if count > 0 {
                    Text(count, format: .number)
                        .monospacedDigit()
                        .fixedSize()
                        .transition(.identity)
                }
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .fixedSize()
            }
        }
        .transaction { $0.animation = nil }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isActive ? Color.accentColor.opacity(0.12) : .clear, in: Capsule())
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Capsule())
    }

    private func allSelectionBinding<Value: Hashable>(_ selection: Binding<Set<Value>>) -> Binding<Bool> {
        Binding(
            get: { selection.wrappedValue.isEmpty },
            set: { _ in selection.wrappedValue.removeAll() }
        )
    }

    private func categoryStat(value: Int, label: LocalizedStringResource, category: VisaCategory) -> some View {
        let selection = setMembershipBinding($selectedCategories, element: category)
        return Button {
            selection.wrappedValue.toggle()
        } label: {
            StatCard(value: value, label: label, color: category.color, isSelected: selection.wrappedValue)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.wrappedValue ? .isSelected : [])
    }

    private func accessibleStat(total: Int) -> some View {
        let isSelected = selectedCategories == accessibleCategories
        return Button {
            selectedCategories = isSelected ? [] : accessibleCategories
        } label: {
            StatCard(value: total, label: "Total Accessible", color: .primary, isSelected: isSelected, isNeutral: true)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func clearFilters() {
        selectedCategories.removeAll()
        selectedContinents.removeAll()
        selectedVisitStatus = nil
    }

    private var filteredCountries: [Country] {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let visitedCodes = appState.visitedCountryCodes
        return appState.countries.filter { country in
            let matchesSearch = trimmed.isEmpty ||
                country.localizedName().localizedCaseInsensitiveContains(trimmed) ||
                country.name.localizedCaseInsensitiveContains(trimmed) ||
                country.code.localizedCaseInsensitiveContains(trimmed)
            let matchesCategory = selectedCategories.isEmpty ||
                selectedCategories.contains(appState.visaCategory(for: country.code))
            let continent = Continent.of(country.code)
            let matchesContinent = selectedContinents.isEmpty ||
                continent.map { selectedContinents.contains($0) } == true
            let visitStatus: OverviewVisitStatus = visitedCodes.contains(country.code) ? .visited : .notVisited
            let matchesVisitStatus = selectedVisitStatus == nil || selectedVisitStatus == visitStatus
            return matchesSearch && matchesCategory && matchesContinent && matchesVisitStatus
        }
    }
}

private enum OverviewVisitStatus: String, CaseIterable {
    case visited
    case notVisited

    var localizedTitle: String {
        switch self {
        case .visited: String(localized: "Visited")
        case .notVisited: String(localized: "Not Visited")
        }
    }
}

private struct StatCardsLayout: Layout {
    var isCompact: Bool
    var viewportWidth: CGFloat
    var horizontalPadding: CGFloat = 16
    var spacing: CGFloat = 10
    var compactCardWidth: CGFloat = 152
    var verticalPadding: CGFloat = 4

    private func measuredRowHeight(subviews: Subviews, innerWidth: CGFloat) -> CGFloat {
        let sampleWidth = min(compactCardWidth, max(80, (innerWidth - spacing * 2) / 3))
        let proposal = ProposedViewSize(width: sampleWidth, height: nil)
        let maxHeight = subviews.reduce(CGFloat(0)) { current, subview in
            max(current, subview.sizeThatFits(proposal).height)
        }
        return max(88, maxHeight)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = viewportWidth > 0 ? viewportWidth : (proposal.width ?? 393)
        let innerWidth = max(1, w - horizontalPadding * 2)
        let rowH = measuredRowHeight(subviews: subviews, innerWidth: innerWidth)
        if isCompact {
            let count = CGFloat(subviews.count)
            let gaps = CGFloat(max(0, subviews.count - 1)) * spacing
            return CGSize(
                width: horizontalPadding * 2 + count * compactCardWidth + gaps,
                height: rowH + verticalPadding * 2
            )
        }
        return CGSize(
            width: w,
            height: rowH * 2 + spacing + verticalPadding * 2
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = viewportWidth > 0 ? viewportWidth : bounds.width
        let innerWidth = max(1, w - horizontalPadding * 2)
        let rowH = measuredRowHeight(subviews: subviews, innerWidth: innerWidth)
        let y0 = bounds.minY + verticalPadding

        if isCompact {
            let cardProposal = ProposedViewSize(width: compactCardWidth, height: rowH)
            for (index, subview) in subviews.enumerated() {
                let x = bounds.minX + horizontalPadding + CGFloat(index) * (compactCardWidth + spacing)
                subview.place(at: CGPoint(x: x, y: y0), anchor: .topLeading, proposal: cardProposal)
            }
        } else {
            let w3 = (innerWidth - spacing * 2) / 3
            let w2 = (innerWidth - spacing) / 2
            let row1Proposal = ProposedViewSize(width: w3, height: rowH)
            let row2Proposal = ProposedViewSize(width: w2, height: rowH)
            for (index, subview) in subviews.enumerated() {
                if index < 3 {
                    let x = bounds.minX + horizontalPadding + CGFloat(index) * (w3 + spacing)
                    subview.place(at: CGPoint(x: x, y: y0), anchor: .topLeading, proposal: row1Proposal)
                } else {
                    let col = index - 3
                    let x = bounds.minX + horizontalPadding + CGFloat(col) * (w2 + spacing)
                    subview.place(at: CGPoint(x: x, y: y0 + rowH + spacing), anchor: .topLeading, proposal: row2Proposal)
                }
            }
        }
    }
}

private struct StatCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let value: Int
    let label: LocalizedStringResource
    let color: Color
    var isSelected = false
    var isNeutral = false

    private var borderColor: Color {
        if isNeutral {
            return isSelected ? .primary : Color(.label).opacity(colorScheme == .dark ? 0.42 : 0.35)
        }
        return colorScheme == .dark ? color.mix(with: .white, by: 0.22) : color
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 4) {
            Text(value, format: .number)
                .font(.largeTitle.bold())
                .monospacedDigit()
            Text(String(localized: label).uppercased(with: .current))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 16)
        .background(.thinMaterial, in: shape)
        .background(
            isSelected
                ? (isNeutral ? Color.primary.opacity(0.10) : color.opacity(colorScheme == .dark ? 0.24 : 0.16))
                : (isNeutral ? Color(.tertiarySystemFill).opacity(0.45) : color.opacity(colorScheme == .dark ? 0.12 : 0.07)),
            in: shape
        )
        .overlay(
            shape.strokeBorder(borderColor, lineWidth: isSelected ? 2.2 : 1.25)
        )
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(borderColor)
                    .padding(6)
            }
        }
    }
}

/// Value-prop driven row: never subscribes to `AppState`, so rows redraw only when their own data changes.
private struct CountryRow: View {
    let country: Country
    let eligibility: VisaEligibility
    let defaultEntry: DefaultVisaEntry?
    let schengenIssuerName: String?
    let referenceDate: Date

    private var subtitleText: String {
        let hasRemark = defaultEntry?.remark?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let remarkIndicator = hasRemark ? " - \(String(localized: "see remark"))" : ""
        if let visa = eligibility.sourceVisa {
            let expiry = String(localized: "Expires \(visa.expiryDate.formatted(date: .abbreviated, time: .omitted))")
            let visaLabel: String
            if let schengenIssuerName {
                visaLabel = String(localized: "Schengen visa · Issued by \(schengenIssuerName)")
            } else {
                visaLabel = visa.visaType
            }
            return "\(visaLabel) · \(visa.duration) · \(expiry)\(remarkIndicator)"
        }
        if let entry = defaultEntry {
            let duration = entry.duration.flatMap { $0.isEmpty ? nil : " – \($0)" } ?? ""
            return "\(entry.category.localizedDisplayName)\(duration)\(remarkIndicator)"
        }
        return String(localized: "Visa Required")
    }

    var body: some View {
        HStack(spacing: 12) {
            CountryFlag(country: country)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: country.localizedName())
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: subtitleText)
                    .font(.caption)
                    .foregroundStyle(eligibility.sourceVisa?.expiryReminderColor(referenceDate: referenceDate) ?? .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Circle().fill(eligibility.category.color).frame(width: 10, height: 10)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.22), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct CountryFlag: View {
    let country: Country

    var body: some View {
        Group {
            if country.flag.isEmpty {
                Image(systemName: "flag.fill")
                    .foregroundStyle(.secondary)
            } else {
                Text(country.flag)
            }
        }
        .font(.title3)
        .frame(width: 24)
        .accessibilityHidden(true)
    }
}
