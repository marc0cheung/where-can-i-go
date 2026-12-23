import SwiftUI

struct FlightyImportView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: FlightyImportViewModel
    var onImported: (() -> Void)? = nil

    @State private var showSkipped = false
    @State private var showBaseCountryPicker = false
    @State private var pendingBaseCountry: Country?
    @State private var resolvingAirport: FlightyUnknownAirport?
    @State private var editingStay: FlightyStayItem?
    @State private var didInitialize = false

    private static let transitDurationFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.allowedUnits = [.hour, .minute]
        return f
    }()

    init(parsedLog: FlightyParsedLog, onImported: (() -> Void)? = nil) {
        _viewModel = State(initialValue: FlightyImportViewModel(parsedLog: parsedLog))
        self.onImported = onImported
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading {
                    ProgressView("import.reading")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Form {
                        summarySection
                        baseCountriesSection
                        rulesSection
                        if !viewModel.unknownAirports.isEmpty {
                            unknownAirportsSection
                        }
                        tripsSection
                        if !viewModel.skippedEntries.isEmpty {
                            skippedSection
                        }
                    }
                }
            }
            .navigationTitle("flighty.title")
            .centeredNavigationTitle("flighty.title")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        commitImport()
                    } label: {
                        if viewModel.selectedStays.isEmpty {
                            Text("flighty.import.action")
                        } else {
                            Text(String(
                                format: String(localized: "flighty.import.actionCount"),
                                locale: .current,
                                viewModel.selectedStays.count
                            ))
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(viewModel.selectedStays.isEmpty || viewModel.isLoading)
                }
            }
            .sheet(isPresented: $showBaseCountryPicker) {
                CountryPickerSheet(selected: $pendingBaseCountry)
            }
            .onChange(of: pendingBaseCountry) { _, picked in
                guard let picked else { return }
                withAnimation(.snappy) {
                    _ = viewModel.excludedBaseCountries.insert(picked.code)
                }
                pendingBaseCountry = nil
            }
            .sheet(item: $resolvingAirport) { unknown in
                CountryPickerSheet(selected: Binding(
                    get: { nil },
                    set: { picked in
                        guard let picked else { return }
                        Task { await viewModel.assignAirport(unknown.iata, to: picked.code) }
                    }
                ))
            }
            .sheet(item: $editingStay) { stay in
                FlightyStayEditorSheet(
                    stay: stay,
                    sameCountryPeers: viewModel.peers(for: stay),
                    onSave: { updated in viewModel.updateStay(updated) },
                    onSplit: stay.canSplitFlights ? { viewModel.splitStay(stay) } : nil,
                    onMerge: { other in viewModel.mergeStays(stay, other) }
                )
            }
            .optionalErrorAlert($viewModel.errorMessage, title: "import.error.title")
            .task {
                guard !didInitialize else { return }
                didInitialize = true
                await viewModel.initialize(appState: appState)
            }
        }
    }

    // MARK: - Sections

    private var summarySection: some View {
        Section {
            HStack(spacing: 0) {
                statColumn(
                    value: viewModel.parsedLog.flights.count.formatted(),
                    label: "flighty.summary.flights"
                )
                Divider().frame(height: 32)
                statColumn(
                    value: viewModel.selectedStays.count.formatted(),
                    label: "flighty.summary.trips"
                )
                Divider().frame(height: 32)
                statColumn(
                    value: "+\(viewModel.newCountriesCount.formatted())",
                    label: "flighty.summary.newCountries",
                    tint: viewModel.newCountriesCount > 0 ? .accentColor : .primary
                )
            }
            .padding(.vertical, 4)
        } footer: {
            if let note = ignoredRowsFootnote {
                Text(verbatim: note)
            }
        }
    }

    private var baseCountriesSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                baseCountryChips
                    .padding(.vertical, 2)
            }
        } header: {
            Text("flighty.base.header")
        } footer: {
            Text("flighty.base.footer")
        }
    }

    private var baseCountryChips: some View {
        let sortedExcluded = viewModel.excludedBaseCountries.sorted { lhs, rhs in
            viewModel.countryDisplayName(lhs)
                .localizedStandardCompare(viewModel.countryDisplayName(rhs)) == .orderedAscending
        }
        return HStack(spacing: 8) {
            ForEach(sortedExcluded, id: \.self) { code in
                excludedChipButton(code: code)
            }
            ForEach(viewModel.suggestedBaseCountries, id: \.self) { code in
                suggestionChipButton(code: code)
            }
            addBaseCountryButton
        }
    }

    private func excludedChipButton(code: String) -> some View {
        let name = viewModel.countryDisplayName(code)
        return Button {
            withAnimation(.snappy) { _ = viewModel.excludedBaseCountries.remove(code) }
        } label: {
            HStack(spacing: 6) {
                Text(viewModel.countryFlag(code)).accessibilityHidden(true)
                Text(verbatim: name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Image(systemName: "xmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.accentColor.opacity(0.14), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityHint(Text("flighty.base.removeHint"))
    }

    private func suggestionChipButton(code: String) -> some View {
        let name = viewModel.countryDisplayName(code)
        return Button {
            withAnimation(.snappy) { _ = viewModel.excludedBaseCountries.insert(code) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(viewModel.countryFlag(code)).accessibilityHidden(true)
                Text(verbatim: name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityHint(Text("flighty.base.addHint"))
    }

    private var addBaseCountryButton: some View {
        Button {
            showBaseCountryPicker = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text("flighty.base.add")
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.tertiarySystemFill), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var rulesSection: some View {
        Section("flighty.rules.header") {
            Picker("flighty.transit.label", selection: $viewModel.transitPolicy) {
                Text("flighty.transit.skip").tag(FlightyTransitPolicy.skip)
                Text("flighty.transit.include").tag(FlightyTransitPolicy.includeAsTransit)
            }
            Picker("flighty.granularity.label", selection: $viewModel.granularity) {
                Text("flighty.granularity.allTrips").tag(FlightyImportGranularity.allTrips)
                Text("flighty.granularity.newCountries").tag(FlightyImportGranularity.newCountriesOnly)
            }
        }
    }

    private var unknownAirportsSection: some View {
        Section {
            ForEach(viewModel.unknownAirports) { item in
                Button {
                    resolvingAirport = item
                } label: {
                    HStack(spacing: 12) {
                        Text(verbatim: item.iata)
                            .font(.subheadline.monospaced().weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(.orange)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.sampleRoute)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Text(String(
                                format: String(localized: "flighty.unknown.flightCount"),
                                locale: .current,
                                item.flightCount
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("flighty.unknown.assign")
                            .font(.subheadline)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Label("flighty.unknown.header", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        } footer: {
            Text("flighty.unknown.footer")
        }
    }

    private var tripsSection: some View {
        Section {
            if viewModel.activeStays.isEmpty {
                Text("flighty.trips.empty")
                    .foregroundStyle(.secondary)
            } else if viewModel.groupingMode == .byCountry {
                ForEach(viewModel.countryGroups) { group in
                    countryGroupHeader(group)
                    ForEach(group.stays) { stay in
                        stayRow(stay, showCountryTitle: false, skipReason: nil)
                            .padding(.leading, 8)
                    }
                }
            } else {
                ForEach(viewModel.activeStaysNewestFirst) { stay in
                    stayRow(stay, showCountryTitle: true, skipReason: nil)
                }
            }
        } header: {
            HStack {
                Text("flighty.trips.header")
                Spacer()
                if !viewModel.activeStays.isEmpty {
                    Picker("flighty.viewMode", selection: $viewModel.groupingMode) {
                        Text("flighty.viewMode.byCountry").tag(FlightyImportViewModel.GroupingMode.byCountry)
                        Text("flighty.viewMode.timeline").tag(FlightyImportViewModel.GroupingMode.timeline)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .fixedSize()
                }
            }
            .textCase(nil)
        } footer: {
            if !viewModel.activeStays.isEmpty {
                Text("flighty.trips.footer")
            }
        }
    }

    private var skippedSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showSkipped) {
                ForEach(viewModel.skippedEntries, id: \.stay.id) { entry in
                    stayRow(entry.stay, showCountryTitle: true, skipReason: entry.reason)
                }
            } label: {
                HStack {
                    Text("flighty.skipped.header")
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(viewModel.skippedEntries.count.formatted())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } footer: {
            Text("flighty.skipped.footer")
        }
    }

    // MARK: - Row Builders

    private func countryGroupHeader(_ group: FlightyImportViewModel.CountryGroup) -> some View {
        let allChecked = group.stays.allSatisfy { viewModel.isSelected($0.id) }
        let isNewCountry = !viewModel.visitedCountryCodes.contains(group.countryCode)

        return HStack(spacing: 10) {
            Button {
                withAnimation(.snappy) {
                    viewModel.setGroupSelection(group, selected: !allChecked)
                }
            } label: {
                Image(systemName: allChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(allChecked ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: viewModel.countryDisplayName(group.countryCode)))
            .accessibilityValue(allChecked ? Text("Selected") : Text("Not selected"))

            Text(viewModel.countryFlag(group.countryCode))
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: viewModel.countryDisplayName(group.countryCode))
                        .font(.subheadline.weight(.semibold))
                    if isNewCountry { newCountryBadge }
                }
                Text(String(
                    format: String(localized: "flighty.group.subtitle"),
                    locale: .current,
                    group.stays.count,
                    group.totalDays
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private func stayRow(_ stay: FlightyStayItem, showCountryTitle: Bool, skipReason: FlightySkipReason?) -> some View {
        let checked = viewModel.isSelected(stay.id)
        let effectivePurpose = stay.effectivePurpose(transitPolicy: viewModel.transitPolicy)
        let isNewCountry = !viewModel.visitedCountryCodes.contains(stay.countryCode)
        let peers = viewModel.peers(for: stay)

        return HStack(spacing: 6) {
            Button {
                withAnimation(.snappy) { viewModel.toggleSelection(for: stay.id) }
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? Color.accentColor : .secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "\(viewModel.countryDisplayName(stay.countryCode)), \(dateRangeLabel(for: stay))"))
            .accessibilityValue(checked ? Text("Selected") : Text("Not selected"))

            Button {
                editingStay = stay
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        if showCountryTitle {
                            HStack(spacing: 6) {
                                Text(viewModel.countryFlag(stay.countryCode)).accessibilityHidden(true)
                                Text(verbatim: viewModel.countryDisplayName(stay.countryCode))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if isNewCountry { newCountryBadge }
                            }
                        }

                        HStack(spacing: 6) {
                            Text(verbatim: dateRangeLabel(for: stay))
                                .font(showCountryTitle ? .caption : .subheadline)
                                .foregroundStyle(showCountryTitle ? .secondary : .primary)

                            Text(String(
                                format: String(localized: "flighty.stay.daysShort"),
                                locale: .current,
                                stay.dayCount
                            ))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.secondary)

                            if effectivePurpose != .leisure {
                                HStack(spacing: 3) {
                                    Image(systemName: effectivePurpose.systemImage)
                                    Text(effectivePurpose.localizedDisplayName)
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(effectivePurpose.color)
                            }
                        }

                        if !stay.locationText.isEmpty {
                            Text(verbatim: stay.locationText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        if let skipReason {
                            Text(verbatim: skipReasonLabel(skipReason))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        } else if stay.isOpenJaw {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text("flighty.openJaw.badge")
                            }
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                        }
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .opacity(checked ? 1.0 : 0.68)
        .contextMenu {
            Button {
                editingStay = stay
            } label: {
                Label("flighty.action.edit", systemImage: "pencil")
            }

            if stay.canSplitFlights {
                Button {
                    withAnimation(.snappy) { viewModel.splitStay(stay) }
                } label: {
                    Label("flighty.action.split", systemImage: "arrow.branch")
                }
            }

            if !peers.isEmpty {
                Menu {
                    ForEach(peers) { peer in
                        Button(dateRangeLabel(for: peer)) {
                            withAnimation(.snappy) { viewModel.mergeStays(stay, peer) }
                        }
                    }
                } label: {
                    Label("flighty.action.mergeWith", systemImage: "arrow.triangle.merge")
                }
            }
        }
    }

    private var newCountryBadge: some View {
        Text("flighty.badge.new")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .foregroundStyle(Color.accentColor)
    }

    private func statColumn(value: String, label: LocalizedStringKey, tint: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var ignoredRowsFootnote: String? {
        var parts: [String] = []
        if viewModel.parsedLog.futureSkipped > 0 {
            parts.append(String(
                format: String(localized: "flighty.ignored.future"),
                locale: .current,
                viewModel.parsedLog.futureSkipped
            ))
        }
        if viewModel.parsedLog.canceledSkipped > 0 {
            parts.append(String(
                format: String(localized: "flighty.ignored.canceled"),
                locale: .current,
                viewModel.parsedLog.canceledSkipped
            ))
        }
        if viewModel.parsedLog.duplicatesSkipped > 0 {
            parts.append(String(
                format: String(localized: "flighty.ignored.duplicates"),
                locale: .current,
                viewModel.parsedLog.duplicatesSkipped
            ))
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    private func commitImport() {
        let toCreate = viewModel.makeVisitsToImport()
        guard !toCreate.isEmpty else { return }
        do {
            try appState.addVisits(toCreate)
            onImported?()
            dismiss()
        } catch {
            viewModel.errorMessage = error.localizedDescription
        }
    }

    private func dateRangeLabel(for stay: FlightyStayItem) -> String {
        let start = stay.startDay.toDate()
        let end = stay.endDay.toDate()
        if stay.startDay == stay.endDay {
            return start.formatted(date: .abbreviated, time: .omitted)
        }
        return TravelFormat.dateRange(start: start, end: end)
    }

    private func skipReasonLabel(_ reason: FlightySkipReason) -> String {
        switch reason {
        case .transit(let minutes):
            if let minutes {
                let text = Self.transitDurationFormatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes)m"
                return String(
                    format: String(localized: "flighty.skip.transitDuration"),
                    locale: .current,
                    text
                )
            }
            return String(localized: "flighty.skip.transit")
        case .alreadyLogged:
            return String(localized: "flighty.skip.alreadyLogged")
        case .alreadyVisitedCountry:
            return String(localized: "flighty.skip.alreadyVisited")
        }
    }
}
