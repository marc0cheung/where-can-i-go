import SwiftUI

struct MyVisasTab: View {
    @Environment(AppState.self) private var appState

    // Draft state used by the quick "Add Personal Visa" flow
    @State private var country: Country? = nil
    @State private var visaType: String = ""
    @State private var duration: String = ""
    @State private var expiry: Date? = nil
    @State private var effectiveDate: Date? = nil
    @State private var notes: String = ""
    @State private var coverage: VisaCoverage = .issuingCountry

    @State private var showVisaDetailsSheet = false
    @State private var visaBeingEdited: PersonalVisa? = nil
    @State private var visaPendingDeletion: RecordDeletion?

    @State private var attachmentFileNames: [String] = []
    @State private var draftVisaID: UUID = UUID()

    @State private var errorMessage: String? = nil
    @State private var saveError: String? = nil

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 16) {
                Text("Add Personal Visa").font(.headline)

                HStack(spacing: 10) {
                    Button { showVisaDetailsSheet = true } label: { countryCard }
                        .buttonStyle(.plain)

                    Button { showVisaDetailsSheet = true } label: { visaDetailsCard }
                        .buttonStyle(.plain)
                }

                if let errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(errorMessage)
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                    .transition(.opacity)
                }

                Button(action: addVisa) {
                    Label("Add Visa", systemImage: "plus.circle.fill")
                        .cardActionLabel()
                }
                .buttonStyle(.plain)

                Divider().padding(.vertical, 8)

                Text("Saved Personal Visas").font(.headline)
            }
            .padding(.vertical, 8)
            .cardListRow()

            if appState.data.personalVisas.isEmpty {
                Text("No personal visas yet.")
                    .font(.caption).foregroundStyle(.secondary)
                    .cardListRow()
            } else {
                ForEach(appState.data.personalVisas) { visa in
                    personalVisaRow(visa)
                }
            }
        }
        .cardListStyle()
        .recordDeletionConfirmation($visaPendingDeletion)
        .sheet(isPresented: $showVisaDetailsSheet) {
            VisaDetailsSheet(
                country: country,
                visaID: draftVisaID,
                attachmentFileNames: attachmentFileNames,
                visaType: visaType,
                duration: duration,
                expiry: expiry,
                effectiveDate: effectiveDate,
                notes: notes,
                coverage: coverage,
                isDraftMode: true
            ) { newCountry, newVisaType, newDuration, newExpiry, newEffectiveDate, newNotes, newAttachments, newCoverage in
                country = newCountry
                visaType = newVisaType
                duration = newDuration
                expiry = newExpiry
                effectiveDate = newEffectiveDate
                notes = newNotes
                attachmentFileNames = newAttachments
                coverage = newCoverage
                errorMessage = nil
            }
        }
        .sheet(item: $visaBeingEdited) { visa in
            VisaDetailsSheet(
                country: appState.country(for: visa.countryCode),
                visaID: visa.id,
                attachmentFileNames: visa.attachmentFileNames,
                visaType: visa.visaType,
                duration: visa.duration,
                expiry: visa.expiryDate,
                effectiveDate: visa.effectiveDate,
                notes: visa.notes ?? "",
                coverage: visa.coverage,
                isDraftMode: false
            ) { newCountry, newVisaType, newDuration, newExpiry, newEffectiveDate, newNotes, newAttachments, newCoverage in
                guard let updatedCountry = newCountry, let newExpiry else { return }
                let trimmedNotes = newNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                try appState.updatePersonalVisa(
                    PersonalVisa(
                        id: visa.id,
                        countryCode: updatedCountry.code,
                        visaType: newVisaType,
                        duration: newDuration,
                        expiryDate: newExpiry,
                        effectiveDate: newEffectiveDate,
                        notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                        attachmentFileNames: newAttachments,
                        coverage: newCoverage
                    )
                )
            }
        }
        .onChange(of: country) { _, newCountry in
            errorMessage = nil
            if !VisaCoverage.schengenCountryCodes.contains(newCountry?.code ?? "") {
                coverage = .issuingCountry
            }
        }
        .onChange(of: appState.pendingAddVisaCountryCode) { _, _ in
            consumePendingAddVisaCountry()
        }
        .onAppear(perform: consumePendingAddVisaCountry)
        .onDisappear {
            // Only discard & clean up the draft when the editor sheet isn't the reason we disappeared.
            if !showVisaDetailsSheet {
                resetDraft(deleteFiles: true)
            }
        }
        .optionalErrorAlert($saveError, title: "Couldn't Save Visa")
    }

    // MARK: - Input Cards

    @ViewBuilder
    private var countryCard: some View {
        if let country {
            filledCard {
                Text(country.flag)
                    .font(.title)
                    .accessibilityHidden(true)
                Text(verbatim: country.localizedName())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else {
            ButtonCard(label: "Issuing Country", remark: "Tap to edit", color: .gray)
        }
    }

    @ViewBuilder
    private var visaDetailsCard: some View {
        if isVisaDetailsFilled, let expiry {
            filledCard {
                Text(verbatim: duration.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(expiry.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } else {
            ButtonCard(label: "Visa Details", remark: "Tap to edit", color: .gray)
        }
    }

    private func filledCard(@ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(spacing: 4, content: content)
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.vertical, 12)
            .background(.thinMaterial, in: shape)
            .background(Color(.tertiarySystemFill).opacity(0.35), in: shape)
            .overlay(
                shape.strokeBorder(Color(.separator).opacity(0.55), lineWidth: 1)
            )
    }

    private var isVisaDetailsFilled: Bool {
        !visaType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !duration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        expiry != nil
    }

    // MARK: - Actions

    private func addVisa() {
        let trimmedType = visaType.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDuration = duration.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let c = country else {
            withAnimation { errorMessage = String(localized: "Please select a country.") }
            return
        }
        guard !trimmedType.isEmpty, !trimmedDuration.isEmpty, let expiryDate = expiry else {
            withAnimation {
                errorMessage = String(localized: "Please fill in Visa Type, Duration and Expiry Date.")
            }
            return
        }
        guard DateInputPolicy.isValidVisaPeriod(
            expiryDate: expiryDate, effectiveDate: effectiveDate, requiresEffectiveDate: effectiveDate != nil
        ) else {
            withAnimation { errorMessage = String(localized: "Effective date must be on or before expiry date.") }
            return
        }

        let visa = PersonalVisa(
            id: draftVisaID,
            countryCode: c.code,
            visaType: trimmedType,
            duration: trimmedDuration,
            expiryDate: expiryDate,
            effectiveDate: effectiveDate,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            attachmentFileNames: attachmentFileNames,
            coverage: coverage
        )
        do {
            try appState.addPersonalVisa(visa)
            withAnimation { errorMessage = nil }
            resetDraft(deleteFiles: false)
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func consumePendingAddVisaCountry() {
        guard let code = appState.pendingAddVisaCountryCode else { return }
        country = appState.country(for: code)
        appState.pendingAddVisaCountryCode = nil
    }

    private func resetDraft(deleteFiles: Bool) {
        if deleteFiles && !attachmentFileNames.isEmpty {
            VisaAttachmentStore.deleteFolder(for: draftVisaID)
        }
        country = nil
        visaType = ""
        duration = ""
        expiry = nil
        effectiveDate = nil
        notes = ""
        coverage = .issuingCountry
        attachmentFileNames = []
        draftVisaID = UUID()
        errorMessage = nil
    }

    // MARK: - Saved visa row

    @ViewBuilder
    private func personalVisaRow(_ v: PersonalVisa) -> some View {
        let c = appState.country(for: v.countryCode)
        let refDate = appState.visaReferenceDate
        Button {
            visaBeingEdited = v
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(c?.flag ?? "")  \(c?.localizedName() ?? v.countryCode)")
                        .font(.subheadline.bold())
                    if v.coverage == .schengenArea {
                        Text("Schengen Area")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(v.visaType) · \(v.duration)").font(.caption)
                    if let effectiveDate = v.effectiveDate {
                        Text("Valid from \(effectiveDate.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2)
                            .foregroundStyle(
                                Calendar.current.startOfDay(for: effectiveDate)
                                    > Calendar.current.startOfDay(for: refDate)
                                    ? Color.orange : Color.secondary
                            )
                    }
                    Text("Expires \(v.expiryDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2)
                        .foregroundStyle(v.expiryReminderColor(referenceDate: refDate))
                    if let notes = v.notes, !notes.isEmpty {
                        Text(verbatim: notes).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding()
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                visaPendingDeletion = deletionRequest(for: v)
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel(Text("Delete"))
            .tint(.red)
        }
        .cardListRow()
    }

    private func deletionRequest(for visa: PersonalVisa) -> RecordDeletion {
        .visa(
            country: appState.country(for: visa.countryCode)?.localizedName() ?? visa.countryCode,
            type: visa.visaType
        ) {
            try appState.removePersonalVisa(visa.id)
        }
    }
}

private struct ButtonCard: View {
    let label: LocalizedStringResource
    let remark: LocalizedStringResource
    let color: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 4) {
            Text(String(localized: label).uppercased(with: .current))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text(remark)
                .font(.caption2.weight(.thin))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .padding(.vertical, 16)
        .background(.thinMaterial, in: shape)
        .background(Color(.tertiarySystemFill).opacity(0.35), in: shape)
        .overlay(
            shape.strokeBorder(Color(.separator).opacity(0.55), lineWidth: 1)
        )
    }
}
