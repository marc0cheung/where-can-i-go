import SwiftUI

struct CountryPickerSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: Country?
    @State private var search: String = ""

    var body: some View {
        let filtered = appState.countries.filtered(matching: search)
        NavigationStack {
            VStack(spacing: 0) {
                CapsuleSearchField(text: $search)
                    .padding(.horizontal)
                    .padding(.top, 8)

                if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(filtered) { country in
                        Button {
                            selected = country
                            dismiss()
                        } label: {
                            HStack {
                                Text(country.flag)
                                    .accessibilityHidden(true)
                                Text(verbatim: country.localizedName()).foregroundStyle(.primary)
                                Spacer()
                                if selected?.code == country.code {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .accessibilityAddTraits(selected?.code == country.code ? .isSelected : [])
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Country")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

extension Array where Element == Country {
    func filtered(matching search: String) -> [Country] {
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return self }
        return filter {
            $0.localizedName().localizedCaseInsensitiveContains(trimmed) ||
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.code.localizedCaseInsensitiveContains(trimmed) ||
            $0.iso2.localizedCaseInsensitiveContains(trimmed)
        }
    }
}
