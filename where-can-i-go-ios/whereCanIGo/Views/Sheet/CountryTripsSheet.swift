import SwiftUI

struct CountryTripsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let country: Country

    @State private var editingVisit: Visit? = nil
    @State private var showAddTrip = false
    @State private var pendingDeletion: RecordDeletion?
    @State private var errorMessage: String?

    private var visits: [Visit] { appState.visits(for: country.code) }

    var body: some View {
        let visits = self.visits
        NavigationStack {
            List {
                VStack(alignment: .leading, spacing: 16) {
                    header(visits: visits)

                    Button {
                        showAddTrip = true
                    } label: {
                        Label("Add Another Visit", systemImage: "plus.circle.fill")
                            .cardActionLabel()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 8)
                .cardListRow()

                ForEach(visits) { visit in
                    visitRow(visit)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                do {
                                    try appState.removeVisit(visit.id)
                                    dismissIfEmpty()
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel(Text("Delete"))
                            .tint(.red)
                        }
                        .cardListRow()
                }

                if !visits.isEmpty {
                    Button("Delete All Visits", role: .destructive) {
                        let ids = Set(visits.map(\.id))
                        pendingDeletion = .visits(country: country.localizedName(), count: ids.count) {
                            try appState.removeVisits(ids)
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            .sheet(isPresented: $showAddTrip, onDismiss: dismissIfEmpty) {
                TripEditorSheet(existingVisit: nil, initialCountry: country)
            }
            .sheet(item: $editingVisit, onDismiss: dismissIfEmpty) { visit in
                TripEditorSheet(existingVisit: visit, initialCountry: country)
            }
            .onChange(of: appState.data.visits) { _, _ in
                if editingVisit == nil && !showAddTrip { dismissIfEmpty() }
            }
        }
        .recordDeletionConfirmation($pendingDeletion)
        .optionalErrorAlert($errorMessage, title: "Couldn't Delete")
    }

    private func dismissIfEmpty() {
        if visits.isEmpty { dismiss() }
    }

    private func header(visits: [Visit]) -> some View {
        let totalDays = visits.compactMap(\.dayCount).reduce(0, +)
        return HStack(spacing: 14) {
            Text(country.flag)
                .font(.largeTitle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: country.localizedName()).font(.title3.bold())
                Text("\(visits.count) trips · \(totalDays) days")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func visitRow(_ visit: Visit) -> some View {
        Button {
            editingVisit = visit
        } label: {
            HStack(spacing: 12) {
                Image(systemName: visit.purpose.systemImage)
                    .foregroundStyle(visit.purpose.color)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: visit.location ?? TravelFormat.dateRange(visit))
                        .font(.subheadline.weight(.semibold))
                    if visit.location != nil {
                        Text(verbatim: TravelFormat.dateRange(visit))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text(visit.purpose.localizedDisplayName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(visit.purpose.color)
                        if let days = visit.dayCount {
                            Text("· \(days) days")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let notes = visit.notes, !notes.isEmpty {
                        Text(verbatim: notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
            }
            .padding()
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}
