import SwiftUI

struct FlightyStayEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let stay: FlightyStayItem
    let sameCountryPeers: [FlightyStayItem]
    let onSave: (FlightyStayItem) -> Void
    let onSplit: (() -> Void)?
    let onMerge: (FlightyStayItem) -> Void

    @State private var country: Country?
    @State private var location: String
    @State private var purpose: VisitPurpose
    @State private var didChangePurpose = false
    @State private var startDate: Date?
    @State private var endDate: Date?
    @State private var notes: String
    @State private var showCountryPicker = false

    init(
        stay: FlightyStayItem,
        sameCountryPeers: [FlightyStayItem],
        onSave: @escaping (FlightyStayItem) -> Void,
        onSplit: (() -> Void)?,
        onMerge: @escaping (FlightyStayItem) -> Void
    ) {
        self.stay = stay
        self.sameCountryPeers = sameCountryPeers
        self.onSave = onSave
        self.onSplit = onSplit
        self.onMerge = onMerge
        _location = State(initialValue: stay.locationText)
        _purpose = State(initialValue: stay.purpose)
        _startDate = State(initialValue: stay.startDay.toDate())
        _endDate = State(initialValue: stay.endDay.toDate())
        _notes = State(initialValue: stay.notes)
    }

    private var canSave: Bool {
        guard let startDate, let endDate else { return false }
        return startDate <= endDate
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CountryPickerRow(country: country, placeholder: "Select a country") {
                        showCountryPicker = true
                    }
                } header: {
                    FormSectionLabel("COUNTRY")
                }

                Section {
                    TextField("States / Province / City / Place", text: $location)
                } header: {
                    FormSectionLabel("LOCATION (OPTIONAL)")
                }

                Section {
                    VisitPurposePicker(selection: Binding(
                        get: { purpose },
                        set: { newValue in
                            purpose = newValue
                            didChangePurpose = true
                        }
                    ))
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    FormSectionLabel("PURPOSE")
                }

                Section {
                    DateInputRow(
                        title: "Start date",
                        clearLabel: "Clear start date",
                        date: $startDate,
                        range: Date.distantPast...(endDate ?? Date.distantFuture)
                    )
                    DateInputRow(
                        title: "End date",
                        clearLabel: "Clear end date",
                        date: $endDate,
                        range: (startDate ?? Date.distantPast)...Date.distantFuture,
                        preferredDate: startDate
                    )
                } header: {
                    FormSectionLabel("DATES")
                } footer: {
                    if startDate == nil || endDate == nil {
                        Text("Both start and end dates are required.")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    FormSectionLabel("NOTES")
                }

                if !stay.flights.isEmpty {
                    Section {
                        ForEach(stay.flights) { flight in
                            HStack {
                                Text(verbatim: flightLabel(flight))
                                    .font(.caption.monospaced())
                                Spacer()
                                Text(flight.departure.day.toDate(), format: .dateTime.year().month(.abbreviated).day())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        FormSectionLabel("flighty.editor.flightsHeader")
                    }
                }

                if onSplit != nil || !sameCountryPeers.isEmpty {
                    Section {
                        GlassEffectContainer(spacing: 10) {
                            VStack(spacing: 10) {
                                if let onSplit {
                                    Button {
                                        onSplit()
                                        dismiss()
                                    } label: {
                                        Label("flighty.action.split", systemImage: "arrow.branch")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .controlSize(.large)
                                    .buttonSizing(.flexible)
                                    .buttonStyle(.glass)
                                }

                                if !sameCountryPeers.isEmpty {
                                    Menu {
                                        ForEach(sameCountryPeers) { peer in
                                            Button(peerLabel(peer)) {
                                                onMerge(peer)
                                                dismiss()
                                            }
                                        }
                                    } label: {
                                        Label("flighty.action.mergeWith", systemImage: "arrow.triangle.merge")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .controlSize(.large)
                                    .buttonSizing(.flexible)
                                    .buttonStyle(.glass)
                                }
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit Trip")
            .centeredNavigationTitle("Edit Trip")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) { saveChanges() }
                        .accessibilityLabel(Text("Save"))
                        .disabled(!canSave)
                }
            }
            .sheet(isPresented: $showCountryPicker) {
                CountryPickerSheet(selected: $country)
            }
            .onAppear {
                if country == nil {
                    country = appState.country(for: stay.countryCode)
                }
            }
        }
    }

    private func flightLabel(_ flight: FlightyFlight) -> String {
        let code = [flight.airline, flight.flightNumber]
            .compactMap { $0 }
            .joined(separator: " ")
        return code.isEmpty ? flight.routeLabel : "\(code) · \(flight.routeLabel)"
    }

    private func peerLabel(_ peer: FlightyStayItem) -> String {
        let dates = TravelFormat.dateRange(start: peer.startDay.toDate(), end: peer.endDay.toDate())
        return peer.locationText.isEmpty ? dates : "\(dates) (\(peer.locationText))"
    }

    private func saveChanges() {
        guard let startDate, let endDate else { return }
        var updated = stay
        updated.countryCode = country?.code ?? stay.countryCode
        updated.startDay = FlightyDay.from(startDate)
        updated.endDay = FlightyDay.from(endDate)
        updated.purpose = purpose
        if didChangePurpose {
            updated.userOverrodePurpose = true
        }
        updated.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let defaultLoc = stay.cities.joined(separator: ", ")
        updated.customLocation = (trimmedLoc == defaultLoc) ? nil : trimmedLoc
        onSave(updated)
        dismiss()
    }
}
