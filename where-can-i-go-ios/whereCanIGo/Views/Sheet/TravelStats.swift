import SwiftUI

// MARK: - Travel Stats

struct TravelStats {
    let countryCount: Int
    let tripCount: Int
    let continentCount: Int
    let totalDays: Int
    let flags: [String]
    let continents: [Continent]
    let firstTrip: Date?
    let lastTrip: Date?
    let visitedCodes: Set<String>

    struct Record {
        let countryCode: String
        let days: Int?
        let startDate: Date?
    }

    init(appState: AppState) {
        self.init(
            records: appState.data.visits.map {
                Record(countryCode: $0.countryCode, days: $0.dayCount, startDate: $0.startDate)
            },
            countries: appState.countries
        )
    }

    init(records: [Record], countries: [Country]) {
        let codes = Set(records.map(\.countryCode))
        countryCount = codes.count
        tripCount = records.count
        totalDays = records.compactMap(\.days).reduce(0, +)

        let contSet = Set(codes.compactMap { Continent.of($0) })
        continents = Continent.allCases.filter { contSet.contains($0) }
        continentCount = contSet.count

        let starts = records.compactMap(\.startDate)
        firstTrip = starts.min()
        lastTrip = starts.max()

        flags = countries.filter { codes.contains($0.code) }.map(\.flag).sorted()
        visitedCodes = codes
    }
}

// MARK: - Shared Cards & Rows

enum TravelCardPalette {
    static let colors = [Color(red: 0.30, green: 0.18, blue: 0.55),
                         Color(red: 0.08, green: 0.25, blue: 0.42)]
}

struct TravelCountryRow: View {
    let country: Country
    let tripCount: Int
    var showsVisitedBefore = false

    var body: some View {
        HStack(spacing: 12) {
            Text(country.flag)
                .font(.title2)
                .frame(width: 30)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: country.localizedName())
                    .font(.subheadline.weight(.semibold))
                Text("\(tripCount) trips")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsVisitedBefore {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel(Text("Visited before"))
                    .help(Text("Visited before"))
            }

            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct TravelSummaryCard: View {
    let stats: TravelStats

    var body: some View {
        TravelCompactCard(
            title: "ALL-TIME TRAVELS",
            countryCount: stats.countryCount,
            countryLabel: stats.countryCount == 1 ? "country visited" : "countries visited",
            tripCount: stats.tripCount,
            tripLabel: stats.tripCount == 1 ? "trip" : "trips",
            flags: stats.flags, continentCount: stats.continentCount,
            days: stats.totalDays.formatted(), daysLabel: "Days", showsChevron: true,
            colors: TravelCardPalette.colors
        )
    }
}

struct TravelCompactCard: View {
    let title: LocalizedStringResource
    let countryCount: Int
    let countryLabel: LocalizedStringResource
    let tripCount: Int
    let tripLabel: LocalizedStringResource
    let flags: [String]
    let continentCount: Int
    let days: String
    let daysLabel: LocalizedStringResource
    var showsChevron = false
    let colors: [Color]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(title)
                        .textCase(.uppercase)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(showsChevron ? 0.6 : 0))
                        .accessibilityHidden(true)
                }
                HStack(alignment: .top, spacing: 16) {
                    countBlock(countryCount, label: countryLabel)
                    countBlock(tripCount, label: tripLabel)
                }
            }

            if !flags.isEmpty {
                ViewThatFits(in: .horizontal) {
                    ForEach([12, 8, 4, 1], id: \.self) { limit in
                        HStack(spacing: 2) {
                            ForEach(Array(flags.prefix(limit).enumerated()), id: \.offset) { _, flag in
                                Text(flag).font(.body)
                            }
                            if flags.count > limit {
                                Text("+\(flags.count - limit)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                        .fixedSize()
                    }
                }
                .accessibilityHidden(true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                miniStat(continentCount.formatted(), "Continents")
                Divider().frame(height: 28).overlay(.white.opacity(0.25))
                miniStat(days, daysLabel)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private func countBlock(_ value: Int, label: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.formatted())
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func miniStat(_ value: String, _ label: LocalizedStringResource) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.weight(.bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(label)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Pickers & Chips

struct VisitPurposePicker: View {
    @Binding var selection: VisitPurpose

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(VisitPurpose.allCases) { option in
                        GlassChip(
                            isSelected: selection == option,
                            color: option.color,
                            systemImage: option.systemImage
                        ) {
                            selection = option
                        } label: {
                            Text(option.localizedDisplayName)
                        }
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
            }
        }
    }
}

struct GlassChip<Label: View>: View {
    let isSelected: Bool
    let color: Color
    var systemImage: String? = nil
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage).imageScale(.small)
                }
                label()
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? color : .secondary)
            .contentShape(Capsule())
            .glassEffect(
                isSelected
                    ? .regular.tint(color.opacity(0.25)).interactive()
                    : .regular.interactive(),
                in: .capsule
            )
            .overlay(
                Capsule().stroke(isSelected ? color : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Formatting

enum TravelFormat {
    static func dateRange(_ visit: Visit) -> String {
        dateRange(start: visit.startDate, end: visit.endDate)
    }

    static func dateRange(start: Date?, end: Date?) -> String {
        switch (start, end) {
        case let (start?, end?):
            return "\(short(start)) – \(short(end))"
        case let (start?, nil):
            return short(start)
        case let (nil, end?):
            return String(localized: "Until \(short(end))")
        default:
            return String(localized: "Visit - no dates set")
        }
    }

    private static func short(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
