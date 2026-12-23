import SwiftUI

struct EntryPolicySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCountry: Country?
    @State private var category: VisaCategory
    @State private var policyDuration: String
    @State private var policyRemark: String
    @State private var showCountryPicker = false
    @State private var originalEntry: DefaultVisaEntry?
    @State private var originalPersonalVisa: PersonalVisa?
    @State private var bundledEntriesByCode: [String: DefaultVisaEntry] = [:]

    // Personal visa editing state (used when a personal visa exists for the selected country)
    @State private var personalVisaID: UUID?
    @State private var visaType: String
    @State private var visaDuration: String
    @State private var visaExpiry: Date?
    @State private var visaEffectiveDate: Date?
    @State private var hasVisaEffectiveDate: Bool
    @State private var visaNotes: String
    @State private var visaCoverage: VisaCoverage
    @State private var attachmentDraft: VisaAttachmentDraftState?

    @State private var didCommit = false
    @State private var errorMessage: String?

    init(country: Country, existingEntry: DefaultVisaEntry?, existingPersonalVisa: PersonalVisa?) {
        _selectedCountry = State(initialValue: country)
        _category = State(initialValue: existingEntry?.category ?? .visaRequired)
        _policyDuration = State(initialValue: existingEntry?.duration ?? "")
        _policyRemark = State(initialValue: existingEntry?.remark ?? "")
        _originalEntry = State(initialValue: existingEntry)
        _originalPersonalVisa = State(initialValue: existingPersonalVisa)
        _personalVisaID = State(initialValue: existingPersonalVisa?.id)
        _visaType = State(initialValue: existingPersonalVisa?.visaType ?? "")
        _visaDuration = State(initialValue: existingPersonalVisa?.duration ?? "")
        _visaExpiry = State(initialValue: existingPersonalVisa?.expiryDate)
        _visaEffectiveDate = State(initialValue: existingPersonalVisa?.effectiveDate)
        _hasVisaEffectiveDate = State(initialValue: existingPersonalVisa?.effectiveDate != nil)
        _visaNotes = State(initialValue: existingPersonalVisa?.notes ?? "")
        _visaCoverage = State(initialValue: existingPersonalVisa?.coverage ?? .issuingCountry)
        if let existingPersonalVisa {
            _attachmentDraft = State(initialValue: VisaAttachmentDraftState(
                visaID: existingPersonalVisa.id,
                existingFileNames: existingPersonalVisa.attachmentFileNames
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CountryPickerRow(country: selectedCountry, placeholder: "Select a country") {
                        showCountryPicker = true
                    }
                } header: {
                    FormSectionLabel("COUNTRY")
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            policyTypeChip(.visaRequired) { Text("Visa Required") }
                            policyTypeChip(.visaFree) { Text("Visa Free") }
                            policyTypeChip(.visaOnArrival) { Text("EntryPolicy.VisaOnArrival") }
                            policyTypeChip(.eta) { Text("EntryPolicy.ETA") }
                        }
                        .padding(.vertical, 2)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Entry policy type")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    FormSectionLabel("ENTRY POLICY TYPE")
                }

                Section {
                    ClearableTextField(prompt: "e.g., 30 days", text: $policyDuration)
                } header: {
                    FormSectionLabel("DURATION")
                }

                Section {
                    TextField("Additional notes\u{2026}", text: $policyRemark, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityLabel("Remark")
                } header: {
                    FormSectionLabel("REMARK")
                }

                if isUsingBundledPolicy {
                    Section {
                        bundledPolicyNoticeCard
                    }
                }

                if hasExistingPolicy {
                    Section {
                        Button("Remove Policy", role: .destructive) {
                            guard let selectedCountry else { return }
                            do {
                                try appState.removeDefaultVisa(selectedCountry.code)
                                didCommit = true
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                if let attachmentDraft {
                    let isSchengen = VisaCoverage.schengenCountryCodes.contains(selectedCountry?.code ?? "")
                    Section {
                        if isSchengen {
                            Toggle("Valid throughout the Schengen Area", isOn: Binding(
                                get: { visaCoverage == .schengenArea },
                                set: { visaCoverage = $0 ? .schengenArea : .issuingCountry }
                            ))
                        }
                        ClearableTextField(prompt: "e.g., Single / Multiple / Student / Work", text: $visaType)
                        ClearableTextField(prompt: "e.g., 90 days", text: $visaDuration)
                    } header: {
                        Text("Personal Visa")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .textCase(nil)
                            .padding(.top, 8)
                    }

                    Section {
                        VisaValidityFields(
                            hasEffectiveDate: $hasVisaEffectiveDate,
                            effectiveDate: $visaEffectiveDate,
                            expiryDate: $visaExpiry
                        )
                    } header: {
                        FormSectionLabel("VALIDITY DATES")
                    }

                    Section {
                        TextField("Additional notes\u{2026}", text: $visaNotes, axis: .vertical)
                            .lineLimit(3...6)
                    } header: {
                        FormSectionLabel("NOTES (OPTIONAL)")
                    }

                    Section {
                        VisaAttachmentEditorSection(draft: attachmentDraft)
                    } header: {
                        FormSectionLabel("ATTACHMENTS (OPTIONAL)")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Entry Policy")
            .centeredNavigationTitle("Entry Policy")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) {
                        attachmentDraft?.rollback()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) { commitChanges() }
                        .disabled(!canSave || attachmentDraft?.isImporting == true)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showCountryPicker) {
            CountryPickerSheet(selected: $selectedCountry)
        }
        .onChange(of: selectedCountry) { _, country in
            loadDataForCountry(country)
        }
        .onDisappear {
            if !didCommit {
                attachmentDraft?.rollback()
            }
        }
        .task(id: appState.data.passportCode) {
            let entries = appState.bundledDefaultVisas(for: appState.data.passportCode)
            bundledEntriesByCode = Dictionary(entries.map { ($0.countryCode, $0) }, uniquingKeysWith: { first, _ in first })
        }
        .optionalErrorAlert($errorMessage, title: "Couldn't Save Changes")
    }

    private var hasExistingPolicy: Bool {
        guard let selectedCountry else { return false }
        return appState.defaultVisasByCode[selectedCountry.code] != nil
    }

    private var isUsingBundledPolicy: Bool {
        guard let selectedCountry, !bundledEntriesByCode.isEmpty else { return false }
        return appState.defaultVisasByCode[selectedCountry.code] == bundledEntriesByCode[selectedCountry.code]
    }

    private var hasPolicyChanges: Bool {
        category != (originalEntry?.category ?? .visaRequired) ||
        policyDuration.trimmingCharacters(in: .whitespacesAndNewlines) != (originalEntry?.duration ?? "") ||
        policyRemark.trimmingCharacters(in: .whitespacesAndNewlines) != (originalEntry?.remark ?? "")
    }

    private var hasPersonalVisaChanges: Bool {
        guard let originalPersonalVisa else { return false }
        return visaType.trimmingCharacters(in: .whitespacesAndNewlines) != originalPersonalVisa.visaType ||
            visaDuration.trimmingCharacters(in: .whitespacesAndNewlines) != originalPersonalVisa.duration ||
            visaExpiry != originalPersonalVisa.expiryDate ||
            (hasVisaEffectiveDate ? visaEffectiveDate : nil) != originalPersonalVisa.effectiveDate ||
            visaNotes.trimmingCharacters(in: .whitespacesAndNewlines) != (originalPersonalVisa.notes ?? "") ||
            visaCoverage != originalPersonalVisa.coverage ||
            (attachmentDraft?.hasChanges ?? false)
    }

    private var isPersonalVisaValid: Bool {
        !visaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !visaDuration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        DateInputPolicy.isValidVisaPeriod(
            expiryDate: visaExpiry,
            effectiveDate: visaEffectiveDate,
            requiresEffectiveDate: hasVisaEffectiveDate
        )
    }

    private var canSave: Bool {
        guard selectedCountry != nil else { return false }
        return !hasPersonalVisaChanges || isPersonalVisaValid
    }

    private func commitChanges() {
        guard let selectedCountry else { return }
        do {
            if hasPolicyChanges {
                if category == .visaRequired {
                    if originalEntry != nil {
                        try appState.removeDefaultVisa(selectedCountry.code)
                    }
                } else {
                    let trimmedDuration = policyDuration.trimmingCharacters(in: .whitespacesAndNewlines)
                    let trimmedRemark = policyRemark.trimmingCharacters(in: .whitespacesAndNewlines)
                    try appState.addDefaultVisa(
                        DefaultVisaEntry(
                            countryCode: selectedCountry.code,
                            category: category,
                            duration: trimmedDuration.isEmpty ? nil : trimmedDuration,
                            remark: trimmedRemark.isEmpty ? nil : trimmedRemark
                        )
                    )
                }
            }

            if hasPersonalVisaChanges, let personalVisaID, let visaExpiry {
                guard appState.data.personalVisas.contains(where: { $0.id == personalVisaID }) else {
                    throw EntryPolicyEditError.visaNotFound
                }
                let trimmedNotes = visaNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                try appState.updatePersonalVisa(
                    PersonalVisa(
                        id: personalVisaID,
                        countryCode: selectedCountry.code,
                        visaType: visaType.trimmingCharacters(in: .whitespacesAndNewlines),
                        duration: visaDuration.trimmingCharacters(in: .whitespacesAndNewlines),
                        expiryDate: visaExpiry,
                        effectiveDate: hasVisaEffectiveDate ? visaEffectiveDate : nil,
                        notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                        attachmentFileNames: attachmentDraft?.fileNames ?? [],
                        coverage: visaCoverage
                    )
                )
                attachmentDraft?.commit()
            }

            didCommit = true
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadDataForCountry(_ country: Country?) {
        guard let country else { return }
        attachmentDraft?.rollback()

        let entry = appState.defaultVisasByCode[country.code]
        originalEntry = entry
        category = entry?.category ?? .visaRequired
        policyDuration = entry?.duration ?? ""
        policyRemark = entry?.remark ?? ""

        let visa = appState.data.personalVisas.first { $0.countryCode == country.code }
        originalPersonalVisa = visa
        personalVisaID = visa?.id
        visaType = visa?.visaType ?? ""
        visaDuration = visa?.duration ?? ""
        visaExpiry = visa?.expiryDate
        visaEffectiveDate = visa?.effectiveDate
        hasVisaEffectiveDate = visa?.effectiveDate != nil
        visaNotes = visa?.notes ?? ""
        visaCoverage = visa?.coverage ?? .issuingCountry
        attachmentDraft = visa.map {
            VisaAttachmentDraftState(visaID: $0.id, existingFileNames: $0.attachmentFileNames)
        }
    }

    private var bundledPolicyNoticeCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                TravelConfirmationNotice()
                if let updatedAt = appState.bundledEntryPolicyUpdatedAt {
                    BundledPolicyUpdatedNote(updatedAt: updatedAt, style: .leading)
                }
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(
            ZStack {
                Color(.secondarySystemGroupedBackground)
                Color.orange.opacity(colorScheme == .dark ? 0.12 : 0.08)
            }
        )
    }

    private func policyTypeChip(_ option: VisaCategory, @ViewBuilder label: @escaping () -> Text) -> some View {
        GlassChip(
            isSelected: category == option,
            color: option == .visaRequired ? Color(.systemGray) : option.color,
            action: { category = option },
            label: label
        )
    }
}

private enum EntryPolicyEditError: LocalizedError {
    case visaNotFound

    var errorDescription: String? {
        String(localized: "This visa is no longer available. It may have been deleted.")
    }
}
