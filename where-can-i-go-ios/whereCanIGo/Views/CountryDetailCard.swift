import SwiftUI

extension Animation {
    /// Country selection motion matching the smooth Liquid Glass transition.
    static let countrySelection = Animation.smooth(duration: 0.25)
}

extension AnyTransition {
    /// Short 12 pt fade-up so the card is readable on the first frames instead of
    /// sliding in from the screen edge.
    static let countryDetailCard = AnyTransition.opacity.combined(with: .offset(y: 12))
}

/// A compact floating card shown when the user taps a country on the map.
struct CountryDetailCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @AppStorage(SearchEngine.storageKey) private var searchEngine: SearchEngine = .google
    let countryCode: String
    @Binding var selectedTab: PanelTab
    @Binding var panelState: PanelState
    let onReviewWishlist: () -> Void
    let onShowPolicy: () -> Void

    private var hasPlans: Bool {
        appState.plannedTripsByCountry[countryCode] != nil
    }

    private func duration(for eligibility: VisaEligibility) -> String? {
        if let personal = eligibility.sourceVisa {
            return personal.duration
        }
        return appState.defaultVisasByCode[countryCode]?.duration
    }

    private func startAdding(_ pendingCode: ReferenceWritableKeyPath<AppState, String?>, in tab: PanelTab) {
        appState[keyPath: pendingCode] = countryCode
        selectedTab = tab
        withAnimation(.smooth(duration: 0.25)) { panelState = .medium }
        appState.selectCountry(code: nil)
    }

    private func summary(_ eligibility: VisaEligibility, country: Country?) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: country?.flag ?? "🏳️")
                .font(.system(size: 44))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: country?.localizedName() ?? countryCode)
                    .font(.title3.bold())
                    .foregroundStyle(.white)

                if let visa = eligibility.sourceVisa, visa.coverage == .schengenArea {
                    let issuer = appState.country(for: visa.countryCode)?.localizedName() ?? visa.countryCode
                    Text("Schengen visa · Issued by \(issuer)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                } else {
                    Text(eligibility.category.localizedDisplayName)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }

                if let dur = duration(for: eligibility), !dur.isEmpty {
                    Text(verbatim: dur)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.82))
                }
                if let visa = eligibility.sourceVisa {
                    Text("Expires \(visa.expiryDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.82))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    var body: some View {
        let country = appState.country(for: countryCode)
        let eligibility = appState.visaEligibility(for: countryCode)
        HStack(spacing: 14) {
            Button(action: onShowPolicy) { summary(eligibility, country: country) }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens entry policy details"))

            HStack(spacing: 0) {
                Menu {
                    if hasPlans {
                        Button(action: onReviewWishlist) {
                            Label("Review Wishlist", systemImage: "heart.fill")
                        }
                    } else {
                        Button {
                            startAdding(\.pendingAddWishlistCountryCode, in: .myTravels)
                        } label: {
                            Label("Add to Wishlist", systemImage: "heart")
                        }
                    }

                    Button {
                        startAdding(\.pendingAddVisitCountryCode, in: .myTravels)
                    } label: {
                        Label("Log a Visit", systemImage: "mappin.and.ellipse")
                    }

                    Button {
                        startAdding(\.pendingAddVisaCountryCode, in: .myVisas)
                    } label: {
                        Label("Add Visa", systemImage: "doc.badge.plus")
                    }

                    Button {
                        let query = country?.localizedName() ?? countryCode
                        if let url = searchEngine.searchURL(for: query) {
                            openURL(url)
                        }
                    } label: {
                        Label("Search on \(searchEngine.displayName)", systemImage: "magnifyingglass")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.16), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Country actions"))
                .help(Text("Country actions"))

                Button {
                    appState.selectCountry(code: nil)
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.16), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
                .help(Text("Close"))
            }
            .fixedSize()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .glassEffect(.regular.tint(.black.opacity(0.35)), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 16)
    }
}
