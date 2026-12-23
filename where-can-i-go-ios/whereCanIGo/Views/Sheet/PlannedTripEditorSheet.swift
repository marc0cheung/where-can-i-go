import SwiftUI

struct PlannedTripEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let existingTrip: PlannedTrip?

    @State private var country: Country?
    @State private var showCountryPicker = false
    @State private var location: String
    @State private var purpose: VisitPurpose
    @State private var notes: String
    @State private var durationMode: PlannedDurationMode
    @State private var estimatedDays: String
    @State private var startDate: Date?
    @State private var endDate: Date?
    @State private var completingTrip: PlannedTrip?
    @State private var saveErrorMessage: String?

    init(existingTrip: PlannedTrip?, initialCountry: Country?) {
        self.existingTrip = existingTrip
        _country = State(initialValue: initialCountry)
        _location = State(initialValue: existingTrip?.location ?? "")
        _purpose = State(initialValue: existingTrip?.purpose ?? .leisure)
        _notes = State(initialValue: existingTrip?.notes ?? "")
        _durationMode = State(initialValue: existingTrip?.durationMode ?? .notSet)
        _estimatedDays = State(initialValue: existingTrip?.estimatedDays.map(String.init) ?? "1")
        _startDate = State(initialValue: existingTrip?.startDate)
        _endDate = State(initialValue: existingTrip?.endDate)
    }

    private var parsedEstimatedDaysResult: EstimatedDaysParseResult {
        Self.parseEstimatedDays(estimatedDays)
    }

    private var parsedEstimatedDays: Int? {
        if case .valid(let days) = parsedEstimatedDaysResult {
            return days
        }
        return nil
    }

    private var canSave: Bool {
        country != nil && (durationMode != .estimatedDays || parsedEstimatedDays != nil)
    }

    private var titleKey: LocalizedStringKey {
        existingTrip == nil ? "Add to Wishlist" : "Edit Planned Trip"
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
                    VisitPurposePicker(selection: $purpose)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                } header: {
                    FormSectionLabel("PURPOSE")
                }

                Section {
                    Picker("Duration", selection: $durationMode.animation(reduceMotion ? nil : .smooth(duration: 0.3))) {
                        Text("Not set").tag(PlannedDurationMode.notSet)
                        Text("Estimate").tag(PlannedDurationMode.estimatedDays)
                        Text("Dates").tag(PlannedDurationMode.dates)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    FormSectionLabel("Duration")
                }

                if durationMode == .estimatedDays {
                    Section {
                        estimatedDaysRow
                    } footer: {
                        switch parsedEstimatedDaysResult {
                        case .valid:
                            EmptyView()
                        case .exceedsMax:
                            Text("Enter a number between 1 and \(Self.maxStepperDays).")
                                .foregroundStyle(.red)
                        case .invalid:
                            Text("Enter a positive whole number of days.")
                                .foregroundStyle(.red)
                        }
                    }
                } else if durationMode == .dates {
                    Section {
                        DateInputRow(title: "Start date", clearLabel: "Clear start date", date: $startDate,
                                     range: Date.distantPast...(endDate ?? .distantFuture))
                        DateInputRow(title: "End date", clearLabel: "Clear end date", date: $endDate,
                                     range: (startDate ?? Date.distantPast)...Date.distantFuture, preferredDate: startDate)
                    } footer: {
                        if let days = makeTrip()?.plannedDayCount {
                            Text("\(days) days planned")
                        }
                    }
                }

                Section {
                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    FormSectionLabel("NOTES")
                }

                if existingTrip != nil {
                    Section {
                        Button("Mark Completed") {
                            completingTrip = makeTrip()
                        }
                        .disabled(!canSave)
                        .frame(maxWidth: .infinity)
                    }
                    .listSectionSpacing(.compact)
                    Section {
                        Button("Delete Planned Trip", role: .destructive) { delete() }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(titleKey)
            .centeredNavigationTitle(titleKey)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) { save() }
                        .accessibilityLabel(Text("Save"))
                        .disabled(!canSave)
                }
            }
            .sheet(isPresented: $showCountryPicker) { CountryPickerSheet(selected: $country) }
            .sheet(item: $completingTrip, onDismiss: dismissIfCompleted) { plan in
                TripEditorSheet(existingVisit: nil, initialCountry: appState.country(for: plan.countryCode),
                                completingTrip: plan)
            }
            .optionalErrorAlert($saveErrorMessage, title: "Couldn't Save")
        }
    }

    enum EstimatedDaysParseResult: Equatable {
        case valid(Int)
        case exceedsMax
        case invalid
    }

    static let maxStepperDays = 99_999

    static func parseEstimatedDays(_ raw: String) -> EstimatedDaysParseResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .invalid }

        var value = 0
        var overflowed = false
        for scalar in trimmed.unicodeScalars {
            guard scalar.properties.numericType == .decimal,
                  let numeric = scalar.properties.numericValue,
                  numeric.isFinite,
                  numeric.rounded() == numeric else {
                return .invalid
            }
            let digit = Int(numeric)
            guard (0...9).contains(digit) else {
                return .invalid
            }
            guard !overflowed else { continue }
            let (multiplied, multOverflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, addOverflow) = multiplied.addingReportingOverflow(digit)
            if multOverflow || addOverflow || sum > maxStepperDays {
                overflowed = true
            } else {
                value = sum
            }
        }

        if overflowed {
            return .exceedsMax
        }
        return value >= 1 ? .valid(value) : .invalid
    }

    static func steppedEstimatedDays(for result: EstimatedDaysParseResult, increment: Bool) -> Int {
        switch result {
        case .valid(let days):
            return increment ? min(maxStepperDays, days + 1) : max(1, days - 1)
        case .exceedsMax:
            return maxStepperDays
        case .invalid:
            return 1
        }
    }

    static func isValidEstimatedDays(_ value: Int?) -> Bool {
        guard let value else { return false }
        return (1...maxStepperDays).contains(value)
    }

    static func steppedEstimatedDays(current: Int?, increment: Bool) -> Int {
        guard let current, current >= 1 else {
            return 1
        }
        if increment {
            return current >= maxStepperDays ? maxStepperDays : current + 1
        }
        if current > maxStepperDays {
            return maxStepperDays
        }
        return max(1, current - 1)
    }

    private var estimatedDaysRow: some View {
        HStack(spacing: 12) {
            Text("Estimated days")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            TextField("Estimated days", text: $estimatedDays)
                .keyboardType(.numberPad)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 44, maxWidth: 80)
                .accessibilityLabel(Text("Estimated days"))
            Stepper("Estimated days") {
                estimatedDays = String(Self.steppedEstimatedDays(for: parsedEstimatedDaysResult, increment: true))
            } onDecrement: {
                estimatedDays = String(Self.steppedEstimatedDays(for: parsedEstimatedDaysResult, increment: false))
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private func makeTrip() -> PlannedTrip? {
        guard let country else { return nil }
        return PlannedTrip(
            id: existingTrip?.id ?? UUID(),
            countryCode: country.code,
            createdAt: existingTrip?.createdAt ?? Date(),
            location: location,
            purpose: purpose,
            notes: notes,
            durationMode: durationMode,
            estimatedDays: parsedEstimatedDays,
            startDate: startDate,
            endDate: endDate
        )
    }

    private func save() {
        guard canSave, let trip = makeTrip() else { return }
        do {
            if existingTrip == nil { try appState.addPlannedTrip(trip) }
            else { try appState.updatePlannedTrip(trip) }
            dismiss()
        } catch {
            saveErrorMessage = String(localized: "Your changes weren't saved. Please try again.")
        }
    }

    private func delete() {
        guard let existingTrip else { return }
        do {
            try appState.removePlannedTrip(existingTrip.id)
            dismiss()
        } catch {
            saveErrorMessage = String(localized: "Your changes weren't saved. Please try again.")
        }
    }

    private func dismissIfCompleted() {
        if let existingTrip, !appState.data.plannedTrips.contains(where: { $0.id == existingTrip.id }) {
            dismiss()
        }
    }
}
