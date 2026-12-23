import SwiftUI

struct MyVisasTab: View {
    @Environment(AppState.self) private var appState

    @State private var addingInitialCountry: Country? = nil
    @State private var showAddVisaSheet = false
    @State private var visaBeingEdited: PersonalVisa? = nil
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
                    addingInitialCountry = nil
                    showAddVisaSheet = true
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
        .sheet(isPresented: $showAddVisaSheet) {
            let newVisaID = UUID()
            VisaDetailsSheet(
                country: addingInitialCountry,
                visaID: newVisaID,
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
                        id: newVisaID,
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
                isEditing: true,
                onDelete: {
                    try appState.removePersonalVisa(visa.id)
                }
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
        .onChange(of: appState.pendingAddVisaCountryCode) { _, _ in
            consumePendingAddVisaCountry()
        }
        .onAppear(perform: consumePendingAddVisaCountry)
    }

    private func consumePendingAddVisaCountry() {
        guard let code = appState.pendingAddVisaCountryCode else { return }
        appState.pendingAddVisaCountryCode = nil
        addingInitialCountry = appState.country(for: code)
        showAddVisaSheet = true
    }

    // MARK: - Saved visa row

    @ViewBuilder
    private func personalVisaRow(_ v: PersonalVisa) -> some View {
        let c = appState.country(for: v.countryCode)
        let refDate = appState.visaReferenceDate
        let status = VisaStatus.status(for: v, on: refDate)
        Button {
            visaBeingEdited = v
        } label: {
            HStack(spacing: 12) {
                Text(c?.flag ?? "🛂")
                    .font(.title2)
                    .frame(width: 30)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: c?.localizedName() ?? v.countryCode)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if v.coverage == .schengenArea {
                            Text("Schengen")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                    }

                    Text("\(v.visaType) · \(v.duration)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        if status == .upcoming, let effectiveDate = v.effectiveDate {
                            Text("Valid from \(effectiveDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption2)
                                .foregroundStyle(.blue)
                        }
                        Text("Expires \(v.expiryDate.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2)
                            .foregroundStyle(v.expiryReminderColor(referenceDate: refDate))
                        if !v.attachmentFileNames.isEmpty {
                            HStack(spacing: 2) {
                                Image(systemName: "paperclip")
                                Text(v.attachmentFileNames.count, format: .number)
                                    .monospacedDigit()
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }

                    if let notes = v.notes, !notes.isEmpty {
                        Text(verbatim: notes)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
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
