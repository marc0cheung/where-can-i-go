import SwiftUI

// MARK: - Full-Page Summary + Share

struct TravelSummaryView: View {
    let stats: TravelStats
    var title: LocalizedStringKey = "Where I've Been"
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    @State private var cardTapCount = 0
    @State private var lastCardTap = Date.distantPast
    @State private var showEasterEgg = false
    @State private var cachedShareImage: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    TravelPassportCard(stats: stats, title: title)
                        .frame(maxWidth: 400)
                        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .onTapGesture(perform: registerCardTap)
                        .sensoryFeedback(.impact(weight: .light), trigger: cardTapCount) { _, new in new > 0 }
                }
                .padding()
            }
            .fullScreenCover(isPresented: $showEasterEgg) {
                OpenWorldEasterEggView()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let cachedShareImage {
                        ShareLink(
                            item: cachedShareImage,
                            preview: SharePreview(Text(title), image: cachedShareImage)
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            // Render share image once after map shapes load — never inside `body` or on easter-egg taps.
            .task {
                await WorldShapeStore.shared.ensureLoaded()
                cachedShareImage = renderShareImage(shapes: WorldShapeStore.shared.shapes)
            }
        }
    }

    private func registerCardTap() {
        let now = Date()
        cardTapCount = now.timeIntervalSince(lastCardTap) < 1.5 ? cardTapCount + 1 : 1
        lastCardTap = now
        if cardTapCount >= 5 {
            cardTapCount = 0
            showEasterEgg = true
        }
    }

    private func renderShareImage(shapes: [WorldShapeStore.CachedShape]) -> Image? {
        let renderer = ImageRenderer(
            content: TravelPassportCard(stats: stats, title: title, preloadedShapes: shapes)
                .frame(width: 380)
                .padding(20)
                .background(Color(.systemBackground))
        )
        renderer.scale = displayScale
        guard let uiImage = renderer.uiImage else { return nil }
        return Image(uiImage: uiImage)
    }
}

// MARK: - Exportable Passport Card

struct TravelPassportCard: View {
    let stats: TravelStats
    let title: LocalizedStringKey
    var preloadedShapes: [WorldShapeStore.CachedShape]? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WorldMapView(visitedCodes: stats.visitedCodes, preloadedShapes: preloadedShapes)
                .padding(.horizontal, 4)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .textCase(.uppercase)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.7))
                HStack(alignment: .top, spacing: 16) {
                    countBlock(stats.countryCount, stats.countryCount == 1 ? "country" : "countries")
                    countBlock(stats.tripCount, stats.tripCount == 1 ? "trip" : "trips")
                }
            }

            if !stats.flags.isEmpty {
                FlagWrap(flags: Array(stats.flags.prefix(30)))
            }

            HStack(spacing: 12) {
                statBlock("\(stats.continentCount)", "Continents")
                statBlock("\(stats.totalDays)", "Days")
            }

            if let first = stats.firstTrip {
                HStack(alignment: .top, spacing: 32) {
                    labeledDate("First trip", first)
                    if let last = stats.lastTrip {
                        labeledDate("Latest trip", last)
                    }
                }
            }

            Text("Tracked with Where Can I Go?")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: TravelCardPalette.colors,
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
    }

    private func countBlock(_ value: Int, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statBlock(_ value: String, _ label: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.weight(.bold)).foregroundStyle(.white)
            Text(label)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeledDate(_ label: LocalizedStringResource, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
            Text(date.formatted(date: .abbreviated, time: .omitted))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FlagWrap: View {
    let flags: [String]

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: 26), spacing: 4)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
            ForEach(Array(flags.enumerated()), id: \.offset) { _, flag in
                Text(flag).font(.title3)
            }
        }
        .accessibilityHidden(true)
    }
}
