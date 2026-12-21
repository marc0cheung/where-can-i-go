import SwiftUI

struct TripEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let existingVisit: Visit?
    let completingTrip: PlannedTrip?

    @State private var country: Country?
    @State private var showCountryPicker = false
    @State private var location: String
    @State private var startDate: Date?
    @State private var endDate: Date?
    @State private var purpose: VisitPurpose
    @State private var notes: String
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    init(existingVisit: Visit?, initialCountry: Country?, completingTrip: PlannedTrip? = nil) {
        self.existingVisit = existingVisit
        self.completingTrip = completingTrip
        let draft = existingVisit ?? completingTrip?.visitDraft
        _country = State(initialValue: initialCountry)
        _location = State(initialValue: draft?.location ?? "")
        _startDate = State(initialValue: draft?.startDate)
        _endDate = State(initialValue: draft?.endDate)
        _purpose = State(initialValue: draft?.purpose ?? .leisure)
        _notes = State(initialValue: draft?.notes ?? "")
    }

    private var canSave: Bool { country != nil }

    private var titleKey: LocalizedStringKey {
        existingVisit != nil ? "Edit Visit" : completingTrip != nil ? "Complete Trip" : "Log a Visit"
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
                }

                Section {
                    TextField("Optional notes", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    FormSectionLabel("NOTES")
                }

                if let existingVisit {
                    Section {
                        Button("Delete Visit", role: .destructive) {
                            do {
                                try appState.removeVisit(existingVisit.id)
                                dismiss()
                            } catch {
                                saveErrorMessage = String(localized: "Your changes weren't saved. Please try again.")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(titleKey)
            .centeredNavigationTitle(titleKey)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) { save() }
                        .accessibilityLabel(completingTrip == nil ? Text("Save") : Text("Complete"))
                        .disabled(!canSave || isSaving)
                }
            }
            .sheet(isPresented: $showCountryPicker) {
                CountryPickerSheet(selected: $country)
            }
            .optionalErrorAlert($saveErrorMessage, title: "Couldn't Save")
        }
    }

    private func save() {
        guard let country, !isSaving else { return }
        // Keep `isSaving = true` until dismissed so a rapid double-tap cannot insert duplicates.
        isSaving = true
        let visit = Visit(
            id: existingVisit?.id ?? completingTrip?.id ?? UUID(),
            countryCode: country.code,
            startDate: startDate.map { Calendar.current.startOfDay(for: $0) },
            endDate: endDate.map { Calendar.current.startOfDay(for: $0) },
            purpose: purpose,
            location: location,
            notes: notes
        )
        do {
            if let completingTrip {
                try appState.completePlannedTrip(completingTrip.id, with: visit)
            } else if existingVisit == nil {
                try appState.addVisit(visit)
            } else {
                try appState.updateVisit(visit)
            }
            dismiss()
        } catch {
            isSaving = false
            saveErrorMessage = error is PlannedTripError
                ? String(localized: "This planned trip is no longer available.")
                : String(localized: "Your changes weren't saved. Please try again.")
        }
    }
}
