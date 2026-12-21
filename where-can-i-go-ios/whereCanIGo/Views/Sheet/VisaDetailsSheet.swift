import SwiftUI

struct VisaDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var draftCountry: Country?
    @State private var showCountryPicker = false

    @State private var draftVisaType: String
    @State private var draftDuration: String
    @State private var draftExpiry: Date?
    @State private var draftEffectiveDate: Date?
    @State private var draftHasEffectiveDate: Bool
    @State private var draftNotes: String
    @State private var draftCoverage: VisaCoverage
    @State private var attachmentDraft: VisaAttachmentDraftState
    @State private var didConfirm = false
    @State private var errorMessage: String?

    let isDraftMode: Bool
    let onDone: (Country?, String, String, Date?, Date?, String, [String], VisaCoverage) throws -> Void

    init(country: Country?,
         visaID: UUID,
         attachmentFileNames: [String] = [],
         visaType: String,
         duration: String,
         expiry: Date?,
         effectiveDate: Date?,
         notes: String,
         coverage: VisaCoverage,
         isDraftMode: Bool = false,
         onDone: @escaping (Country?, String, String, Date?, Date?, String, [String], VisaCoverage) throws -> Void) {
        _draftCountry = State(initialValue: country)
        _draftVisaType = State(initialValue: visaType)
        _draftDuration = State(initialValue: duration)
        _draftExpiry = State(initialValue: expiry)
        _draftEffectiveDate = State(initialValue: effectiveDate)
        _draftHasEffectiveDate = State(initialValue: effectiveDate != nil)
        _draftNotes = State(initialValue: notes)
        _draftCoverage = State(initialValue: coverage)
        _attachmentDraft = State(initialValue: VisaAttachmentDraftState(
            visaID: visaID,
            existingFileNames: attachmentFileNames
        ))
        self.isDraftMode = isDraftMode
        self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        CountryPickerRow(country: draftCountry, placeholder: "Select a country") {
                            showCountryPicker = true
                        }
                        if draftCountry != nil {
                            Button { draftCountry = nil } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear country")
                        }
                    }

                    if VisaCoverage.schengenCountryCodes.contains(draftCountry?.code ?? "") {
                        Toggle("Valid throughout the Schengen Area", isOn: Binding(
                            get: { draftCoverage == .schengenArea },
                            set: { draftCoverage = $0 ? .schengenArea : .issuingCountry }
                        ))
                    }
                } header: {
                    FormSectionLabel("ISSUING COUNTRY")
                }

                Section {
                    ClearableTextField(prompt: "e.g., Single / Multiple / Student / Work", text: $draftVisaType)
                } header: {
                    FormSectionLabel("VISA TYPE")
                }

                Section {
                    ClearableTextField(prompt: "e.g., 90 days", text: $draftDuration)
                } header: {
                    FormSectionLabel("DURATION PER VISIT")
                }

                Section {
                    VisaValidityFields(
                        hasEffectiveDate: $draftHasEffectiveDate,
                        effectiveDate: $draftEffectiveDate,
                        expiryDate: $draftExpiry
                    )
                } header: {
                    FormSectionLabel("VALIDITY DATES")
                }

                Section {
                    TextField("Additional notes…", text: $draftNotes, axis: .vertical)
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
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Visa Details")
            .centeredNavigationTitle("Visa Details")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) {
                        attachmentDraft.rollback()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .confirm) {
                        do {
                            try onDone(
                                draftCountry,
                                draftVisaType.trimmingCharacters(in: .whitespacesAndNewlines),
                                draftDuration.trimmingCharacters(in: .whitespacesAndNewlines),
                                draftExpiry,
                                draftHasEffectiveDate ? draftEffectiveDate : nil,
                                draftNotes.trimmingCharacters(in: .whitespacesAndNewlines),
                                attachmentDraft.fileNames,
                                draftCoverage
                            )
                            attachmentDraft.commit()
                            didConfirm = true
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(!canDone || attachmentDraft.isImporting)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onChange(of: draftCountry) { _, newCountry in
            if !VisaCoverage.schengenCountryCodes.contains(newCountry?.code ?? "") {
                draftCoverage = .issuingCountry
            }
        }
        .sheet(isPresented: $showCountryPicker) {
            CountryPickerSheet(selected: $draftCountry)
        }
        .onDisappear {
            if !didConfirm {
                attachmentDraft.rollback()
            }
        }
        .optionalErrorAlert($errorMessage, title: "Couldn't Save Visa")
    }

    private var canDone: Bool {
        draftCountry != nil &&
        !draftVisaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !draftDuration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        DateInputPolicy.isValidVisaPeriod(
            expiryDate: draftExpiry,
            effectiveDate: draftEffectiveDate,
            requiresEffectiveDate: draftHasEffectiveDate
        )
    }
}
