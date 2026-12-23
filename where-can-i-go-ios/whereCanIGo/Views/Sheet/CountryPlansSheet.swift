import SwiftUI

struct CountryPlansSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let country: Country

    @State private var showAddTrip = false
    @State private var editingTrip: PlannedTrip?
    @State private var completingTrip: PlannedTrip?
    @State private var errorMessage: String?
    @State private var pendingDeletion: RecordDeletion?

    private var plans: [PlannedTrip] { appState.plannedTrips(for: country.code) }

    var body: some View {
        let plans = self.plans
        NavigationStack {
            List {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        Text(country.flag)
                            .font(.largeTitle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: country.localizedName()).font(.title3.bold())
                            Text("\(plans.count) trips planned").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    Button {
                        showAddTrip = true
                    } label: {
                        Label("Add Planned Trip", systemImage: "plus.circle.fill")
                            .cardActionLabel()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 8)
                .cardListRow()

                ForEach(plans) { plan in
                    planRow(plan)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                delete(plan)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel(Text("Delete"))
                            .tint(.red)

                            Button {
                                completingTrip = plan
                            } label: {
                                Image(systemName: "checkmark")
                            }
                            .accessibilityLabel(Text("Mark Completed"))
                            .tint(.green)
                        }
                        .cardListRow()
                }

                if !plans.isEmpty {
                    Button("Delete All Planned Trips", role: .destructive) {
                        let ids = Set(plans.map(\.id))
                        pendingDeletion = .plannedTrips(country: country.localizedName(), count: ids.count) {
                            try appState.removePlannedTrips(ids)
                            dismissIfEmpty()
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .cardListRow()
                }
            }
            .cardListStyle()
            .navigationTitle(Text(verbatim: country.localizedName()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } }
            }
            .sheet(isPresented: $showAddTrip, onDismiss: dismissIfEmpty) {
                PlannedTripEditorSheet(existingTrip: nil, initialCountry: country)
            }
            .sheet(item: $editingTrip, onDismiss: dismissIfEmpty) { trip in
                PlannedTripEditorSheet(
                    existingTrip: trip,
                    initialCountry: appState.country(for: trip.countryCode))
            }
            .sheet(item: $completingTrip, onDismiss: dismissIfEmpty) { plan in
                TripEditorSheet(
                    existingVisit: nil,
                    initialCountry: appState.country(for: plan.countryCode),
                    completingTrip: plan)
            }
            .onChange(of: appState.data.plannedTrips) { _, _ in
                if editingTrip == nil && completingTrip == nil && !showAddTrip {
                    dismissIfEmpty()
                }
            }
            .optionalErrorAlert($errorMessage, title: "Couldn't Save")
        }
        .recordDeletionConfirmation($pendingDeletion)
    }

    private func planRow(_ plan: PlannedTrip) -> some View {
        Button {
            editingTrip = plan
        } label: {
            HStack(spacing: 12) {
                Image(systemName: plan.purpose.systemImage)
                    .foregroundStyle(plan.purpose.color).frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: plan.location ?? country.localizedName())
                        .font(.subheadline.weight(.semibold))
                    Text(verbatim: WishlistFormat.duration(plan))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(plan.purpose.localizedDisplayName)
                        .font(.caption2.weight(.semibold)).foregroundStyle(plan.purpose.color)
                    if let notes = plan.notes, !notes.isEmpty {
                        Text(verbatim: notes).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private func delete(_ plan: PlannedTrip) {
        do {
            try appState.removePlannedTrip(plan.id)
            dismissIfEmpty()
        } catch {
            errorMessage = String(localized: "Your changes weren't saved. Please try again.")
        }
    }

    private func dismissIfEmpty() {
        if plans.isEmpty { dismiss() }
    }
}
