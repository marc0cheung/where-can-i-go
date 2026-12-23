import SwiftUI

struct PassportPickerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isFirstLaunch: Bool
    var initialCode: String? = nil
    var onSelect: ((String) -> Void)? = nil
    @State private var search: String = ""
    @State private var selectedCode: String
    @State private var showsTravelWarning = false
    @State private var saveError: String?

    private static let supportedPassportCodes = Set(CountryRepository.supportedPassportCodes)

    init(isFirstLaunch: Bool, initialCode: String? = nil, onSelect: ((String) -> Void)? = nil) {
        self.isFirstLaunch = isFirstLaunch
        self.initialCode = initialCode
        self.onSelect = onSelect
        _selectedCode = State(initialValue: initialCode ?? "HKG")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if showsTravelWarning {
                    travelWarningPage
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                } else {
                    pickerPage
                        .transition(reduceMotion ? .opacity : .move(edge: .leading))
                }
            }
            .clipped()
            .navigationTitle(isFirstLaunch ? "" : "Change Passport")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isFirstLaunch {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(role: .cancel) { dismiss() }
                    }
                } else if showsTravelWarning {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation(reduceMotion ? nil : .smooth) { showsTravelWarning = false }
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .accessibilityLabel("Back")
                    }
                }
            }
        }
        .onAppear {
            if initialCode == nil {
                selectedCode = appState.data.passportCode
            }
        }
        .optionalErrorAlert($saveError, title: "Couldn't Save Passport")
    }

    private var pickerPage: some View {
        VStack(spacing: 0) {
            if isFirstLaunch {
                VStack(spacing: 6) {
                    Text("Welcome 👋").font(.largeTitle.bold())
                    Text("Select your passport country to begin.")
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 24)
                .padding(.bottom, 16)
            }

            CapsuleSearchField(text: $search)
                .padding(.horizontal)

            let filtered = appState.countries.filtered(matching: search)
            let partitioned = partition(filtered)
            List {
                passportSection("Supported Passports", countries: partitioned.supported)
                passportSection("More to come…", countries: partitioned.upcoming)
            }
            .listStyle(.plain)

            Button {
                if let onSelect {
                    onSelect(selectedCode)
                } else if isFirstLaunch {
                    withAnimation(reduceMotion ? nil : .smooth) { showsTravelWarning = true }
                    return
                } else {
                    do {
                        try appState.completePassportSelection(selectedCode)
                    } catch {
                        saveError = error.localizedDescription
                        return
                    }
                }
                if !isFirstLaunch { dismiss() }
            } label: {
                Text("Use this Passport")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(!Self.supportedPassportCodes.contains(selectedCode))
            .padding()
        }
        .background(Color(.systemBackground))
    }

    private func partition(_ countries: [Country]) -> (supported: [Country], upcoming: [Country]) {
        var supported: [Country] = []
        var upcoming: [Country] = []
        for country in countries {
            if Self.supportedPassportCodes.contains(country.code) {
                supported.append(country)
            } else {
                upcoming.append(country)
            }
        }
        return (supported, upcoming)
    }

    private var travelWarningPage: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.orange)
                        .padding(.top, 48)
                        .accessibilityHidden(true)
                    Text("Before You Travel")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text("travel.warning.body")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)
                .frame(maxWidth: .infinity)
            }

            Button {
                do {
                    try appState.completePassportSelection(selectedCode)
                } catch {
                    saveError = error.localizedDescription
                }
            } label: {
                Text("I Understand")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding()
        }
        .background(Color(.systemBackground))
    }

    @ViewBuilder
    private func passportSection(_ title: LocalizedStringKey, countries: [Country]) -> some View {
        if !countries.isEmpty {
            Section {
                ForEach(countries, id: \.code) { country in
                    passportRow(country)
                }
            } header: {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .textCase(nil)
            }
        }
    }

    private func passportRow(_ country: Country) -> some View {
        let isSupported = Self.supportedPassportCodes.contains(country.code)
        let isSelected = country.code == selectedCode
        return Button {
            selectedCode = country.code
        } label: {
            HStack {
                Text(country.flag)
                    .accessibilityHidden(true)
                Text(verbatim: country.localizedName())
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isSupported)
        .opacity(isSupported ? 1 : 0.45)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isSupported ? Text("") : Text("Entry-policy data is not available for this passport."))
    }
}
