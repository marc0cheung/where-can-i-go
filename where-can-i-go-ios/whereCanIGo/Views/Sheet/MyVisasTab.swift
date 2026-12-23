import SwiftUI

private struct AddVisaRequest: Identifiable {
    let id = UUID()
    let initialCountry: Country?
}

private enum VisaEditError: LocalizedError {
    case visaNotFound

    var errorDescription: String? {
        String(localized: "This visa is no longer available. It may have been deleted.")
    }
}

struct MyVisasTab: View {
    @Environment(AppState.self) private var appState

    @State private var addVisaRequest: AddVisaRequest?
    @State private var visaBeingEdited: PersonalVisa?
    @State private var visaPendingDeletion: RecordDeletion?

    private var sortedVisas: [PersonalVisa] {
        VisaSummaryStats.sorted(appState.data.personalVisas, on: appState.visaReferenceDate)
    }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 16) {
                Text("My Visas").font(.headline)

                VisaSummaryCard(
                    stats: VisaSummaryStats(
                        visas: appState.data.personalVisas,
                        countries: appState.countries,
                        referenceDate: appState.visaReferenceDate
                    )
                )

                Button {
                    addVisaRequest = AddVisaRequest(initialCountry: nil)
                } label: {
                    Label("Add Visa", systemImage: "plus.circle.fill")
                        .cardActionLabel()
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 8)
            .cardListRow()

            if !appState.data.personalVisas.isEmpty {
                Text("Saved Personal Visas")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                    .cardListRow()
            }

            if appState.data.personalVisas.isEmpty {
                EmptyStateCard(
                    systemImage: "person.text.rectangle",
                    title: "No personal visas yet.",
                    message: "Tap “Add Visa” to save your visas and see unlocked countries on the globe."
                )
                .cardListRow()
            } else {
                ForEach(sortedVisas) { visa in
                    personalVisaRow(visa)
                }
            }

        }
        .cardListStyle()
        .recordDeletionConfirmation($visaPendingDeletion)
        .sheet(item: $addVisaRequest, onDismiss: consumePendingAddVisaCountry) { request in
            VisaDetailsSheet(
                country: request.initialCountry,
                visaID: request.id,
                attachmentFileNames: [],
                visaType: "",
                duration: "",
                expiry: nil,
                effectiveDate: nil,
                notes: "",
                coverage: .issuingCountry,
                isEditing: false
            ) { newCountry, newVisaType, newDuration, newExpiry, newEffectiveDate, newNotes, newAttachments, newCoverage in
                guard let addedCountry = newCountry, let newExpiry else { return }
                let trimmedNotes = newNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                try appState.addPersonalVisa(
                    PersonalVisa(
                        id: request.id,
                        countryCode: addedCountry.code,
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
        .sheet(item: $visaBeingEdited, onDismiss: consumePendingAddVisaCountry) { visa in
            VisaDetailsSheet(
                country: appState.country(for: visa.countryCode),
                countryCode: visa.countryCode,
                visaID: visa.id,
                attachmentFileNames: visa.attachmentFileNames,
                visaType: visa.visaType,
                duration: visa.duration,
                expiry: visa.expiryDate,
                effectiveDate: visa.effectiveDate,
                notes: visa.notes ?? "",
                coverage: visa.coverage,
                isEditing: true,
                onDelete: {
                    try appState.removePersonalVisa(visa.id)
                }
            ) { newCountry, newVisaType, newDuration, newExpiry, newEffectiveDate, newNotes, newAttachments, newCoverage in
                guard let updatedCountry = newCountry, let newExpiry else { return }
                guard appState.data.personalVisas.contains(where: { $0.id == visa.id }) else {
                    throw VisaEditError.visaNotFound
                }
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
        .onChange(of: appState.pendingAddVisaCountryCode) { _, _ in
            consumePendingAddVisaCountry()
        }
        .onAppear(perform: consumePendingAddVisaCountry)
    }

    private func consumePendingAddVisaCountry() {
        guard addVisaRequest == nil, visaBeingEdited == nil else { return }
        guard let code = appState.pendingAddVisaCountryCode else { return }
        appState.pendingAddVisaCountryCode = nil
        guard let country = appState.country(for: code) else { return }
        addVisaRequest = AddVisaRequest(initialCountry: country)
    }

    // MARK: - Saved visa row

    @ViewBuilder
    private func personalVisaRow(_ visa: PersonalVisa) -> some View {
        let country = appState.country(for: visa.countryCode)
        let refDate = appState.visaReferenceDate
        let status = VisaStatus.status(for: visa, on: refDate)
        let typeAndDuration = [visa.visaType, visa.duration]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        Button {
            visaBeingEdited = visa
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: country?.flag ?? "🛂")
                    .font(.title2)
                    .frame(width: 30)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: country?.localizedName() ?? visa.countryCode)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if visa.coverage == .schengenArea {
                            Text("Schengen")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                    }

                    if !typeAndDuration.isEmpty {
                        Text(verbatim: typeAndDuration)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    visaMetadataRow(visa, status: status, refDate: refDate)

                    if let notes = visa.notes, !notes.isEmpty {
                        Text(verbatim: notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Text(status.localizedLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(status.badgeColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(status.badgeColor.opacity(0.14), in: Capsule())

                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.22), lineWidth: 0.5)
            )
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                visaPendingDeletion = deletionRequest(for: visa)
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel(Text("Delete"))
            .tint(.red)
        }
        .cardListRow()
    }

    private func visaMetadataRow(_ visa: PersonalVisa, status: VisaStatus, refDate: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                visaMetadataItems(visa, status: status, refDate: refDate)
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 2) {
                visaMetadataItems(visa, status: status, refDate: refDate)
            }
        }
    }

    @ViewBuilder
    private func visaMetadataItems(_ visa: PersonalVisa, status: VisaStatus, refDate: Date) -> some View {
        if status == .upcoming, let effectiveDate = visa.effectiveDate {
            Text("Valid from \(effectiveDate.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption2)
                .foregroundStyle(.blue)
        }
        Text("Expires \(visa.expiryDate.formatted(date: .abbreviated, time: .omitted))")
            .font(.caption2)
            .foregroundStyle(visa.expiryReminderColor(referenceDate: refDate))
        if !visa.attachmentFileNames.isEmpty {
            HStack(spacing: 2) {
                Image(systemName: "paperclip")
                    .accessibilityHidden(true)
                Text(visa.attachmentFileNames.count, format: .number)
                    .monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                visa.attachmentFileNames.count == 1
                    ? String(localized: "1 attachment")
                    : String(localized: "\(visa.attachmentFileNames.count) attachments")
            )
        }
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
